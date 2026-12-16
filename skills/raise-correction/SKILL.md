---
name: raise-correction
description: Turns a correction that keeps coming back into the strongest barrier that can stop it — code design, types/lint/CI, a test, a hook and, only as a last resort, a written rule. Use it with /raise-correction, when the user corrects something for the second time, says "again", "I already told you", "stop doing this", when a review finding repeats, or before writing a line under "What Claude gets wrong".
---

# Raise a correction

A correction that stays in the conversation is lost. One written as prose can
be ignored. A lint rule or a type cannot. Once is a correction; **twice is a
missing barrier**.

## Steps

1. **Name it** in one sentence: what was done, what was expected. Without
   customer data, credentials or sensitive business data.
2. **Look for it**: search the repo for other places that already do it, and
   `CLAUDE.md`, the lint configuration, tests and hooks for a barrier that
   should have stopped it. If one exists, find out why it did not and fix that
   one; do not add a second.
3. **Choose the strongest layer that can stop it**, from the top:

   | # | Layer | It fits when |
   |---|-------|--------------|
   | 1 | **Design** | the wrong pattern can be made impossible to write: a type, one API, a module boundary |
   | 2 | **Static analysis** | a compiler option, a lint rule or a CI check recognizes it; the message says how to do it right |
   | 3 | **Test** | it is a behavior: a test fails if it comes back |
   | 4 | **Hook** | it is something the agent does (a command, an edit), not something in the code |
   | 5 | **Written rule** | it takes judgement: `CLAUDE.md`, a module's `CLAUDE.md`, a skill, or `/rules` if it is personal |

   Say in one line why the layer above does not work. "It is faster to write"
   is not a reason.
4. **Propose it** to the developer: the layer, the files, the cost, and how
   many existing cases there are. Nothing changes before a yes; a change of
   design or of CI goes through the `sdlc` chain.
5. **Stop new cases first.** The barrier goes in failing on the wrong pattern
   (seen red on a real example) and passing on the right one. Existing cases
   go in an explicit, counted exception list that can only shrink.
6. **Clean up the old cases as a separate task.** Until then the agent will
   copy them.
7. **Remove the prose** the new barrier replaces: one source of truth.

## Rules

- Never weaken an existing lint rule, test or hook to fit the new one.
- A barrier for this repo stays in this repo. One that every repo needs is a
  proposal for Claudio, with its eval.
- If nothing above layer 5 works, say so and write the rule: an honest rule is
  better than a lint full of false positives.
