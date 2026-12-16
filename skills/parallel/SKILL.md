---
name: parallel
description: Runs several pieces of work at once in one repo without them stepping on each other — one session and one .sdlc/<slug>/ per git worktree, files that do not overlap. Use it when the user wants to work on several things in parallel, opens a second session on the same repo, asks about worktrees, or before proposing to open another session.
---

# Parallel sessions

First trust, then parallel. A repo where the agent still needs correcting gets
worse, not faster, with three sessions.

## Trust level

`trust` in `.claude/workflow.json` of the main checkout; absent means 1.

- **1, supervised**: one session at a time. Do not propose opening more. If the
  person opens another one, help them keep it apart with the rules below.
- **2, parallel**: you may propose another session when the checks below pass.

Only the person changes it, by typing `/trust 1` or `/trust 2`; a hook blocks
you from doing it. Signs that a repo is ready: its fast check and tests run on
their own, the verifier leaves evidence, and the last corrections became
barriers (`/raise-correction`) instead of repeating.

## Before opening another session

All four, or the work goes one after the other:

1. **Its own slug**, with an approved `plan.md`.
2. **Disjoint files.** Compare the `Files` column of every open plan. One
   shared file is enough to say no, lock files and generated files included.
3. **No dependency** on a result of the other session.
4. **The person can review both.** More work waiting in `review` is not speed.

## How

- One worktree per slug: `claude --worktree <slug>`, or the worktree option of
  the app in use. One session per worktree, and no session in the main checkout
  edits the files of another.
- A new worktree starts from the remote's default branch: a plan or a fix that
  is not there yet will be missing. Say so before opening it.
- Git-ignored files (`.env`, local settings) do not travel. The repo lists the
  ones it needs in `.worktreeinclude`; never copy a credential by hand.
- Ports, databases and simulators are shared by all worktrees. Give each
  session its own, or run that part in one session only.
- With a board, every session uses the one in the main checkout (skill
  `board`). Its changes show up there, and the developer commits them there.

## Closing

Merging is the developer's. Report, per session, its branch, its verdict and
what it touched. After one is merged, the others bring in the base branch and
run their tests again before they are called done: green apart does not mean
green together. A worktree with uncommitted work is never removed.
