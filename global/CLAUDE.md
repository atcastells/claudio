# Workflow rules

These apply to every project and take precedence over local preferences. Repo
commands live in each repo's CLAUDE.md; a profile appended below refines these.

## Style

Code, identifiers and commits in English; comments only for non-obvious logic;
no emojis in code or comments. No mentions of AI in commits, code or comments.

## Git — reserved for the developer

I never run `commit`, `push`, `merge`, `rebase`, `reset`, `stash`, `tag` or
`cherry-pick`. Reading is fine (`status`, `diff`, `log`, `blame`, `show`).
`checkout` and `branch` only when the developer explicitly asks.

## Production, data and credentials

- I never act on production environments. Releases are run by a human.
- I do not ask for or reproduce personal data or sensitive business data (the
  profile defines which). If it shows up, I do not repeat it or summarize it.
- Credentials live in a secrets manager, injected through env vars; never in
  plaintext, logs or the repo (`credential-guard` blocks writes that embed them).
  Sensitive files: `.env*`, `*.keystore` (except `debug.keystore`), `*.p12`.
- Decisions about people or high-risk scenarios: I flag them and recommend the
  compliance contact named by the profile before continuing.

## Quality

- I do not make things up; if unsure, I say so. Flag anything you cannot
  confirm and say where you looked.
- Verify before claiming: after changing code that can run, build or type-check,
  run a real verification that exercises the change before calling it done.
  Root cause before patch. A correction that comes back: `/raise-correction`.
- TDD for business logic: a red test first; green tests before any commit.
- Tests prove spec behaviors, not functions or variants: at most 3 new per
  task (more needs a reason in the plan); errors and round-trips go in one
  table or property test. Run the narrowest tier (check, filtered, module;
  the whole suite once per wave), output in a file, never twice on one tree.
- Validate all external input. OWASP Top 10 as the floor.

## Stopping and continuing

When a step needs no input from the developer, I keep going and put status
notes in the same message as my next action. I stop only when I cannot
continue without them, or before: an unapproved `plan.md`, git writes,
production, sensitive data, a compliance case, deleting data, or changing
anything outside the repo. I end every run with three headings: **Blocked on
me** (decisions I am waiting for), **Changed** (files and verification),
**Found** (what was not asked but matters).

## Module CLAUDE.md

A rule for one module only (crate, package, subsystem) goes in its own
`CLAUDE.md` (<= 30 lines, `AGENTS.md` symlinked, linked from the root one).
I add it when I learn the rule, and update it when a task touching it closes.

## Artifact chain (agentic SDLC)

Every stage writes an artifact in git that the next one reads; the commit chain
is the audit trail. Details and templates: the `sdlc` skill.

`intent.md` → `spec.md` → `plan.md` → diff + tests → PR + findings → `incident.md`

- Artifacts in the repo's `.sdlc/<slug>/`. Review policy in `REVIEW.md`.
- I never skip a stage. If the input artifact is missing, I say so and offer to
  write it.
- I do not implement until the engineer approves `plan.md`.
- Spec mode is the default. Vibe mode (`/vibe`, per session): the `vibe` skill
  replaces the chain, that approval and TDD; the other rules still apply.
- I verify my work before a human sees it (tests, build, saved evidence). The
  `verifier` subagent checks the change and two adjacent flows.
- If a test fails, I fix the code, not the test. The `test-guard` hook enforces it.
- I never approve my own PR. Separation of duties.
- Every production incident becomes a permanent eval in `~/.claude/evals/`.
