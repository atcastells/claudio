#!/bin/bash
# board-env: SessionStart. Points KANVAS_BOARD at the board of the main checkout,
# so every worktree and subagent uses one board instead of the copy that git
# left in its own worktree. Writes to CLAUDE_ENV_FILE, which Claude Code runs
# before each Bash command. Silent without a board there, or when the person
# already set KANVAS_BOARD.
payload=$(cat)
[ -n "${CLAUDE_ENV_FILE:-}" ] && [ -z "${KANVAS_BOARD:-}" ] || exit 0
. "$(dirname "$0")/lib/board.sh"
cwd=$(printf '%s' "$payload" | jq -r '.cwd // empty' 2>/dev/null)
board=$(board_main "${cwd:-.}") || exit 0
printf 'export KANVAS_BOARD=%q\n' "$board" >> "$CLAUDE_ENV_FILE" 2>/dev/null
exit 0
