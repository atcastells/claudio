#!/bin/bash
# Scenarios: hooks/orchestrator-guard.sh blocks main-session edits and commands in
# Orchestrate mode, and nothing else.
#   usage: orchestrator-guard-test.sh <hooks-dir> <case>
#   cases: main-edit sub-edit sdlc-write git-read no-marker cross-chain git-write shared-edit
#          git-read-more git-chain draft-plan read-limit read-image agent-type quoted-meta send-message
#          git-forms series-state
set -uo pipefail
hooks="$1"; c="$2"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
repo="$tmp/repo"; mkdir -p "$repo/.sdlc/demo" "$repo/src"
fails=0
fail() { echo "  FAIL $1"; fails=$((fails+1)); }
# run <want-exit> <label> <payload-json>
run() {
  local out rc
  out=$(printf '%s' "$3" | bash "$hooks/orchestrator-guard.sh" 2>&1); rc=$?
  [ "$rc" = "$1" ] || fail "$2: exit $rc, expected $1 ($out)"
  if [ "$1" = 2 ]; then case "$out" in *integrator*) ;; *) fail "$2: message does not name the integrator" ;; esac; fi
}
p() { # p <tool> <input-json> [agent_id] [cwd]
  jq -nc --arg t "$1" --argjson i "$2" --arg cwd "${4:-$repo}" --arg a "${3:-}" \
    '{hook_event_name:"PreToolUse", session_id:"s1", cwd:$cwd, tool_name:$t, tool_input:$i}
     + (if $a == "" then {} else {agent_id:$a, agent_type:"integrator"} end)'
}
: > "$tmp/claudio-orch-s1"

