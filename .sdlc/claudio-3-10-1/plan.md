# Plan: claudio-3-10-1 · Arreglos de la revisión de Astra (3.10.0)

- **Derivado de**: revisión de los transcripts de Astra del 2026-11-20, sobre 3.10.0.
- **Status**: APPROVED (Aaron, 2026-11-20: "si" a preparar la 3.10.1, en el chat del proyecto).
- **Construido** en la rama `feat/3.10.1-fixes` de `~/claude-sdlc`, sobre `feat/3.10.0-testing`. Push, PR y `./install.sh` quedan para el desarrollador.

## Evidencia y arreglo

| # | Visto | Arreglo | Eval |
|---|-------|---------|------|
| 1a | `test-gate.sh:68` `sed -n '...p; t; s...'` → "undefined label" en BSD sed, 41 veces en una sesión | dos `sed -e` sin etiqueta | 132b `bsd-compat` (roja en 3.10.0), 131b |
| 1b | `grep -i 'test'`, `rg "import pytest"` contados como ejecuciones de test | `hooks/lib/cmd.sh`: una búsqueda nunca es un test (test-gate y stats) | 131b, 129a |
| 2 | el principal reutilizó `[sdlc:…/T0]` para otro trabajo → `integrador_duplicado` | duplicado = misma etiqueta **y** descripción; la skill pide descripción propia por trabajo | 129a, 132h |
| 3 | 0 llamadas LSP frente a 707 grep; el aviso de bash-habits no cambió nada | hook `symbol-grep`: bloquea una vez el grep de un símbolo en `.rs`/`.gd` y manda a LSP/`tags`; la segunda vez pasa. `## Symbols` en el brief | 132c, 132d, 132e |
| 4a | orchestrator-guard bloqueó git log/status, `git grep --no-index` y `checkout -b` | admite `cd <dir> &&`, `--no-pager`, `2>/dev/null`, `2>&1`, `git grep` (no `-O`); `checkout -b`/`switch -c` piden confirmación | 132a |
| 4b | production-gate bloqueó un `rg` con "publish" | un comando que solo lee o busca pasa | 10c, 10d, 10e |
| 5 | una tarea de ajuste fino se alargó muy por encima de lo estimado; la batería final se repitió entera | parar al doble de `est` en tareas de ajuste; tras arreglos, solo los casos fallidos y su módulo, la batería completa una vez al cierre | 132f, 132g |

## Elegido sin preguntar

- En el punto 2 he elegido la opción de stats (etiqueta + descripción) en lugar de imponer `T0a`, `T0b`: las letras ya significan "anidada, coste sumado a T0" para hooks y actuals.
- En el punto 3, bloqueo suave (una vez por búsqueda y agente) en lugar de bloqueo permanente: si el repo no tiene LSP ni `tags`, el agente no se queda sin salida.
- El punto 5 es una regla en los agentes, no un hook: el hook de un subagente no sabe qué tarea ni qué estimación lleva.
