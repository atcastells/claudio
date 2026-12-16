#!/bin/bash
# test-gate: test-run hygiene, checked before a Bash test command runs.
# Measured (Claudio Stats, 521 sessions, Jun-Nov 2026): 62% of test runs
# repeated with nothing changed in between and 52% ran the whole suite, with
# the rules already written in the agents and CLAUDE.md.
# PreToolUse(Bash). Default: check 1 blocks (stderr, exit 2); checks 2 and 3
# are notes (hookSpecificOutput.additionalContext JSON, exit 0). In 3.10.0-3.10.2
# check 1 was only a note and never fired in Astra: its logs are tee'd into the
# repo (.sdlc/<slug>/review/*.log), so each run changed the fingerprinted tree.
# CLAUDIO_TEST_GATE=warn makes every check a note, =block blocks them all,
# =off silences the hook.
#   1. Same test command (from the runner on, log path ignored), same directory
#      and same working tree (git status + diff + untracked files, without
#      .sdlc/ and *.log) as an earlier run in this session: read that run's
#      log instead. `CLAUDIO_FLAKY=1 <command>` passes once per command and tree.
#   2. The whole suite (no test, file or package filter) from a subagent other
#      than the verifier: run the filtered (L1) or module (L2) command; the
#      main session runs the whole suite (L3) once per wave.
#   3. Output to no file (no tee, no > file): keep it in a file and read more
#      from there instead of running the test again.
# A search (grep/rg/ag/ack/git grep first) is never a test run (lib/cmd.sh).
# State: ${TMPDIR:-/tmp}/claudio-testgate-<session_id>. No git repo = check 1 skipped.
# Any other event or tool, or a parse error: silent, exit 0.

payload=$(cat)
mode="${CLAUDIO_TEST_GATE:-rerun}"
[ "$mode" = off ] && exit 0
event=$(printf '%s' "$payload" | jq -r '.hook_event_name // ""' 2>/dev/null)
tool=$(printf '%s' "$payload" | jq -r '.tool_name // ""' 2>/dev/null)
[ "$event" = PreToolUse ] && [ "$tool" = Bash ] || exit 0
cmd=$(printf '%s' "$payload" | jq -r '.tool_input.command // ""' 2>/dev/null)
[ -n "$cmd" ] || exit 0
. "$(dirname "$0")/lib/cmd.sh"
# a search for a runner's name ("grep -i test", rg "import pytest") is not a run
cmd_is_search "$cmd" && exit 0

test_re='(^|[;&|(]|[[:space:]])(cargo (test|nextest)|npm (run )?test|pnpm (run )?test|yarn test|pytest|python3? -m pytest|go test|gradle(w)? test|\./gradlew test|mvn test|npx (jest|vitest)|jest|vitest|flutter test|dart test|dotnet test|bun test)([[:space:]]|$)'
printf '%s' "$cmd" | grep -qE "$test_re" || exit 0
printf '%s' "$cmd" | grep -qE -- '--no-run|--list([[:space:]]|$)|--collect-only' && exit 0

notes=()
hard=0
aid=$(printf '%s' "$payload" | jq -r '.agent_id // ""' 2>/dev/null)
atype=$(printf '%s' "$payload" | jq -r '.agent_type // ""' 2>/dev/null)
sid=$(printf '%s' "$payload" | jq -r '.session_id // ""' 2>/dev/null)

# the part of the command from the test runner on
run_part=$(printf '%s' "$cmd" | grep -oE "$test_re.*" | head -n 1)

# 3. no file sink
sink='\|[[:space:]]*tee[[:space:]]|(^|[^0-9&<>])(&>|>>?)[[:space:]]*[^&[:space:]/]|(&>|>>?)[[:space:]]*/[^d]|(&>|>>?)[[:space:]]*/d[^e]'
if ! printf '%s' "$cmd" | grep -qE "$sink"; then
  notes+=("Test output goes to no file. Run it as \`<command> 2>&1 | tee <log> | tail -40\` and read more of the log with grep or Read instead of running the test again.")
fi

# 2. whole suite from a subagent other than the verifier
filter='(::|[[:space:]]-k[[:space:]]|--filter|[[:space:]]-t[[:space:]]|--grep|--testNamePattern|-run[[:space:]]|\.test\.|\.spec\.|_test\.|test_[A-Za-z0-9_]+\.py|/[^[:space:]]*test|--project|--testPathPattern|EVALS_ONLY=|[[:space:]]-p[[:space:]]|--package[[:space:]=]|--lib([[:space:]]|$)|--test[[:space:]]|[[:space:]]--[[:space:]]+[^-[:space:]]|-E[[:space:]])'
if [ -n "$aid" ] && [ "$atype" != verifier ] && ! printf '%s' "$run_part" | grep -qiE -- "$filter"; then
  notes+=("This runs the whole suite from a subagent. While iterating run the filtered test (L1: a test name, file or module) and, to close the task, the suite of the module you touched (L2: e.g. \`cargo nextest run -p <crate>\`); the repo's CLAUDE.md has both. The main session runs the whole suite (L3) once per wave.")