case "$c" in
  main-edit)
    run 2 "Edit src" "$(p Edit "{\"file_path\":\"$repo/src/a.ts\"}")"
    run 2 "Write relative src" "$(p Write '{"file_path":"src/a.ts"}')"
    run 2 "NotebookEdit" "$(p NotebookEdit "{\"notebook_path\":\"$repo/n.ipynb\"}")"
    run 2 "Edit .sdlc escape with .." "$(p Edit "{\"file_path\":\"$repo/.sdlc/demo/../../src/a.ts\"}")"
    run 2 "Edit .sdlc root file" "$(p Edit "{\"file_path\":\"$repo/.sdlc/x.md\"}")"
    run 2 "Edit other repo .sdlc" "$(p Edit '{"file_path":"/elsewhere/.sdlc/demo/plan.md"}')"
    ;;
  sub-edit)
    run 0 "subagent Edit src" "$(p Edit "{\"file_path\":\"$repo/src/a.ts\"}" agent-1)"
    run 0 "subagent Bash tests" "$(p Bash '{"command":"cargo test"}' agent-1)"
    ;;
  sdlc-write)
    run 0 "Write plan" "$(p Write "{\"file_path\":\"$repo/.sdlc/demo/plan.md\"}")"
    run 0 "Write relative context" "$(p Edit '{"file_path":".sdlc/demo/context.md"}')"
    run 0 "Write decision" "$(p Write "{\"file_path\":\"$repo/.sdlc/demo/decisions/001-x.md\"}")"
    ;;
  git-read)
    run 0 "git log" "$(p Bash '{"command":"git log --oneline -5"}')"
    run 0 "git diff --stat" "$(p Bash '{"command":"git diff --stat"}')"
    run 0 "git status" "$(p Bash '{"command":"  git status --short"}')"
    run 2 "cargo test" "$(p Bash '{"command":"cargo test"}')"
    run 0 "calibrate estimates" "$(p Bash '{"command":"bash ~/.claude/skills/sdlc/calibrate.sh ."}')"
    run 2 "other script under ~/.claude" "$(p Bash '{"command":"bash ~/.claude/evals/run.sh"}')"
    run 2 "calibrate path traversal" "$(p Bash '{"command":"bash ~/.claude/skills/sdlc/../../x.sh"}')"
    run 2 "git log chained" "$(p Bash '{"command":"git log; npm test"}')"
    run 2 "git log piped" "$(p Bash '{"command":"git log | sh"}')"
    run 2 "git log subshell" "$(p Bash '{"command":"git log $(npm test)"}')"
    run 2 "git diff to file" "$(p Bash '{"command":"git diff > src/a.patch"}')"
    run 2 "git checkout" "$(p Bash '{"command":"git checkout main"}')"
    run 2 "git with -c" "$(p Bash '{"command":"git -c core.pager=sh log"}')"
    run 2 "git diff ext-diff" "$(p Bash '{"command":"git diff --ext-diff"}')"
    run 2 "newline" "$(p Bash '{"command":"git log\nnpm test"}')"
    ;;
  cross-chain)
    other="$tmp/other"; mkdir -p "$other/.sdlc/k1/work"; : > "$other/.sdlc/k1/plan.md"
    mkdir -p "$other/.sdlc/empty"
    run 0 "Write another repo's chain" "$(p Write "{\"file_path\":\"$other/.sdlc/k1/context.md\"}")"
    [ "$(head -n 1 "$tmp/claudio-orch-s1")" = "$(cd "$other/.sdlc/k1" && pwd -P)" ] || fail "active chain not recorded in the marker"
    run 2 "another repo's dir without chain files" "$(p Write "{\"file_path\":\"$other/.sdlc/empty/plan.md\"}")"
    run 2 "another repo's code" "$(p Edit "{\"file_path\":\"$other/src/a.rs\"}")"
    mkdir -p "$repo/.sdlc/demo/sub"
    run 0 "cwd inside .sdlc, own chain" "$(p Write "{\"file_path\":\"$repo/.sdlc/demo/plan.md\"}" "" "$repo/.sdlc/demo/sub")"
    mkdir -p "$repo/src/deep"
    run 0 "cwd in a subdirectory" "$(p Write "{\"file_path\":\"$repo/.sdlc/demo/context.md\"}" "" "$repo/src/deep")"
    run 2 "nested .sdlc in a chain" "$(p Write "{\"file_path\":\"$repo/.sdlc/demo/x/.sdlc/y/plan.md\"}")"
    ;;
  git-forms)
    run 0 "cd then git status" "$(p Bash '{"command":"cd /r/astra && git status --short"}')"
    run 0 "git --no-pager log" "$(p Bash '{"command":"git --no-pager log --oneline -5"}')"
    run 0 "git log 2>/dev/null" "$(p Bash '{"command":"git log --oneline -5 2>/dev/null"}')"
    run 0 "git status 2>&1 | head" "$(p Bash '{"command":"git status 2>&1 | head -20"}')"
    run 0 "git grep --no-index" "$(p Bash '{"command":"git grep --no-index -n \"fn restore\" crates"}')"
    run 2 "git grep -O" "$(p Bash '{"command":"git grep -Ovim restore"}')"
    run 2 "git log to a file" "$(p Bash '{"command":"git log 2>/tmp/x"}')"
    run 2 "cd then npm test" "$(p Bash '{"command":"cd /r && npm test"}')"
    run 2 "cd with substitution" "$(p Bash '{"command":"cd $(id) && git status"}')"
    run 2 "git checkout file" "$(p Bash '{"command":"git checkout -- src/a.rs"}')"
    for c2 in "git checkout -b feat/t3" "git switch -c feat/t3" "cd /r && git -C /r checkout -b feat/t3"; do
      o=$(p Bash "$(jq -nc --arg c "$c2" '{command:$c}')" | bash "$hooks/orchestrator-guard.sh" 2>/dev/null)
      [ "$(printf '%s' "$o" | jq -r '.hookSpecificOutput.permissionDecision' 2>/dev/null)" = ask ] || fail "$c2 does not ask the developer: $o"
    done
    ;;
  git-write)
    run 0 "git -C status" "$(p Bash '{"command":"git -C /elsewhere status --short"}')"
    run 0 "git -C log" "$(p Bash '{"command":"git -C ../repo-b log --oneline -3"}')"
    run 2 "git -C checkout" "$(p Bash '{"command":"git -C ../repo-b checkout main"}')"
    run 0 "git add" "$(p Bash '{"command":"git add src/a.ts"}')"
    o=$(p Bash '{"command":"git -C /elsewhere commit -F m.txt"}' | bash "$hooks/orchestrator-guard.sh" 2>/dev/null)
    [ "$(printf '%s' "$o" | jq -r '.hookSpecificOutput.permissionDecision' 2>/dev/null)" = ask ] || fail "git -C commit does not ask the developer: $o"
    run 0 "git commit -F" "$(p Bash '{"command":"git commit -F .sdlc/demo/work/commit.txt"}')"
    run 0 "git -C push" "$(p Bash '{"command":"git -C /elsewhere push -u origin feat/x"}')"
    run 2 "git commit --no-verify" "$(p Bash '{"command":"git commit --no-verify -F m.txt"}')"
    run 2 "git push --force" "$(p Bash '{"command":"git push --force"}')"
    run 2 "git commit message with substitution" "$(p Bash '{"command":"git commit -m \"x $(id)\""}')"
    run 2 "agent git commit" "$(p Bash '{"command":"git commit -F m.txt"}' agent-1)"
    run 2 "agent git -C add" "$(p Bash '{"command":"git -C /x add ."}' agent-1)"
    run 0 "agent git status" "$(p Bash '{"command":"git status"}' agent-1)"
    run 0 "clean script" "$(p Bash '{"command":"bash ~/.claude/skills/orchestrate/clean.sh .sdlc/demo/work/T1-x.md"}')"
    ;;
  shared-edit)
    : > "$repo/.sdlc/demo/plan.md"
    printf '%s\n' "$(cd "$repo/.sdlc/demo" && pwd -P)" > "$tmp/claudio-orch-s1"
    o1=$(p Edit "{\"file_path\":\"$repo/src/mod.rs\"}" agent-1 | bash "$hooks/orchestrator-guard.sh" 2>&1)
    [ -z "$o1" ] || fail "first agent warned: $o1"
    o2=$(p Edit "{\"file_path\":\"$repo/src/mod.rs\"}" agent-1 | bash "$hooks/orchestrator-guard.sh" 2>&1)
    [ -z "$o2" ] || fail "same agent warned: $o2"
    o3=$(p Edit "{\"file_path\":\"$repo/src/mod.rs\"}" agent-2 | bash "$hooks/orchestrator-guard.sh" 2>&1); rc=$?
    [ "$rc" = 0 ] || fail "second agent blocked (exit $rc)"
    case "$o3" in *additionalContext*"Read the file again"*) ;; *) fail "second agent not warned: $o3" ;; esac
    o4=$(p Edit "{\"file_path\":\"$repo/src/other.rs\"}" agent-2 | bash "$hooks/orchestrator-guard.sh" 2>&1)
    [ -z "$o4" ] || fail "unshared file warned: $o4"
    ;;
  git-read-more)
    run 0 "git branch --contains" "$(p Bash '{"command":"git branch -a --contains 1c0832d"}')"
    run 0 "git branch --show-current" "$(p Bash '{"command":"git -C /x branch --show-current"}')"
    run 0 "git branch --list pattern" "$(p Bash '{"command":"git branch --list feat/*"}')"
    run 0 "git ls-files" "$(p Bash '{"command":"git ls-files .sdlc/canonical-geometry docs"}')"
    run 0 "git rev-parse" "$(p Bash '{"command":"git rev-parse --abbrev-ref HEAD"}')"
    run 0 "git merge-base" "$(p Bash '{"command":"git merge-base main HEAD"}')"
    run 0 "git ls-tree" "$(p Bash '{"command":"git -C /x ls-tree -d --name-only origin/main .sdlc/ docs/"}')"
    run 0 "git cat-file -p" "$(p Bash '{"command":"git cat-file -p HEAD:Cargo.toml"}')"
    run 2 "git cat-file --batch" "$(p Bash '{"command":"git cat-file --batch"}')"
    run 2 "git branch creates" "$(p Bash '{"command":"git branch feat/x"}')"
    run 2 "git branch -D" "$(p Bash '{"command":"git branch -D feat/x"}')"
    run 2 "git branch -m" "$(p Bash '{"command":"git branch -m a b"}')"
    run 2 "git branch --set-upstream-to" "$(p Bash '{"command":"git branch --set-upstream-to=origin/main"}')"
    ;;
  git-chain)
    run 0 "git reads chained" "$(p Bash '{"command":"git -C /x status --short; git -C /x branch -a --contains 1c0832d; git -C /x log --oneline -5 origin/main"}')"
    run 0 "git read piped to tail" "$(p Bash '{"command":"git ls-files .sdlc docs | tail -60"}')"
    run 0 "git reads with && and grep" "$(p Bash '{"command":"git status --short && git log --oneline | grep K013 | wc -l"}')"
    run 0 "grep regex ending in \$" "$(p Bash '{"command":"git ls-files .sdlc | grep -v -e \"/shots/\" -e \"\\\\.png$\" | head -150"}')"
    run 2 "variable expansion" "$(p Bash '{"command":"git log $HOME"}')"
    run 2 "brace expansion" "$(p Bash '{"command":"git log ${X}"}')"
    run 2 "read then a command" "$(p Bash '{"command":"git log | grep x$ ; rm -rf src"}')"
    run 2 "git read then a command" "$(p Bash '{"command":"git log; cargo test"}')"
    run 2 "piped into sh" "$(p Bash '{"command":"git log | sh"}')"
    run 2 "piped into sort -o" "$(p Bash '{"command":"git log | sort -o out.txt"}')"
    run 2 "piped into uniq with output file" "$(p Bash '{"command":"git log | uniq - out.txt"}')"
    run 2 "background" "$(p Bash '{"command":"git log & cargo test"}')"
    run 2 "commit chained" "$(p Bash '{"command":"git status; git commit -F m.txt"}')"
    run 2 "filter first" "$(p Bash '{"command":"tail src/a.ts | git log"}')"
    run 2 "empty segment" "$(p Bash '{"command":"git log ;; git status"}')"
    ;;
  draft-plan)
    mkdir -p "$repo/.sdlc/demo"
    printf '%s\n' '# Plan' '- **Status**: draft' > "$repo/.sdlc/demo/plan.md"
    a() { p Agent "$(jq -nc --arg t "$1" '{subagent_type:"integrator", prompt:$t}')"; }
    run 2 "T1 with a draft plan" "$(a '[sdlc:demo/T1 est=12m/2500k] baseline')"
    run 0 "T0 with a draft plan" "$(a '[sdlc:demo/T0 est=15m/3000k] inspection')"
    run 0 "untagged Agent" "$(a 'look something up')"
    run 0 "nested agent T1a (integrator)" "$(p Agent '{"prompt":"[sdlc:demo/T1a est=1m/150k] x"}' agent-1)"
    printf '%s\n' '# Plan' '- **Status**: APPROVED BY ENGINEER' > "$repo/.sdlc/demo/plan.md"
    run 0 "T1 with an approved plan" "$(a '[sdlc:demo/T1 est=12m/2500k] baseline')"
    run 0 "unknown slug" "$(a '[sdlc:nope/T3 est=1m/100k] x')"
    ;;
  series-state)
    mkdir -p "$repo/.sdlc/demo/work"
    printf '%s\n' '# Plan' '- **Status**: APPROVED BY ENGINEER' > "$repo/.sdlc/demo/plan.md"
    printf '%s\n' 'see work/T5.md, work/T6-result.md and work/T7-result.md' > "$repo/.sdlc/demo/work/T8-brief.md"
    s() { p Agent "$(jq -nc --arg t "$2" --arg k "$1" '{subagent_type:$k, prompt:$t}')"; }
    run 2 "three prior artifacts" "$(s integrator '[sdlc:demo/T9 est=5m/700k] prior: work/T7-result.md, work/T6-result.md, work/T5.md')"
    run 0 "two prior artifacts" "$(s integrator '[sdlc:demo/T9 est=5m/700k] work/T7-result.md and work/T6-result.md')"
    run 0 "three plus a state file" "$(s integrator '[sdlc:demo/T9 est=5m/700k] work/T7-result.md work/T6-result.md work/T5.md
state: .sdlc/demo/work/state-stepb.md')"
    run 0 "T0 with four" "$(s integrator '[sdlc:demo/T0 est=5m/700k] work/T1.md work/T2.md work/T3.md work/T4.md')"
    run 2 "three in the cited brief" "$(s integrator '[sdlc:demo/T8 est=5m/700k] brief: .sdlc/demo/work/T8-brief.md')"
    run 0 "scout with three" "$(s scout '[sdlc:demo/T9 est=5m/700k] work/T7-result.md work/T6-result.md work/T5.md')"
    ;;
  read-limit)
    w="$repo/.sdlc/demo/work"
    run 2 "whole T0 artifact" "$(p Read "{\"file_path\":\"$w/T0-inspection.md\"}")"
    run 2 "artifact with limit 200" "$(p Read "$(jq -nc --arg f "$w/T0-inspection.md" '{file_path:$f, limit:200}')")"
    run 0 "artifact with limit 40" "$(p Read "$(jq -nc --arg f "$w/T0-inspection.md" '{file_path:$f, limit:40}')")"
    run 0 "cited line with offset" "$(p Read "$(jq -nc --arg f "$w/T3.md" '{file_path:$f, offset:120, limit:10}')")"
    run 0 "own brief whole" "$(p Read "{\"file_path\":\"$w/T1-brief.md\"}")"
    run 2 "review log whole" "$(p Read "{\"file_path\":\"$repo/.sdlc/demo/review/T1-diff.log\"}")"
    run 0 "spec whole" "$(p Read "{\"file_path\":\"$repo/.sdlc/demo/spec.md\"}")"
    run 0 "plan relative" "$(p Read '{"file_path":".sdlc/demo/plan.md"}')"
    run 2 "source file whole" "$(p Read "{\"file_path\":\"$repo/src/a.ts\"}")"
    run 2 "design doc whole" "$(p Read "{\"file_path\":\"$repo/docs/design/x.md\"}")"
    run 0 "skill file" "$(p Read "{\"file_path\":\"$HOME/.claude/skills/orchestrate/SKILL.md\"}")"
    run 0 "integrator reads code" "$(p Read "{\"file_path\":\"$repo/src/a.ts\"}" agent-1)"
    ;;
  read-image)
    run 0 "screenshot under review/" "$(p Read "{\"file_path\":\"$repo/.sdlc/demo/review/shots/T10/01-general.png\"}")"
    run 0 "JPG outside .sdlc" "$(p Read "{\"file_path\":\"$repo/docs/ref.JPG\"}")"
    run 2 "log under review/ still limited" "$(p Read "{\"file_path\":\"$repo/.sdlc/demo/review/T10.log\"}")"
    ;;
  agent-type)
    run 0 "integrator" "$(p Agent '{"subagent_type":"integrator","prompt":"[sdlc:demo/T0 est=1m/100k] x"}')"
    run 0 "scout" "$(p Agent '{"subagent_type":"scout","prompt":"find x"}')"
    run 2 "reviewer from main" "$(p Agent '{"subagent_type":"reviewer","prompt":"[sdlc:demo/T14 est=1m/100k] x"}')"
    run 2 "verifier from main" "$(p Agent '{"subagent_type":"verifier","prompt":"[sdlc:demo/T13 est=1m/100k] x"}')"
    run 2 "no subagent_type" "$(p Agent '{"prompt":"look around"}')"
    run 0 "integrator launches a reviewer" "$(p Agent '{"subagent_type":"reviewer","prompt":"[sdlc:demo/T14a est=1m/100k] x"}' agent-1)"
    ;;
  quoted-meta)
    run 0 "grep -E with parens and | in quotes" "$(p Bash "$(jq -nc --arg c 'git ls-files .sdlc | grep -E "/(intent|spec|plan)\.md$" | sort | tail -50' '{command:$c}')")"
    run 0 "single-quoted alternation" "$(p Bash "$(jq -nc --arg c "git log --oneline | grep -E 'fix|feat'" '{command:$c}')")"
    run 0 "cut in a pipe" "$(p Bash '{"command":"git ls-files .sdlc | cut -d/ -f2 | sort -u | head -40"}')"
    run 2 "substitution in double quotes" "$(p Bash "$(jq -nc --arg c 'git log "$(id)"' '{command:$c}')")"
    run 2 "backtick in double quotes" "$(p Bash "$(jq -nc --arg c 'git log "`id`"' '{command:$c}')")"
    run 2 "unterminated quote" "$(p Bash "$(jq -nc --arg c 'git log "a | sh' '{command:$c}')")"
    run 2 "real pipe into sh" "$(p Bash '{"command":"git log | grep \"x\" | sh"}')"
    run 2 "quoted then redirect" "$(p Bash "$(jq -nc --arg c 'git log "(x)" > out.txt' '{command:$c}')")"
    ;;
  send-message)
    printf '%s\n' '{"task":"T0","runs_on":"integrator","agent_id":"agT0","min":5}' '{"task":"T9","runs_on":"integrator","agent_id":"agT9","min":2}' > "$repo/.sdlc/demo/actuals.jsonl"
    sm() { p SendMessage "$(jq -nc --arg to "$1" --arg m "$2" '{to:$to, message:$m}')"; }
    run 2 "T12 sent to the T0 integrator" "$(sm agT0 '[sdlc:demo/T12 est=5m/700k] build the table')"
    run 2 "T10 sent to the T9 integrator" "$(sm agT9 '[sdlc:demo/T10 est=5m/700k] go on')"
    run 0 "decision for the same T0" "$(sm agT0 '[sdlc:demo/T0 est=12m/1800k] decision: option B')"
    run 0 "untagged answer" "$(sm agT0 'option B, go on')"
    run 0 "unknown agent" "$(sm agX '[sdlc:demo/T12 est=5m/700k] x')"
    run 0 "agent sends a message" "$(p SendMessage '{"to":"agT0","message":"[sdlc:demo/T12 est=1m/100k] x"}' agent-1)"
    ;;
  no-marker)
    rm -f "$tmp/claudio-orch-s1"
    run 0 "no marker Edit" "$(p Edit "{\"file_path\":\"$repo/src/a.ts\"}")"
    run 0 "no marker Bash" "$(p Bash '{"command":"cargo test"}')"
    : > "$tmp/claudio-orch-s1"
    run 0 "Read with a limit is not blocked" "$(p Read "$(jq -nc --arg f "$repo/src/a.ts" '{file_path:$f, limit:40}')")"
    run 0 "bad session id" "$(jq -nc --arg cwd "$repo" '{session_id:"../x", cwd:$cwd, tool_name:"Edit", tool_input:{file_path:"src/a.ts"}}')"
    ;;
esac
if [ "$fails" -eq 0 ]; then echo "all passed"; exit 0; fi
exit 1
