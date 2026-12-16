#!/bin/bash
# Scenarios for the verifier's "Evidence:" line in hooks/subagent-report-check.sh.
# Exit 0 = every scenario behaved.
#   usage: report-evidence-test.sh <path-to-hook>
set -uo pipefail
hook="$1"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
fails=0
fail() { echo "  FAIL $1: $2"; fails=$((fails+1)); }

n=0
# run <agent_type> <message> -> exit code of the hook (stderr in $tmp/err)
run() {
  n=$((n+1))
  jq -n --arg a "$1" --arg m "$2" --arg id "ag$n" \
    '{hook_event_name:"PreToolUse", tool_name:"SubagentHandback", agent_type:$a, agent_id:$id, tool_input:{message:$m}}' \
    | bash "$hook" >"$tmp/out" 2>"$tmp/err"
}

head=$'VERDICT: green\nMutants: not installed\n'
expect() { # expect <label> <want rc> <agent> <message>
  run "$3" "$4"; rc=$?
  [ "$rc" -eq "$2" ] || fail "$1" "expected $2, got $rc"
  if [ "$2" -eq 2 ]; then grep -q 'Evidence: <paths>' "$tmp/err" || fail "$1" "stderr lacks the Evidence format"; fi
}

expect a 0 verifier "${head}Evidence: .sdlc/demo/evidence/home.png, .sdlc/demo/evidence/req.txt"
expect b 0 verifier "${head}Evidence: none (no verify-app map in this repo)"
expect c 2 verifier "${head}Evidence: none"
expect d 2 verifier "${head}Evidence: None ()"
expect e 2 verifier "${head}Evidence: N/A"
expect f 2 verifier "${head}Evidence: -"
expect g 2 verifier "${head}Change behavior: ok"
expect h 0 reviewer $'PASS: bugs\nno findings'

[ "$fails" -eq 0 ] && echo "report evidence scenarios: all passed" || echo "report evidence scenarios: $fails failed"
[ "$fails" -eq 0 ]
