# Intent: Claudio supervises its sessions and keeps a statistics sheet

- **Originator**: maintainer
- **Date**: 2026-11-20
- **Status**: approved (option A: hook + agent on demand + permanent data sheet)

## The problem, in the originator's words

> "un agente global, Claudio. Que supervisa las sesiones y mantiene un
> artifact de estadisticas" — "un artifact de datos o hoja de calculo
> permanente que mantendra y de allí saldran mejoras." (2026-11-20)

## Facts

- Session analysis so far was manual: transcripts copied to
  `~/session-profile/raw`, Python scripts, a one-off `summary.md`.
- Each analysis of a live session (cost, time, actuals, LSP against grep,
  rule compliance) needed the maintainer to copy transcripts by hand.

## How we will know it is solved

- Every session leaves a row without anyone doing anything.
- The sheet holds every session since June 2026 and grows on its own.
- Proposals come with evidence from the rows, and the maintainer marks each
  one accepted or rejected in the sheet.
