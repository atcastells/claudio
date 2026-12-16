#!/bin/bash
# Scenarios for hooks/check-on-edit.sh. Exit 0 = every scenario behaved.
#   usage: check-on-edit-test.sh <hooks-dir>
set -uo pipefail
hooks="$1"
fails=0
fail() { echo "  FAIL $1: $2"; fails=$((fails+1)); }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
unset CLAUDE_PROJECT_DIR
mkdir -p "$T/repo/src" "$T/other"
: > "$T/repo/src/a.ts"; : > "$T/repo/README.md"; : > "$T/other/b.ts"
export CLAUDE_PROJECT_DIR="$T/repo"

# run <file> <command?> [seconds] -> $rc $err $out
run() {
  local f="$1"; shift
  jq -nc --arg f "$f" '{hook_event_name:"PostToolUse", tool_name:"Edit", cwd:env.CLAUDE_PROJECT_DIR, tool_input:{file_path:$f}}' \
    | bash "$hooks/check-on-edit.sh" "$@" >"$T/out" 2>"$T/err"; rc=$?
  out=$(cat "$T/out"); err=$(cat "$T/err")
}

run "$T/repo/src/a.ts" 'true'
{ [ "$rc" = 0 ] && [ -z "$out$err" ]; } || fail pass "rc=$rc out=$out err=$err"

run "$T/repo/src/a.ts" 'i=1; while [ $i -le 50 ]; do echo line$i; i=$((i+1)); done; exit 3'
[ "$rc" = 2 ] || fail fails "rc=$rc"
case "$err" in *'check-on-edit: '*' failed (exit 3)'*) ;; *) fail fails "no header: $err" ;; esac
case "$err" in *line50*) ;; *) fail fails "no tail" ;; esac
case "$err" in *line10$'\n'*|*line10) fail fails "more than 40 lines" ;; esac

run "$T/repo/src/a.ts" "head -c 200000 /dev/zero | tr '\\0' x; exit 1"
[ "${#err}" -lt 2000 ] || fail longline "${#err} bytes back to the agent"

run "$T/repo/src/a.ts" "sleep 30 & echo \$! > $T/pid; sleep 30" 02
[ "$rc" = 0 ] || fail slow "rc=$rc"
case "$(printf '%s' "$out" | jq -r '.hookSpecificOutput.additionalContext' 2>/dev/null)" in *'over 2 seconds'*) ;; *) fail slow "no notice: $out" ;; esac
sleep 0.3
if [ -s "$T/pid" ] && kill -0 "$(cat "$T/pid")" 2>/dev/null; then fail slow "child survived"; kill -9 "$(cat "$T/pid")" 2>/dev/null; fi

run "$T/repo/src/a.ts"
{ [ "$rc" = 0 ] && [ -z "$out$err" ]; } || fail nocmd "rc=$rc $err"
run "$T/repo/README.md" 'exit 1'
{ [ "$rc" = 0 ] && [ -z "$out$err" ]; } || fail md "rc=$rc $err"
run "$T/other/b.ts" 'exit 1'
{ [ "$rc" = 0 ] && [ -z "$out$err" ]; } || fail outside "rc=$rc $err"

# A worktree of the same repo: the check runs there, not in the main checkout
# where CLAUDE_PROJECT_DIR stays. Another repo is still outside.
git -C "$T/repo" init -q
git -C "$T/repo" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m base
for w in "$T/repo/.claude/worktrees/in" "$T/out side"; do
  git -C "$T/repo" worktree add -q --detach "$w" 2>/dev/null
  echo broken > "$w/a.ts"
  run "$w/a.ts" '! grep -q broken a.ts'
  [ "$rc" = 2 ] || fail "worktree $(basename "$w")" "rc=$rc $err"
done
# A project in a subfolder of its repo keeps that subfolder in the worktree
mkdir -p "$T/repo/app" "$T/out side/app"; echo broken > "$T/out side/app/a.ts"
CLAUDE_PROJECT_DIR="$T/repo/app"; run "$T/out side/app/a.ts" '! grep -q broken a.ts'; CLAUDE_PROJECT_DIR="$T/repo"
[ "$rc" = 2 ] || fail "worktree subfolder" "rc=$rc $err"
git -C "$T/other" init -q
run "$T/other/b.ts" 'exit 1'
{ [ "$rc" = 0 ] && [ -z "$out$err" ]; } || fail otherrepo "rc=$rc $err"

[ "$fails" = 0 ] && echo "all passed"
exit "$fails"
