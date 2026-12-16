#!/bin/bash
# check-on-edit: after an edit, runs the repo's fast check (types or lint,
# never tests) and blocks with its last 40 lines when it fails, so the agent
# fixes the error while the edit is fresh. Opt-in per repo, in its own
# .claude/settings.json (a global hook must not run a command read from a repo):
#   PostToolUse, matcher Edit|Write|MultiEdit,
#   command: bash "$HOME/.claude/hooks/check-on-edit.sh" "<command>" [seconds]
# $2 is the limit in seconds (default 15). Over the limit the command and its
# children are killed and the agent is told, without blocking.
# Runs at the root of the checkout or worktree that holds the file. Silent for
# .md files, .sdlc/ and files outside the repo.
payload=$(cat)
cmd="${1:-}"
[ -n "$cmd" ] || exit 0
secs="${2:-15}"
case "$secs" in ''|*[!0-9]*) secs=15 ;; esac
secs=$((10#$secs))  # 08 is not octal
[ "$secs" -gt 0 ] || secs=15
case "$(printf '%s' "$payload" | jq -r '"\(.hook_event_name // "")|\(.tool_name // "")"' 2>/dev/null)" in
  PostToolUse\|Edit|PostToolUse\|Write|PostToolUse\|MultiEdit) ;; *) exit 0 ;;
esac
file=$(printf '%s' "$payload" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
[ -n "$file" ] || exit 0
cwd=$(printf '%s' "$payload" | jq -r '.cwd // empty' 2>/dev/null)
root="${CLAUDE_PROJECT_DIR:-}"
[ -n "$root" ] || root=$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null)
[ -n "$root" ] || root="${cwd:-.}"
[ -d "$root" ] || exit 0
root=$(cd "$root" && pwd -P)
case "$file" in /*) ;; *) file="${cwd:-$root}/$file" ;; esac
fdir=$(cd "$(dirname "$file")" 2>/dev/null && pwd -P) || exit 0
file="$fdir/$(basename "$file")"
# CLAUDE_PROJECT_DIR stays in the main checkout when the edit is in a worktree
# of the same repo: check the tree that holds the file.
common() { git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null; }
repo=$(common "$root")
if [ -n "$repo" ] && [ "$(common "$fdir")" = "$repo" ]; then
  top=$(git -C "$fdir" rev-parse --show-toplevel 2>/dev/null)
  # A project in a subfolder of its repo keeps that subfolder
  sub=$(git -C "$root" rev-parse --show-prefix 2>/dev/null)
  [ -n "$top" ] && [ -d "$top/${sub%/}" ] && root=$(cd "$top/${sub%/}" && pwd -P)
fi
case "$file" in "$root"/*) ;; *) exit 0 ;; esac
case "$file" in *.md|"$root"/.sdlc/*) exit 0 ;; esac

log=$(mktemp "${TMPDIR:-/tmp}/check-on-edit.XXXXXX") || exit 0
trap 'rm -f "$log"' EXIT
# set -m puts the background job in its own process group (pid = pgid), so
# kill -<pid> reaches the command and every child; macOS has no timeout(1).
set -m
( cd "$root" && exec bash -c "$cmd" ) </dev/null >"$log" 2>&1 &
pid=$!
set +m
i=0
while kill -0 "$pid" 2>/dev/null; do
  if [ "$i" -ge $((secs * 10)) ]; then
    kill -KILL -- "-$pid" 2>/dev/null; kill -KILL "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null
    msg="check-on-edit: \`$cmd\` took over $secs seconds and was stopped. Make the check faster or raise the limit in the hook's second argument."
    jq -nc --arg m "$msg" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $m}}'
    exit 0
  fi
  sleep 0.1; i=$((i+1))
done
wait "$pid" 2>/dev/null; rc=$?
[ "$rc" = 0 ] && exit 0
{ echo "check-on-edit: $cmd failed (exit $rc)"; tail -n 40 "$log" | LC_ALL=C cut -c1-300; } >&2
exit 2
