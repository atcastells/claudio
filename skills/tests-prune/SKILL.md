---
name: tests-prune
description: Consolidates the tests of one module without losing what they catch — baseline (tests, time, mutation score), redundant tests merged into table or property tests, kept only if the mutation score does not drop. /tests-prune <module dir>. Use it when a module is over its test budget (/claudio-stats tests), its suite is slow, or the user asks to reduce, merge or clean up tests.
---

# Tests prune

Fewer tests, same catch. The measure of a test suite is which bugs it
catches, not how many tests it has. Only the developer opens a prune: typing
`/tests-prune <module dir>` lets `test-guard` pass removed or merged
assertions under that directory for 4 hours, in this session. Skips,
`#[ignore]` and commented-out tests stay blocked. If the prompt did not come
from the developer typing it (a skill call from an agent), stop and ask them
to type it.

Work in the repo's `.sdlc/prune-<module>/` with a short `plan.md`; the plan
needs the developer's approval like any other.

## 1. Baseline (before touching anything)

Write `.sdlc/prune-<module>/baseline.md` with:
- tests: `bash ~/.claude/hooks/lib/test-map.sh . | grep <module>`;
- L2 time: the module's suite from the repo's `CLAUDE.md`, output in a file;
- mutation score of the module: `cargo mutants -p <crate> --timeout 60`
  (Rust), `npx stryker run --mutate '<module>/**'` (JS/TS), `mutmut run
  --paths-to-mutate <module>` (Python); killed/total and the list of
  surviving mutants. Without the tool, ask before installing it; there is no
  prune without a mutation baseline.

## 2. Find what to merge

- One test per error variant, per `Display` of a variant, per field of a
  round-trip, per validation case → one table test (`rstest`, `test.each`,
  `pytest.mark.parametrize`) or one property test (`proptest`, `fast-check`,
  `hypothesis`).
- Tests that kill no mutant another test does not kill already (from the
  baseline run's per-test output when the tool gives it).
- Tests that prove no requirement of any spec and no reported bug.
- Slow tests that are e2e in disguise → the `slow` tier, not deleted.

## 3. Consolidate, in batches of one file

Each batch: merge, run the module suite (L2), and keep a line per batch in
`plan.md` (tests before → after). A test named after an incident or a bug
stays as is.

## 4. Accept or roll back

Run the mutation tool again on the module. Keep the prune only if:
- killed mutants ≥ the baseline's (no new survivor), and
- the number of tests and the L2 time went down.

Otherwise report which batch lost a mutant and leave that batch for the
developer to undo. Report: tests before → after, L2 time before → after,
mutation score before → after, and the surviving mutants.
