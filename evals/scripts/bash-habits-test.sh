#!/bin/bash
# Scenarios for hooks/bash-habits.sh. Exit 0 = every scenario behaved.
#   usage: bash-habits-test.sh <path-to-hook>
set -uo pipefail
hook="$1"
fails=0
fail() { echo "  FAIL $1: $2"; fails=$((fails+1)); }
# run <event> <tool> <command> -> stdout of the hook
run() {
  jq -n --arg e "$1" --arg t "$2" --arg c "$3" '{hook_event_name:$e, tool_name:$t, tool_input:{command:$c}}' | bash "$hook"
}
has_edit() { printf '%s' "$1" | grep -q 'A script rewrote a file'; }

o=$(run PostToolUse Bash 'cargo test -q 2>&1 | tail -20'); [ -z "$o" ] || fail a "test note still in bash-habits (moved to test-gate): $o"
o=$(run PreToolUse Bash "perl -pi -e 's/a/b/' src/lib.rs"); [ -z "$o" ] || fail i "PreToolUse not ignored"
o=$(run PostToolUse Read "perl -pi -e 's/a/b/' src/lib.rs"); [ -z "$o" ] || fail j "other tool not ignored"
o=$(run PostToolUse Bash "perl -pi -e 's/a/b/' src/lib.rs"); printf '%s' "$o" | jq -e '.hookSpecificOutput.hookEventName=="PostToolUse"' >/dev/null || fail o "output is not hook JSON"
o=$(run PostToolUse Bash 'git status --short'); [ -z "$o" ] || fail h "git flagged: $o"
py=$'python3 - <<\'EOF\'\np=\'src/a.rs\'; s=open(p).read()\nopen(p,\'w\').write(s.replace(\'a\',\'b\'))\nEOF'
o=$(run PostToolUse Bash "$py"); has_edit "$o" || fail k "python rewrite not flagged"
pyt=$'S=$(mktemp -d); python3 - <<\'EOF\'\nopen(\'/tmp/x\',\'w\').write(\'1\')\nEOF'
o=$(run PostToolUse Bash "$pyt"); [ -z "$o" ] || fail l "temp-file script flagged: $o"
o=$(run PostToolUse Bash "perl -pi -e 's/a/b/' src/lib.rs"); has_edit "$o" || fail m "perl -pi not flagged"
o=$(run PostToolUse Bash "python3 - <<'EOF'
import json; print(json.load(open('a.json')))
EOF"); [ -z "$o" ] || fail n "read-only script flagged: $o"

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
