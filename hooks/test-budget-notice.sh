#!/bin/bash
# test-budget-notice: at session start, once a day per repo, names the modules
# over the test budget (lib/test-budget.sh) and proposes /tests-prune for each
# to the main session. ASTRA 2026-11-23: astra_sim at 697 tests, the supervisor
# that proposed the prune was never launched and /tests-prune was never used.
# SessionStart (startup|clear). Never blocks: always exit 0.
# CLAUDIO_TEST_BUDGET=<n> changes the budget (default 300); =off silences it.
payload=$(cat)
[ "${CLAUDIO_TEST_BUDGET:-}" = off ] && exit 0
src=$(printf '%s' "$payload" | jq -r '.source // "startup"' 2>/dev/null)
case "$src" in startup|clear) ;; *) exit 0 ;; esac
proj="${CLAUDE_PROJECT_DIR:-$(printf '%s' "$payload" | jq -r '.cwd // empty' 2>/dev/null)}"
[ -n "$proj" ] && [ -d "$proj" ] || exit 0
root=$(git -C "$proj" rev-parse --show-toplevel 2>/dev/null) || exit 0

dir="${CLAUDIO_STATS_DIR:-$HOME/.claude/workflow/stats}"
today="${CLAUDIO_TODAY:-$(date -u +%Y-%m-%d)}"
stamp="$dir/test-budget-$(printf '%s' "$root" | cksum | tr -d ' \t')"
[ "$({ cat "$stamp"; } 2>/dev/null)" = "$today" ] && exit 0
mkdir -p "$dir" 2>/dev/null && printf '%s\n' "$today" > "$stamp"

over=$(bash "$(dirname "$0")/lib/test-budget.sh" "$root" "${CLAUDIO_TEST_BUDGET:-300}" 2>/dev/null)
[ -n "$over" ] || exit 0
# module names are repo paths, i.e. data from the repo: only a plain path
# charset goes into the session context, quoted
lines=$(printf '%s\n' "$over" | awk -F'\t' '$1 ~ /^[A-Za-z0-9._\/-]+$/ && length($1) <= 100' | head -n 5 \
  | awk -F'\t' '{ printf "  - `%s`: %s -> `/tests-prune %s`\n", $1, $3, $1 }')
[ -n "$lines" ] || exit 0
msg="Claudio: modules over the test budget in this repo:
$lines
Propose the prune to the developer in one line at the end of your first answer (do not interrupt the task): they type \`/tests-prune <module>\`, which measures tests, time and mutation score before merging anything. Said once a day per repo."
jq -n --arg m "$msg" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $m}}'
exit 0
