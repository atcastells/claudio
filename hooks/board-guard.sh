#!/bin/bash
# board-guard: only the person approves or closes Kanvas cards, so the agent
# never writes the board by hand. PreToolUse, matcher
# Edit|Write|MultiEdit|NotebookEdit|Bash. Exit 2 (block) with what to use instead:
#   - any edit of a file named kanvas.json (use the `kanvas` CLI);
#   - Bash that names kanvas.json or $KANVAS_BOARD and may write it (allowlist
#     in lib/cmd.sh, plus the Kanvas CLI);
#   - a writing request to /api/board* or /api/phone from curl, wget or a
#     script, when the project has a board (others may have such a route);
#   - a Kanvas CLI call with --tailscale or --host other than loopback.
# Works from the payload alone (.cwd); no CLAUDE_PROJECT_DIR. A barrier against
# mistakes: a script that builds the name or the route is not seen.
payload=$(cat)
HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tool=$(printf '%s' "$payload" | jq -r '.tool_name // empty' 2>/dev/null)
block() { echo "board-guard: $1" >&2; exit 2; }

case "$tool" in
  Edit|Write|MultiEdit|NotebookEdit)
    f=$(printf '%s' "$payload" | jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' 2>/dev/null)
    f=$(basename "$f" | tr '[:upper:]' '[:lower:]')
    [ "$f" = kanvas.json ] && block "kanvas.json is not edited by hand; use the kanvas CLI (kanvas propose|start|pause|finish|note ...). Only the person approves or closes cards."
    exit 0 ;;
  Bash) ;;
  *) exit 0 ;;
esac

cmd=$(printf '%s' "$payload" | jq -r '.tool_input.command // empty' 2>/dev/null)
printf '%s' "$cmd" | grep -qiE 'kanvas|/api/board|/api/phone' || exit 0
cwd=$(printf '%s' "$payload" | jq -r '.cwd // empty' 2>/dev/null)
. "$HOOK_DIR/lib/cmd.sh"
. "$HOOK_DIR/lib/board.sh"

# One line per simple command: the Kanvas CLI calls, the requests, the rest
cli='^([^[:space:]]*/)?(kanvas|python[0-9.]*([[:space:]]+-[A-Za-z]+)*[[:space:]]+["'"'"']?[^[:space:]]*kanvas\.py["'"'"']?)([[:space:]]|$)'
rest=""; requests=""
while IFS= read -r seg; do
  s=$(cmd_strip "$seg" | sed -E -e 's/^[[:space:]]*((nohup|exec|env|command|time|timeout[[:space:]]+[0-9]+[smh]?|if|then|do)[[:space:]]+)*//')
  s=$(cmd_strip "$s")
  if printf '%s' "$s" | grep -qE -e "$cli"; then
    flags=$(cmd_unquote "$s")
    # argparse accepts any unambiguous start of a flag
    printf '%s' "$flags" | grep -qE -e '[[:space:]]--t[ailsce]*([[:space:]]|$)' && block "the board is not opened to the network (--tailscale); the person runs that."
    if printf '%s' "$flags" | grep -qE -e '[[:space:]]--ho(s|st)?([[:space:]=]|$)'; then
      h=$(printf '%s' "$s" | sed -nE "s/.*[[:space:]]--ho(s|st)?[= ]+[\"']?([^[:space:]\"']*).*/\2/p")
      case "$h" in 127.0.0.1|localhost|::1) ;; *) block "--host '$h' opens the board to the network; only 127.0.0.1, localhost or ::1." ;; esac
    fi
    # The CLI may name the board; only a redirection of its output writes it
    case "$flags" in *'>'*) s="echo >${s#*>}" ;; *) continue ;; esac
  elif printf '%s' "$s" | grep -qE -e '^([^[:space:]]*/)?(curl|wget|https?|xh|python[0-9.]*|node|deno|bun|ruby|perl|php)([[:space:]]|$)'; then
    case "$s" in *'<<'*) requests="$requests $cmd" ;; *) requests="$requests $s" ;; esac
  fi
  rest="$rest$s
"
done <<< "$(cmd_segments "$cmd")"

if printf '%s' "$requests" | grep -qiE '/api/(board|phone)' \
   && { printf '%s' "$requests" | grep -qiE -e '(^|[^A-Za-z]|-X)(put|post|delete|patch)([^A-Za-z]|$)' -e 'urlopen' \
       || printf '%s' "$requests" | grep -qE -e '(^|[[:space:]])-[a-zA-Z]*[dFT]([[:space:]@"'"'"'{]|$)' -e '(^|[[:space:]])-[dFT]' \
         -e '(^|[[:space:]])--(data|json|upload-file|form|post-data|post-file)'; }; then  # -f is not -F
  board_path "${cwd:-.}" >/dev/null && block "the board API is not written to; use the kanvas CLI. GET requests are fine."
fi

cmd_may_write "$rest" 'kanvas\.json|\$\{?KANVAS_BOARD' \
  && block "this command may write the board file; use the kanvas CLI (reads and git add/commit/diff are fine)."
exit 0
