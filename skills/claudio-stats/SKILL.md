---
name: claudio-stats
description: Claudio's session statistics and supervisor — /claudio-stats shows the last week's figures, /claudio-stats report has the supervisor agent look into flagged sessions and propose harness improvements, /claudio-stats backfill loads every past session, /claudio-stats export <dir> mirrors the CSVs to a folder. Use when the user asks how their sessions are going, what they cost, or what Claudio should improve.
---

# Claudio stats

The `session-stats` hook (Stop and SessionEnd) keeps one metadata-only row
per session in `~/.claude/workflow/stats/sessions.jsonl`: time, cost, tokens,
tests, tool use and Claudio-rule signals. No prompt, code or command text.

Commands (`lib=~/.claude/hooks/lib/session-stats.sh`):

- `/claudio-stats` — summarize the last 7 days from the store with `jq -s`:
  sessions, active hours, cost, % of time in tests, flagged sessions by flag.
  Ten lines, figures only.
- `/claudio-stats report [window]` — launch the `supervisor` agent with the
  window; relay its report and the ids of the proposals it added.
- `/claudio-stats tests [repo] [budget]` — `bash ~/.claude/hooks/lib/test-map.sh <repo> <budget>`:
  tests per module, counted without running them (budget 300 by default).
  Show the modules marked `over_budget` and offer `/tests-prune <module>`.
- `/claudio-stats backfill` — `bash $lib backfill` (a few minutes for
  hundreds of sessions).
- `/claudio-stats export <dir>|off` — `bash $lib export <dir>`: after each
  collect, `sessions.csv` and `proposals.csv` are copied there, where a
  shared spreadsheet can pick them up.

Set `CLAUDIO_STATS_OFF=1` to stop collecting.
