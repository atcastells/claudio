# Metadata-only summary of one Claude Code transcript (one JSON line per entry).
#   jq -nR --argjson sub <true|false> -f session-stats.jq <transcript.jsonl>
# Reads timings, token usage, tool names, test commands and their red/green
# outcome. Never outputs message text, file contents, commands or tool output.
# Unparseable lines are skipped. Gaps over 600 s count as idle, and so does
# the gap before a person's prompt.

def ts: (.timestamp // "") | sub("\\.[0-9]+"; "") | (try fromdateiso8601 catch null);
def strip: sub("^(\\s*(cd|export|source|set)\\s+[^;&|]*(&&|;)\\s*)+"; "");
def testre: "(^|[\\s;&|(/])(pytest|py\\.test|unittest|nose2|tox|jest|vitest|mocha|karma|cypress\\s+run|playwright\\s+test|(npm|pnpm|yarn|bun)\\s+(run\\s+)?(test|t\\b|e2e|spec)[\\w:-]*|npx\\s+(jest|vitest|playwright|mocha|cypress)|go\\s+test|cargo\\s+(test|nextest)|phpunit|artisan\\s+test|dotnet\\s+test|flutter\\s+test|dart\\s+test|swift\\s+test|xcodebuild\\b[^;&|]*\\btest|gradlew?\\s+[\\w:]*test|mvnw?\\s+[\\w:-]*test|rspec|-runTests|[\\w./-]*evals?/run\\.sh|[\\w./-]*test[\\w-]*\\.sh|make\\s+test[\\w-]*|just\\s+test)";
def targetre: "(::|\\s-k\\s|--filter|\\s-t\\s|--grep|--testNamePattern|-run\\s|\\.test\\.|\\.spec\\.|_test\\.|test_\\w+\\.py|/\\S*test|--project|--testPathPattern|EVALS_ONLY=|\\s-p\\s|--package[\\s=]|--lib\\b|\\s--test\\s|\\s--\\s+[^-\\s])";
def failre: "test result: FAILED|\\b[1-9][0-9]* (failed|failing|failures?|errors?)\\b|(^|\\n)FAIL\\b|FAILED \\(|Tests:\\s+[0-9]+ failed|FAIL: [1-9]|Failed!\\s+-\\s+Failed:\\s+[1-9]|error\\[E[0-9]+\\]|could not compile|\\bpanicked at\\b";
def buildre: "^(tsc|eslint|prettier|ruff|mypy|flake8|black|pylint|biome|swiftlint|dotnet\\s+build|cargo\\s+(build|check|clippy)|go\\s+(build|vet)|(npm|pnpm|yarn|bun)\\s+(run\\s+)?(build|lint|typecheck|check|tsc)|xcodebuild|make\\b|vite\\s+build|next\\s+build|flutter\\s+(build|analyze))";
def prices: {"opus-5-5":[4,20,0.2],"opus-5":[5,25,0.5],"opus-4-8":[5,25,0.5],"opus-4-7":[5,25,0.5],"opus-4-6":[5,25,0.5],"fable-5-2":[8,40,0.2],"fable-5-1":[10,50,1],"fable-5":[10,50,1],"sonnet-5-5":[2,10,0.1],"sonnet-5":[2,10,0.2],"haiku-5-5":[0.1,0.5,0.01]};
# test definitions in a text (Rust, JS/TS, Python, Go): counts only, never kept
def testdefs: [match("#\\[(tokio::)?test\\]|(^|\\n)\\s*(it|test)\\(|(^|\\n)\\s*(async\\s+)?def test_|(^|\\n)func Test[A-Z_]"; "g")] | length;
def family: sub("^claude-"; "") | sub("\\[.*\\]$"; "") | sub("-[0-9]{8}$"; "");

# classify(name; input) -> {cat, full}
def classify($n; $i):
  if $n == "Bash" then
    ($i.command // "" | tostring) as $c | ($c | strip) as $s
    | ([$c | match(testre)] | first) as $m
    # a search for a runner's name (rg "import pytest") is a grep, not a test run
    | if ($s | test("^\\s*(grep|egrep|fgrep|rg|ag|ack|git\\s+(-C\\s+\\S+\\s+)?grep)\\b")) then {cat: "grep"}
      elif $m then {cat: "test", full: (($c[$m.offset:] | test(targetre; "i")) | not)}
      elif ($s | test(buildre)) then {cat: "build"}
      elif ($s | test("^\\s*(ls|cat|head|tail|find|fd|sed\\s+-n|wc|tree|jq|stat)\\b")) then {cat: "read"}
      elif ($s | test("^\\s*(git|gh)\\s")) then {cat: "git"}
      else {cat: "bash"} end
  elif ($n | test("^(Edit|Write|MultiEdit|NotebookEdit)$")) then
    ($i.file_path // $i.notebook_path // "" | tostring) as $p
    | ([$i.new_string?, $i.content?, ($i.edits[]?.new_string)?] | map(select(type == "string")) | join("\n") | testdefs) as $new
    | ([$i.old_string?, ($i.edits[]?.old_string)?] | map(select(type == "string")) | join("\n") | testdefs) as $old
    | {cat: "edit", sdlc: ($p | test("/\\.sdlc/")), tadd: ([$new - $old, 0] | max),
       testfile: ($p | test("(^|/)(tests?|__tests__|spec|specs|e2e|evals?)(/|$)|[_.-](test|spec)s?\\.[a-z]+$|_test\\.go$|Tests?\\.cs$"; "i"))}
  elif $n == "Read" or $n == "Glob" or $n == "LS" then {cat: "read"}
  elif $n == "Grep" then {cat: "grep"}
  elif $n == "LSP" or ($n | test("lsp"; "i")) then {cat: "lsp"}
  elif $n == "Agent" or $n == "Task" then {cat: "agent"}
  elif $n == "AskUserQuestion" then {cat: "ask"}
  elif ($n | startswith("mcp__")) then {cat: "mcp"}
  else {cat: "other"} end;

reduce (inputs | fromjson? | select(type == "object")) as $d (
  {first: null, last: null, lastT: null, active_s: 0, cwd: null, entry: null, cc_version: null,
   models: {}, seen: {}, tok: {in: 0, cc: 0, cr: 0, out: 0}, est_usd: 0, cost_runs: {},
   tools: {}, tool_s: {}, pend: {}, test: {runs: 0, fails: 0, full: 0, s: 0},
   edited: true, had_test: false, rerun_noedit: 0, streak: 0, red5: 0, max_streak: 0,
   ask_s: 0, edits_test: 0, tests_added: 0, main_code_edits: 0, agents: {}, integ: {}, orch: false, org: null};
  ($d.type) as $t
  | if $t == "cost-state" then .cost_runs[($d.startTime // 0 | tostring)] = ($d.totalCostUSD // 0)
    elif $t == "session-owner" or $t == "bridge-session" then .org = ($d.organizationUuid // $d.ownerOrganizationUuid // .org)
    elif ($t != "user" and $t != "assistant") then .
    else ($d | ts) as $T
      | if $T == null then . else
        .cwd = (.cwd // $d.cwd) | .entry = (.entry // $d.entrypoint) | .cc_version = ($d.version // .cc_version)
        | .first = (.first // $T) | .last = $T
        # a gap that ends in a person's prompt is their time, not the agent's
        | (($t == "user") and (($d.message.content | type) == "string"
            or ([($d.message.content // [])[]? | select(type == "object" and .type == "tool_result")] | length) == 0)) as $human
        | (if .lastT != null and ($human | not) and ($T - .lastT) > 0 and ($T - .lastT) <= 600 then .active_s += ($T - .lastT) else . end)
        | .lastT = $T
        | if $t == "assistant" then
            ($d.message // {}) as $m | ($m.id // $d.uuid // "") as $mid
            | (if ($m.model // "") != "" and ($m.model | startswith("<") | not) then .models[$m.model] += 1 else . end)
            | (if .seen[$mid] then . else
                .seen[$mid] = true
                | ($m.usage // {}) as $u
                | .tok.in += ($u.input_tokens // 0) | .tok.cc += ($u.cache_creation_input_tokens // 0)
                | .tok.cr += ($u.cache_read_input_tokens // 0) | .tok.out += ($u.output_tokens // 0)
                | (prices[($m.model // "") | family]) as $p
                | if $p then .est_usd += ((($u.input_tokens // 0) * $p[0] + 2 * ($u.cache_creation_input_tokens // 0) * $p[0]
                    + ($u.cache_read_input_tokens // 0) * $p[2] + ($u.output_tokens // 0) * $p[1]) / 1e6) else . end
               end)
            | reduce (($m.content // []) | if type == "array" then .[] else empty end | select(type == "object" and .type == "tool_use")) as $b (.;
                ($b.input // {}) as $i | classify($b.name // ""; $i) as $k
                | .tools[$k.cat] += 1
                | .pend[$b.id // ""] = {T: $T, cat: $k.cat}
                | if $k.cat == "edit" then
                    .edited = true
                    | (if $k.testfile then .edits_test += 1 else . end)
                    | .tests_added += $k.tadd
                    | (if ($sub | not) and ($k.sdlc | not) then .main_code_edits += 1 else . end)
                  elif $k.cat == "test" then
                    .test.runs += 1 | (if $k.full then .test.full += 1 else . end)
                    | (if .had_test and (.edited | not) then .rerun_noedit += 1 else . end)
                    | .had_test = true | .edited = false
                  elif $k.cat == "agent" then
                    ($i.subagent_type // "general-purpose" | tostring) as $at
                    | .agents[$at] += 1
                    | if $at == "integrator" then
                        .orch = true
                        | ((($i.prompt // "") | tostring | [match("\\[sdlc:([^ \\]]+)")] | first | .captures[0].string) // "untagged") as $tag
                        # a duplicate is the same tag for the same work (description):
                        # one tag reused for other work is a naming slip, not a relaunch
                        | .integ[$tag + "|" + (($i.description // "") | tostring)] += 1
                      else . end
                  elif ($b.name == "Skill" and (($i.skill // "") | tostring | test("orchestrate"))) then .orch = true
                  else . end)
          else
            ($d.message.content) as $c
            | (if ($c | type) == "string" and ($c | test("<command-name>/orchestrate</command-name>")) then .orch = true else . end)
            | reduce (($c // []) | if type == "array" then .[] else empty end | select(type == "object" and .type == "tool_result")) as $b (.;
                .pend[$b.tool_use_id // ""] as $p
                | if $p == null then . else
                    (($T - $p.T) | if . < 0 then 0 else . end) as $dur
                    | del(.pend[$b.tool_use_id])
                    | if $p.cat == "ask" then .ask_s += ([$dur, 3600] | min)
                      else .tool_s[$p.cat] += ([$dur, 600] | min) end
                    | if $p.cat == "test" then
                        ($d.toolUseResult // {}) as $r
                        | ((if ($r | type) == "object" and ($r.stdout // $r.stderr) != null
                              then ((($r.stdout // "") | tostring | .[-4000:]) + (($r.stderr // "") | tostring | .[-2000:]))
                            elif ($b.content | type) == "string" then ($b.content | .[-6000:])
                            elif ($b.content | type) == "array" then ($b.content | map(.text? // "") | join("\n") | .[-6000:])
                            else "" end)) as $txt
                        | (($b.is_error == true) or ($txt | test(failre))) as $red
                        | .test.s += ([$dur, 600] | min)
                        | if $red then
                            .test.fails += 1 | .streak += 1
                            | (if .streak == 5 then .red5 += 1 else . end)
                            | .max_streak = ([.max_streak, .streak] | max)
                          else .streak = 0 end
                      else . end
                  end)
          end
      end
    end)
| {
    first, last, active_min: (.active_s / 60), cwd, entry, cc_version, org,
    model: ((.models | to_entries | max_by(.value) | .key) // null),
    cost_usd: (if (.cost_runs | length) > 0 then (.cost_runs | add) else null end),
    est_usd, tok, tools, tool_min: (.tool_s | map_values(. / 60)),
    test_runs: .test.runs, test_fails: .test.fails, test_full: .test.full, test_min: (.test.s / 60),
    rerun_noedit, red5, max_streak, ask_min: (.ask_s / 60), edits_test, tests_added, main_code_edits,
    agents, integ_launches: (.integ | add // 0), integ_dup: ([.integ[] | . - 1 | select(. > 0)] | add // 0), orch
  }
