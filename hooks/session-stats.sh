#!/bin/bash
# session-stats: after each turn (Stop) and at SessionEnd, refreshes this
# session's row in Claudio's statistics (lib/session-stats.sh) in the
# background. Never blocks and never prints; any bad input exits 0.
payload=$(cat)
tp=$(printf '%s' "$payload" | jq -r '.transcript_path // empty' 2>/dev/null)
[ -n "$tp" ] && [ -f "$tp" ] || exit 0
[ -n "${CLAUDIO_STATS_OFF:-}" ] && exit 0
lib="$(dirname "$0")/lib/session-stats.sh"
if [ -n "${CLAUDIO_STATS_SYNC:-}" ]; then
  bash "$lib" collect "$tp" >/dev/null 2>&1
else
  nohup bash "$lib" collect "$tp" >/dev/null 2>&1 &
fi
exit 0
