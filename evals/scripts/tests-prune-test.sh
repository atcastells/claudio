#!/bin/bash
# Scenarios: a typed "/tests-prune <dir>" (hooks/mode.sh) lets test-guard pass
# assertion removals under <dir> for that session only; skips stay blocked.
#   usage: tests-prune-test.sh <hooks-dir>
set -uo pipefail
hooks="$1"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export TMPDIR="$T"
fails=0
fail() { echo "  FAIL $1: $2"; fails=$((fails+1)); }
prompt() { jq -n --arg s "$1" --arg p "$2" '{hook_event_name:"UserPromptSubmit", session_id:$s, prompt:$p}' | bash "$hooks/mode.sh" 2>/dev/null; }
# guard <sid> <file> <old> <new> -> exit code
guard() {
  jq -n --arg s "$1" --arg f "$2" --arg o "$3" --arg n "$4" \
    '{hook_event_name:"PreToolUse", tool_name:"Edit", session_id:$s, tool_input:{file_path:$f, old_string:$o, new_string:$n}}' \
  | bash "$hooks/test-guard.sh" >/dev/null 2>&1; echo $?
}
OLD=$'    assert_eq!(a, 1);\n    assert_eq!(b, 2);'
NEW=$'    assert_eq!(a, 1);'
F=/r/crates/astra_sim/tests/restore.rs

[ "$(guard p1 "$F" "$OLD" "$NEW")" = 2 ] || fail a "removal before the prune not blocked"
o=$(prompt p1 "/tests-prune crates/astra_sim")
printf '%s' "$o" | grep -q 'test prune of crates/astra_sim' || fail b "no prune notice: $o"
[ "$(guard p1 "$F" "$OLD" "$NEW")" = 0 ] || fail c "removal under the pruned dir blocked"
[ "$(guard p1 /r/crates/astra_server/tests/x.rs "$OLD" "$NEW")" = 2 ] || fail d "removal outside the pruned dir passed"
[ "$(guard p2 "$F" "$OLD" "$NEW")" = 2 ] || fail e "another session got the prune"
[ "$(guard p1 "$F" 'fn a() {}' $'#[ignore]\nfn a() {}\nit.skip(')" = 2 ] || fail f "a skip passed during the prune"
o=$(prompt p3 "/tests-prune ../etc")
printf '%s' "$o" | grep -q 'Nothing was allowed' || fail g "a .. path was accepted: $o"
[ ! -s "$T/claudio-prune-p3" ] || fail g2 "a .. path was recorded"
jq -n '{hook_event_name:"SessionStart", session_id:"p1", source:"clear"}' | bash "$hooks/mode.sh" >/dev/null 2>&1
[ "$(guard p1 "$F" "$OLD" "$NEW")" = 2 ] || fail h "prune survived /clear"
[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
