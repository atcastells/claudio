---
task: <slug>/T<n>
from: main
kind: brief
---
<!-- Orchestrate mode, written by the main session, at most 20 lines. -->
## Symbols
Names in Rust, GDScript or proto: LSP first (workspaceSymbol, goToDefinition, findReferences), else `rg '^Name\t' tags`; grep (tool or Bash) is for free text. Copy this line first into every nested prompt.
## Goal
<one line: what is true when the task is done>
state: .sdlc/<slug>/work/state-<series>.md (a series of tasks on one step, instead of citing prior artifacts; delete otherwise)
## Decisions
- <one line each: the choice and, if not obvious, its reason>
## Files and limits
<paths (absolute when the chain is in another repo); only exceptions to the repo's `## Agent defaults` (no git writes, no windows... go there, not here)>
## Done means
<the test or check, when the plan row's is not enough>
## Spec draft
<only for a spec T0: the sections of spec.md / plan.md to write from the
decisions above and the T0 facts. Delete otherwise.>
