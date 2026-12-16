#!/bin/bash
# supervisor-notice: at session start, when sessions of the last 7 days carry
# flags (Claudio Stats) and no supervisor report was written in 7 days, tells
# the main session to propose `/claudio-stats report` in one line. At most one
# notice a week (stamp `supervisor-notice`). Figures only: never flags, projects
# or other store content.
# SessionStart (startup|clear). Never blocks: always exit 0.
# CLAUDIO_SUPERVISOR_NOTICE=off silences it.
payload=$(cat)
[ "${CLAUDIO_SUPERVISOR_NOTICE:-}" = off ] && exit 0
src=$(printf '%s' "$payload" | jq -r '.source // "startup"' 2>/dev/null)
case "$src" in startup|clear) ;; *) exit 0 ;; esac

dir="${CLAUDIO_STATS_DIR:-$HOME/.claude/workflow/stats}"
today="${CLAUDIO_TODAY:-$(date -u +%Y-%m-%d)}"
[ -f "$dir/sessions.jsonl" ] || exit 0

# cutoff = today - 7 days, computed in jq (no GNU/BSD date differences)
cutoff=$(jq -nr --arg t "$today" '($t + "T00:00:00Z" | fromdateiso8601) - 7 * 86400 | strftime("%Y-%m-%d")' 2>/dev/null)
[ -n "$cutoff" ] || exit 0
old() { # old <file>: true when the file is missing, corrupt or dated before the cutoff
  local v; v=$({ head -n 1 "$1"; } 2>/dev/null | tr -d ' \t\r')
  case "$v" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) [ "$v" \< "$cutoff" ] ;; *) return 0 ;; esac
}
old "$dir/last-report" || exit 0
old "$dir/supervisor-notice" || exit 0

# one row per session (a later collect replaces the row); bad lines skipped
n=$(jq -R 'fromjson? | select(type == "object")' "$dir/sessions.jsonl" 2>/dev/null \
  | jq -s --arg c "$cutoff" 'map(select((.session | type) == "string")) | group_by(.session) | map(last)
      | map(select((.date | type) == "string" and .date >= $c and (.flags | type) == "string" and (.flags | test("\\S")))) | length' 2>/dev/null)
case "$n" in ''|*[!0-9]*|0) exit 0 ;; esac

mkdir -p "$dir" 2>/dev/null && printf '%s\n' "$today" > "$dir/supervisor-notice" || exit 0
msg="Claudio: $n sessions in the last 7 days carry flags (Claudio Stats) and no supervisor report has been written this week. Propose \`/claudio-stats report\` to the developer in one line at the end of your first answer; do not interrupt the task and do not launch it yourself. Said once a week."
jq -n --arg m "$msg" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $m}}'
exit 0
