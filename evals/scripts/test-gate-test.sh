#!/bin/bash
# Scenarios for hooks/test-gate.sh. Exit 0 = every scenario behaved.
#   usage: test-gate-test.sh <path-to-hook>
set -uo pipefail
hook="$1"
fails=0
fail() { echo "  FAIL $1: $2"; fails=$((fails+1)); }
T=$(mktemp -d); export TMPDIR="$T"
repo="$T/repo"; mkdir -p "$repo/src"
git -C "$repo" init -q && printf 'a\n' > "$repo/src/a.rs" && git -C "$repo" add . \
  && git -C "$repo" -c user.email=t@t -c user.name=t commit -qm init
sid="s$$"
# run <command> [agent_id] [agent_type] [event] [tool] -> stdout (stderr in $T/err, exit in $T/rc)
run() {
  jq -n --arg c "$1" --arg a "${2:-}" --arg at "${3:-}" --arg e "${4:-PreToolUse}" --arg t "${5:-Bash}" \
     --arg s "$sid" --arg d "$repo" \
    '{hook_event_name:$e, tool_name:$t, session_id:$s, cwd:$d, tool_input:{command:$c}}
     + (if $a != "" then {agent_id:$a, agent_type:$at} else {} end)' \
  | bash "$hook" 2>"$T/err"; echo $? > "$T/rc"
}
has() { printf '%s' "$1" | grep -q "$2"; }
LOG='2>&1 | tee .sdlc/s/review/t.log | tail -40'

o=$(run "cargo test -p x $LOG"); [ -z "$o" ] || fail a "first filtered run with a log flagged: $o"
o=$(run "cargo test -p x $LOG"); e=$(cat "$T/err")
[ "$(cat "$T/rc")" = 2 ] && has "$e" 'same working tree' || fail b "identical rerun not blocked"
has "$e" '.sdlc/s/review/t.log' || fail b2 "rerun block does not name the log: $e"
printf 'b\n' > "$repo/src/a.rs"
o=$(run "cargo test -p x $LOG"); [ -z "$o" ] || fail c "rerun after a tree change flagged: $o"
printf 'new\n' > "$repo/src/new.rs"
o=$(run "cargo test -p x $LOG"); [ -z "$o" ] || fail c2 "rerun after a new untracked file flagged: $o"
o=$(run "CLAUDIO_FLAKY=1 cargo test -p x $LOG"); [ -z "$o" ] || fail d "first flaky rerun flagged: $o"
o=$(run "CLAUDIO_FLAKY=1 cargo test -p x $LOG"); has "$(cat "$T/err")" 'same working tree' || fail e "second flaky rerun not blocked"
o=$(run 'cargo test -q 2>&1 | tail -20'); has "$o" 'goes to no file' || fail f "no file sink not flagged"
o=$(run 'cargo test --workspace > /tmp/t.log 2>&1'); has "$o" 'goes to no file' && fail g "redirect to a file flagged as no sink"
o=$(run 'npm test >/dev/null 2>&1'); has "$o" 'goes to no file' || fail h "/dev/null counted as a file"
o=$(run "cargo test $LOG" a1 implementer); has "$o" 'whole suite from a subagent' || fail i "whole suite from implementer not flagged"
o=$(run "cargo test --workspace $LOG" a2 verifier); has "$o" 'whole suite' && fail j "whole suite from verifier flagged"
o=$(run "cargo nextest run --workspace $LOG"); has "$o" 'whole suite' && fail k "whole suite from main flagged"
o=$(run "cargo test -p astra_sim restore $LOG" a3 integrator); has "$o" 'whole suite' && fail l "package filter counted as whole suite"
o=$(run "npx vitest run src/a.test.ts $LOG" a4 implementer); has "$o" 'whole suite' && fail m "file filter counted as whole suite"
o=$(run 'git status --short'); [ -z "$o" ] || fail n "non-test command flagged: $o"
o=$(run "grep -rni 'cargo test' docs"); [ -z "$o" ] || fail n2 "grep for a runner flagged: $o"
o=$(run 'rg "import pytest" tests/'); [ -z "$o" ] || fail n3 "rg for pytest flagged: $o"
o=$(run 'cd crates && rg -n "npm test" .'); [ -z "$o" ] || fail n4 "cd then rg flagged: $o"
o=$(run "cargo test -p y > .sdlc/s/review/y.log 2>&1"); o=$(run "cargo test -p y > .sdlc/s/review/y.log 2>&1")
has "$(cat "$T/err")" '.sdlc/s/review/y.log' || fail n5 "rerun with a > log does not name it"
# Astra (3.10.3): the run writes its log into the repo (untracked, not ignored),
# a subagent, a cd prefix and a renamed log: still the same run on the same tree
A='cargo test -p astra_sim restore 2>&1 | tee .sdlc/s/review/T2.log | tail -40'
echo 'mod r;' > "$repo/src/r.rs"   # case l ran this same command on the tree before
o=$(run "$A" a5 integrator); [ "$(cat "$T/rc")" = 0 ] || fail u "first Astra run blocked"
mkdir -p "$repo/.sdlc/s/review"; echo 'finished in 0.31s' > "$repo/.sdlc/s/review/T2.log"; echo '{}' > "$repo/.sdlc/s/actuals.jsonl"
o=$(run "$A" a5 integrator); [ "$(cat "$T/rc")" = 2 ] || fail u2 "Astra rerun with its log in the repo not blocked"
echo 'finished in 0.27s' > "$repo/.sdlc/s/review/T2.log"
o=$(run "cd $repo && $A" a6 integrator); [ "$(cat "$T/rc")" = 2 ] || fail u3 "Astra rerun after cd from another subagent not blocked"
o=$(run "${A/T2.log/T2-again.log}" a6 integrator); [ "$(cat "$T/rc")" = 2 ] || fail u4 "Astra rerun to a renamed log not blocked"
o=$(CLAUDIO_TEST_GATE=warn run "$A" a6 integrator); [ "$(cat "$T/rc")" = 0 ] && has "$o" 'same working tree' || fail u5 "warn mode did not turn the block into a note"
echo 'fn b(){}' >> "$repo/src/a.rs"
o=$(run "$A" a6 integrator); [ "$(cat "$T/rc")" = 0 ] || fail u6 "Astra rerun after a code change blocked"
o=$(run 'cargo test --no-run'); [ -z "$o" ] || fail o "--no-run flagged: $o"
o=$(run 'cargo test' '' '' PostToolUse); [ -z "$o" ] || fail p "PostToolUse not ignored"
o=$(run 'cargo test' '' '' PreToolUse Read); [ -z "$o" ] || fail q "other tool not ignored"
o=$(run 'cargo test -q'); printf '%s' "$o" | jq -e '.hookSpecificOutput.hookEventName=="PreToolUse"' >/dev/null || fail r "output is not hook JSON"
[ "$(cat "$T/rc")" = 0 ] || fail r2 "warn mode did not exit 0"
o=$(CLAUDIO_TEST_GATE=block run 'cargo test -q'); [ "$(cat "$T/rc")" = 2 ] && has "$(cat "$T/err")" 'goes to no file' || fail s "block mode did not block"
o=$(CLAUDIO_TEST_GATE=off run 'cargo test -q'); [ -z "$o" ] && [ "$(cat "$T/rc")" = 0 ] || fail t "off mode not silent"

rm -rf "$T"
[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