fi

# 1. same command, same tree
cwd=$(printf '%s' "$payload" | jq -r '.cwd // ""' 2>/dev/null)
dir=$(printf '%s' "$cmd" | sed -nE 's/^cd[[:space:]]+([^;&[:space:]]+).*/\1/p')
case "$dir" in /*) ;; ?*) dir="$cwd/$dir" ;; esac
[ -n "$dir" ] && [ -d "$dir" ] || dir="$cwd"
if printf '%s' "$sid" | grep -qE '^[A-Za-z0-9_-]+$' && [ -n "$dir" ] && git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
  flaky=0
  printf '%s' "$cmd" | grep -qE '(^|[;&[:space:]])CLAUDIO_FLAKY=1[[:space:]]' && flaky=1
  # two plain seds, no branch label: BSD sed (macOS) has no "t;" with an empty label
  log=$(printf '%s' "$cmd" | sed -nE -e 's/.*\|[[:space:]]*tee[[:space:]]+(-a[[:space:]]+)?([^|;&[:space:]]+).*/\2/p' | head -n 1)
  [ -n "$log" ] || log=$(printf '%s' "$cmd" | sed -nE -e 's/.*[^0-9&<>](&>|>>?)[[:space:]]*([^&[:space:]]+).*/\2/p' | head -n 1)
  # the key: the runner on, without the log path (T2-red.log vs T2-again.log)
  norm=$(printf '%s' "$run_part" | sed -E -e 's/^[;&|([:space:]]+//' -e 's/(tee[[:space:]]+(-a[[:space:]]+)?)[^|;&[:space:]]+/\1LOG/g' -e 's/([^0-9&<>](&>|>>?)[[:space:]]*)[^&[:space:]]+/\1LOG/g')
  top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)
  # .sdlc/ and *.log are artifacts and logs, not code: the log this very run
  # writes, actuals.jsonl and plan rows must not make the same tree look new
  tree=$( { git -C "$top" status --porcelain=v1 -- . ':(exclude).sdlc' ':(exclude)*.log' 2>/dev/null
            git -C "$top" diff HEAD -- . ':(exclude).sdlc' ':(exclude)*.log' 2>/dev/null
            git -C "$top" ls-files -o --exclude-standard -- . ':(exclude).sdlc' ':(exclude)*.log' 2>/dev/null | head -n 500 \
              | (cd "$top" && git hash-object --stdin-paths 2>/dev/null)
          } | cksum | tr -d ' \t')
  key=$(printf '%s|%s|%s' "$norm" "$dir" "$tree" | cksum | tr -d ' \t')
  state="${TMPDIR:-/tmp}"; state="${state%/}/claudio-testgate-$sid"
  prev=""; [ -f "$state" ] && [ ! -L "$state" ] && prev=$(grep -E "^$key " "$state" | tail -n 1)
  if [ -n "$prev" ]; then
    used=$(printf '%s' "$prev" | cut -d' ' -f2)
    plog=$(printf '%s' "$prev" | cut -d' ' -f3-)
    if [ "$flaky" = 1 ] && [ "$used" = 0 ]; then
      printf '%s 1 %s\n' "$key" "$plog" >> "$state"
    else
      where="its log"; [ -n "$plog" ] && where="\`$plog\`"
      notes+=("This test already ran with the same command and the same working tree in this session: the result will not change. Read $where with grep or Read instead. A suspected flaky test: \`CLAUDIO_FLAKY=1 <command>\` once.")
      hard=1
    fi
  else
    [ ! -L "$state" ] && printf '%s %s %s\n' "$key" "$flaky" "$log" >> "$state"
  fi
fi

[ ${#notes[@]} -gt 0 ] || exit 0
msg="test-gate: ${notes[*]}"
if [ "$mode" = block ] || { [ "$mode" != warn ] && [ "$hard" = 1 ]; }; then
  printf '%s\n' "$msg" >&2
  exit 2
fi
jq -n --arg m "$msg" '{hookSpecificOutput:{hookEventName:"PreToolUse", additionalContext:$m}}'
exit 0
