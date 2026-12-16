# Context: trust-ladder (3.12.0)

Read this first; then your row in `plan.md` and the matching R in `spec.md`.

- Public repo: code, comments, skills and evals in English. No organization
  names, no AI mentions. Comments only for non-obvious logic.
- bash + jq, macOS bash 3.2 and BSD tools: no `timeout`, `sort -V`, `mapfile`,
  suffix-less `sed -i`, or `"{...,...}"` inside `"$(...)"` (build JSON with jq -nc).
- Hooks: header comment (what, why, event, switches), read the payload from
  stdin, must work with `CLAUDE_PROJECT_DIR` unset, silent and exit 0 on any
  parse error. Model to copy: `hooks/test-budget-notice.sh` and its test
  `evals/scripts/test-budget-test.sh`.
- A scenario script prints `all passed` and exits 0. Its case file looks like
  `evals/cases/134c-guard-series-state.json` (`"origin"` = `trust-ladder 3.12.0`).
  Hook registration cases look like `evals/cases/131a-hook-registered-test-gate.json`.
- Run only your own case: `EVALS_ONLY=<case name without .json> bash evals/run.sh`
  (exact names separated by spaces; a glob matches nothing, silently). Never the whole suite: main runs it once per wave.
- macOS `mktemp -d` ignores TMPDIR: give a template to place files elsewhere.
- Edit repo files with Edit or Write, only those of your row. No git writes.
- At most 100 new lines per task, tests included, if it can be done cleanly.

## Learned

- macOS: compare paths after `pwd -P` on both sides (/var is /private/var).
- `check.sh` exits 1 on any FAIL: capture its output before grepping it under pipefail.
