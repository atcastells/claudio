---
name: sdlc
description: Artifact chain for an agentic SDLC. Every stage ends by writing an artifact in git that the next stage reads — intent.md, spec.md, plan.md, the diff with its tests, the PR with its findings, the incident record. Use it when the user says /sdlc, asks to start a new feature, write an intent/spec/plan, prepare a PR, or record an incident. Also when they ask which stage something is in or what comes next.
---

# Agentic SDLC — artifact chain

Six stages. **A stage ends by committing an artifact that the next one reads.**
The commit chain is the audit trail: who asked for what, what the agent
produced, who approved it.

| # | Stage | Writes | Reads | Approves (human) |
|---|-------|--------|-------|------------------|
| 1 | Plan | `intent.md` | the originator's request | Product owner |
| 2 | Design | `spec.md` | `intent.md` | Product owner + policy owner |
| 3 | Build | `plan.md` → diff + tests | `spec.md`, `CLAUDE.md` | Engineer approves `plan.md` |
| 4 | Test | green evals | the diff | Code owner on the PR |
| 5 | Deploy | PR + review findings | `REVIEW.md` | Code owner + release manager |
| 6 | Maintain | `incident.md` → new `intent.md` | monitoring | Service owner |

## Where they live

Repo root, always committed: `.sdlc/<slug>/` holds `intent.md`, `spec.md`,
`plan.md`, `actuals.jsonl` (written by the `task-actuals` hook) and
`incident.md` when it applies; `REVIEW.md` at the root is the review policy.
`<slug>` in kebab-case, derived from the intent. E.g. `.sdlc/search-suggestions/`.

## Routing

With an argument (`/sdlc design`), go to that stage. **Without one**, look at
which artifacts exist in `.sdlc/<slug>/` and propose the next stage without
writing anything yet; if several slugs are open, ask which one.

**Never skip a stage.** If the input artifact is missing, say so and offer to
write it. A `plan.md` without a `spec.md` is built on invented assumptions.

## Stage 1 — Plan → `intent.md`

Capture the idea **in the originator's words**. Do not design here, do not
propose a solution. Template: `templates/intent.md`.

To fill it in or complete it, use the `intent` skill: one question at a time,
with options grounded in the code, and each answer written to the file as it
arrives. If the originator does not know something, it is written down as a
gap — an honest gap is worth more than an invented filler.

Close by asking the product owner to approve before moving to Design.

## Stage 2 — Design → `spec.md`

Read `intent.md`. Turn it into requirements and design, with policies
applied. Template: `templates/spec.md`.

Always apply the rules in `~/.claude/CLAUDE.md`, including the organization
profile if one is installed (data protection, business confidentiality,
credentials). If the design touches personal or sensitive business data, flag
it in the policy section and recommend a review by the compliance contact the
profile names.

Every requirement must trace to a line of `intent.md`. Anything that does not
trace is scope someone added — move it to "out of scope" and say so.

## Stage 3 — Build → `plan.md`, then the diff

Read `spec.md` and the repo's `CLAUDE.md`. Write `plan.md` from
`templates/plan.md`: done means, stop-and-ask, tasks with the test that
proves each, risks; per task who runs it, what it depends on, its estimate.

- **Estimate**: `bash ~/.claude/skills/sdlc/calibrate.sh <repo>` prints the
  starting table and each runner's median actual: estimate with the latter.
- **Route** each task down the ladder (below); **schedule** waves of tasks
  with no pending dependency and disjoint files, and give the critical-path
  wall-clock next to the sequential sum.

**Stop and wait for the engineer's approval before implementing**: no
autonomous mode without an approved plan.

Once approved, write `.sdlc/<slug>/context.md` from `templates/context.md`
(you are its only writer) and implement wave by wave: launch a wave's
subagents in one message, each prompt's first line
`[sdlc:<slug>/T<n> est=<min>m/<ktok>k]` (the `task-actuals` hook measures
it), then "read context.md first". After the wave compare `git diff --stat`
with the plan's files, read every diff, and fold the reports' `Learned:`
lines into `context.md` (no duplicates, ≤ 30 lines, no sensitive data).
TDD: red test first. If a test fails, **fix the code, not the test**. Agents
edit repo files with Edit or Write; shell only for temp files (hooks see it).

