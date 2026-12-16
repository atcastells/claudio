# Intent: integrators de una serie arrancan sin releer la cadena, y symbol-grep no bloquea copias sin índice

- **Originator**: Aaron (revisión del thread `thread:subagent:e98afe0c6f23d682` de ASTRA, sesión `7020e461…`)
- **Date**: 2026-11-24
- **Status**: draft
- **Slug**: integrator-warm-start

## The problem, in the originator's words

«Revisa el thread … para ver cómo podemos mejorar el workflow para que pueda ser más eficiente.» De la revisión, elegidos para empezar: el estado vivo del paso y la excepción de symbol-grep.

## Who it affects

Cada integrator de una serie de incrementos en modo Orchestrate (ASTRA, paso B de EST-011: T135–T138, uno cada ~15 min) y cualquier agente que busque en copias de código bajo `.sdlc/`.

## What happens if we do nothing

- T138 llegó a 75 k de contexto en 9 llamadas y a 93 k en 13, antes de su primera edición: leyó `work/T137.md`, `T136.md`, `T135.md` y `T132.md` porque el brief los citaba como «estado». La cadena crece un artefacto por incremento y cada llamada posterior relee ese contexto (2,8 M de caché en T138; 2,4–5,5 M en los incrementos 1–4). La cadena no tiene `context.md`, y el orquestador solo puede leer 40 líneas de un artefacto: no puede condensar el estado él.
- `symbol-grep` bloqueó un `grep` de `face_lean` en `review/T132/variant/`: LSP y `tags` no indexan esa copia (`rg -c '^face_lean\t' tags` = 0), así que el agente gastó 3 llamadas para acabar en `CLAUDIO_GREP_OK=1`. Toda la serie del paso B trabaja en esa copia.

## How we will know it is solved

- En la siguiente serie de ASTRA, el contexto de un integrator antes de su primera edición baja de ~93 k a ≤ 60 k (mismo `jq` sobre el transcript del subagente).
- 0 bloqueos de `symbol-grep` en búsquedas bajo `.sdlc/`.

## Open questions

- Si el umbral «≥ 3 artefactos previos citados» atrapa tareas legítimas de resumen (revisión e informe). La spec lo resuelve dejando pasar T0 y los prompts que nombran un fichero de estado; se revisa con datos tras una semana.
