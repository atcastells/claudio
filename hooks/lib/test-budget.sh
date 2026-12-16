#!/bin/bash
# test-budget: the modules of a repo over the test budget, each with the
# /tests-prune proposal. Over budget = more tests than the budget (default
# 300) or more than 20% growth against a count at least 7 days old.
#   test-budget.sh <repo> [budget]
# Prints "module<TAB>tests<TAB>reason" per module over budget, biggest first,
# and appends today's counts to the history (one row per repo, module and day):
# ${CLAUDIO_STATS_DIR:-~/.claude/workflow/stats}/test-map.jsonl. Counts only.
# The L2 time (> 2 min) is not here: no per-module duration is recorded.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="${1:-.}"; budget="${2:-300}"
case "$budget" in ""|*[!0-9]*) budget=300 ;; esac
root=$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null) || exit 0
dir="${CLAUDIO_STATS_DIR:-$HOME/.claude/workflow/stats}"
hist="$dir/test-map.jsonl"
today="${CLAUDIO_TODAY:-$(date -u +%Y-%m-%d)}"

map=$(bash "$here/test-map.sh" "$root" "$budget" 2>/dev/null) || exit 0
[ -n "$map" ] || exit 0
now=$(printf '%s\n' "$map" | jq -Rc --arg r "$root" --arg d "$today" \
  'split("\t") | select(length >= 2) | {date: $d, repo: $r, module: .[0], tests: (.[1] | tonumber)}')

old="[]"
[ -f "$hist" ] && old=$(jq -sc --arg r "$root" 'map(select(.repo == $r))' "$hist" 2>/dev/null || echo "[]")

printf '%s\n' "$now" | jq -sr --argjson old "$old" --arg today "$today" --argjson b "$budget" '
  def days($a; $z): (($z + "T00:00:00Z" | fromdate) - ($a + "T00:00:00Z" | fromdate)) / 86400;
  .[] as $m
  | ($old | map(select(.module == $m.module and days(.date; $today) >= 7)) | sort_by(.date) | last) as $w
  | (if $m.tests > $b then "\($m.tests) tests > budget \($b)"
     elif $w != null and $w.tests > 0 and $m.tests > $w.tests * 1.2
       then "\($m.tests) tests, +\((($m.tests / $w.tests - 1) * 100) | floor)% since \($w.date)"
     else empty end) as $why
  | [$m.module, ($m.tests | tostring), $why] | @tsv'

# history: today's rows replace any earlier row of the same day
mkdir -p "$dir" 2>/dev/null || exit 0
{
  [ -f "$hist" ] && jq -c --arg r "$root" --arg d "$today" 'select(.repo != $r or .date != $d)' "$hist" 2>/dev/null
  printf '%s\n' "$now"
} > "$hist.tmp.$$" && mv "$hist.tmp.$$" "$hist"
exit 0