Close each task in its *Status* column (done, in progress, blocked + note):
the live list, the resume point and the clock of `main` tasks; track
orchestration on `main` rows so it is measured too. At Build close fill
*Estimate vs actual* from `actuals.jsonl`: estimates, not people. And
no figure reaches the user without a run in which the measurement could have failed.

## Stage 4 — Test → self-verification

Verify first (tests, build, proof in `evidence/`); no broken build reaches review. Main
runs the suite once and passes the result to the `verifier` (its log, one
run per wave), which checks the change and two adjacent flows, and reports.
After fixes rerun only the failed cases and their module (`EVALS_ONLY=...`);
the whole battery runs once more, at the close. A subagent output marked as partial hit its
turn limit: resume it with SendMessage; do not relaunch it.

## Stage 5 — Deploy → PR + findings

Read the repo's `REVIEW.md` (if missing, offer to create it from
`templates/REVIEW.md`). Three passes: bugs/logic, security, and conformance
against `spec.md` + `plan.md`. Launch three `reviewer` subagents in parallel,
one per pass (`bugs`, `security`, `conformance`); you consolidate: open every
cited file:line, drop duplicates, keep the 5 nits that matter most. A dynamic
workflow only when the user asks (it costs several subagent reviews). A plan
is not closed while its *Review* section is empty: verdicts or a waiver.

Classify each finding **Important** or **Nit**, at most 5 nits. Important is
only what would block the merge, with file, line, why it is wrong and how to
demonstrate the failure; what you cannot demonstrate goes to "Unconfirmed".
Human attention moves up a level: not every line, but whether the change does
what the plan intended and whether the risk is acceptable.

Update the module `CLAUDE.md` of each module the change touched (at most 30
lines, `AGENTS.md` symlinked to it) before the PR.
Git is reserved for the developer (see `CLAUDE.md`): prepare the PR, draft
the description and the findings, but **you do not commit or push**. Run
git in its own command, never chained: a chain with git is denied whole.
Production requires `RELEASE_APPROVAL`; the `production-gate` hook checks it.

## Stage 6 — Maintain → `incident.md` → new `intent.md`

When production fails, write `incident.md` (`templates/incident.md`): what
broke, which control failed, impact, root cause. Two mandatory outputs:
1. A new `intent.md` that starts the chain again for the fix.
2. **A permanent eval** in `evals/cases/` of the Claudio repo (or in
   the organization profile if the rule is org-specific); it is installed in
   `~/.claude/evals/`. Every production incident becomes an eval that is
   never removed. If it runs a test in a product repo, set `"repo"` to that
   repo's path: it then runs in that repo's Test stage, not on install.

## Session, context and cost

Every turn resends the whole conversation; most of it comes from cache, and
what costs is extra turns and output. Sources: the Opus 5.5 and Sonnet 5.5
guides and "what a task costs" (claude.dev, 2026).

- **One stage, one cut.** Closing a stage writes its artifact: that is the
  natural pause for `/compact` or, when switching slug, `/clear`. The next
  session resumes from the artifact and the *Status* column, not from memory.
- **Do not break the cache mid-session**: switching model, toggling fast mode
  or connecting MCP servers rewrites it; do it at the start or after a cut.
  Effort is different: with an API key or subscription, changing it keeps the
  cache on Opus 5.5; on Bedrock, Vertex or a gateway it clears it.
- **Effort and model ladder.** `medium` by default → `high` after two failed
  attempts → `xhigh` for complex problems → `/advisor` with Fable 5.2 at
  decision points (it advises and returns a plan, Opus keeps executing; the
  cache stays). Lower effort with the setting, not by asking for less.
- **Down the ladder.** A lookup that needs more than two searches, or a file
  you cannot place, logs and test output → `scout` (Haiku 5.5): ask for paths
  and lines, not contents; over 100K prompt tokens it costs 5×.
  Haiku never edits. A clear spec, listed files and a test → `implementer`
  (Sonnet 5.5); verification and review → `verifier` / `reviewer` (Sonnet
  5.5); integration, decisions and unclear code stay in the main session. Pin each agent's `model` in its definition; do not set
  `CLAUDE_CODE_SUBAGENT_MODEL`, which moves every agent at once. Check the
  evidence of each subagent (open the file:line it cites) and consolidate.
- **Measure, do not estimate**: `/usage` gives the real cost of the session. Orchestrate mode: the `orchestrate` skill.
