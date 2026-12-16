# Plan: board-and-parallel, versión 3.13.0

- **Derived from**: `spec.md`
- **Status**: approved
- **Nothing is implemented until this file is approved.**

## Done means

R7 a R13 cumplen su criterio; batería del núcleo, con el perfil y de instalación
limpia en verde; `check-public.sh` pasa leyendo la lista real; `VERSION` 3.13.0
con `CHANGELOG.md` y `migrations/3.13.0.md`.

## Before starting

Rama `feat/3.13.0-board-and-parallel` desde `origin/main`, no desde las ramas
locales anteriores, que conservan el nombre de la organización en su historial.

## Stop and ask if

- T0 muestra que `KANVAS_BOARD` no llega a los comandos de la sesión principal,
  o que T3 Code no ejecuta los hooks de `~/.claude`.
- La lista real de términos encuentra algo en lo ya publicado.
- Hace falta tocar `test-gate`, `orchestrator-guard` o `symbol-grep`.
- The task needs to open windows or apps on the developer's screen.

## Tasks

| # | Task | Files | Test that proves it | Requirement (spec) | Runs on | Depends | Est | Status |
|---|------|-------|---------------------|--------------------|---------|---------|-----|--------|
| T1 | Control de publicación: perfil instalado, commits sin subir en `pre-push` y aviso si solo hay términos de ejemplo. Instalar los hooks de git en este clon | `scripts/check-public.sh`, `scripts/install-git-hooks.sh`, `evals/scripts/check-public-test.sh` | 1 tabla ampliada: 4 filas nuevas | R11 | main | — | 5m/1.5M | done |
| T0 | Comprobar en una sesión real de prueba si lo escrito en `CLAUDE_ENV_FILE` llega a la principal, a un subagente y tras reanudar; y si T3 Code ejecuta los hooks | — | Salida guardada en `review/` | R10, R13 | main | — | 4m/1M | done |
| T2 | `check-on-edit` usa la raíz git del archivo editado | `hooks/check-on-edit.sh`, `evals/scripts/check-on-edit-test.sh` | 2 filas nuevas en su tabla | R12 | implementer | — | 2m/200k | done |
| T3 | `board-guard` antes de la acción: ediciones de `kanvas.json`, escrituras por Bash, API local, `serve --host` y `--tailscale` | `hooks/board-guard.sh`, `evals/scripts/board-guard-test.sh`, `evals/cases/136b-board-guard.json` | 1 tabla: vías bloqueadas y permitidas | R8 | implementer | — | 3m/300k | done |
| T4 | `board-watch`: compara los estados antes y después de un comando Bash y avisa si una tarjeta pasó a `todo` o `done` | `hooks/board-watch.sh`, `evals/scripts/board-watch-test.sh`, `evals/cases/136c-board-watch.json` | 1 tabla: cambia, no cambia, sin tablero, tablero roto | R8 | implementer | T3 | 3m/300k | done |
| T5 | `board-env` al iniciar sesión | `hooks/board-env.sh`, `evals/scripts/board-env-test.sh`, `evals/cases/136d-board-env.json` | 1 tabla: 4 situaciones | R13 | implementer | T0 | 2m/250k | done |
| T6 | `/trust 1` y `/trust 2` en el hook `mode`, y bloqueo del cambio hecho por el agente | `hooks/mode.sh`, `hooks/trust-guard.sh`, `evals/scripts/trust-test.sh`, `evals/cases/136e-trust.json` | 1 tabla: cambia, conserva claves, valor inválido, agente bloqueado, subir versión permitido | R9 | implementer | — | 4m/400k | done |
| T7 | Skills `board` y `parallel`, y la oferta en `/repo-setup` | `skills/board/SKILL.md`, `skills/parallel/SKILL.md`, `skills/repo-setup/SKILL.md`, `skills/repo-setup/templates/workflow.json`, `evals/cases/136a*.json` | 3 casos de contenido | R7, R9, R10 | main | T0 | 5m/1.6M | done |
| T8 | Registrar los hooks, migración, documentación y versión; las tres baterías | `settings.template.json`, `migrations/3.13.0.md`, `docs/technical.md`, `CLAUDE.md`, `VERSION`, `CHANGELOG.md`, `evals/cases/136f*.json` | Baterías de *Done means* | R7-R13 | main | T1, T2, T3, T4, T5, T6, T7 | 25m/2M | done |
| T9 | Revisión: bugs, seguridad y conformidad | — | Tres informes `PASS` | R7-R13 | reviewer | T8 | 5m/1.9M | done |
| T10 | Verificación con dos worktrees y un tablero reales, en carpetas temporales | — | Informe `VERDICT` con evidencia | R7-R13 | verifier | T9 | 9m/1.7M | done |

## Schedule

| Wave | Tasks (in parallel) | Longest | Then (main) |
|------|---------------------|---------|-------------|
| 1 | T2, T3, T6 en implementers; T1 y T0 seguidas en main | 9m | leer cada diff |
| 2 | T4, T5 en implementers; T7 en main | 5m | `git diff --stat` frente a Files |
| 3 | T8 | 25m | — |
| 4 | T9 | 5m | corregir hallazgos |
| 5 | T10 | 9m | repetir solo lo que falló |

- **Estimated wall-clock**: ~55m, la mitad en las baterías; sin contar correcciones
- **Sequential sum**: ~67m
- **Estimated tokens**: ~11M, casi todo lectura de caché

## Order and dependencies

T1 va primero porque protege lo que se publique después. T4 espera a T3 para
usar la misma forma de localizar el tablero. Las revisiones van antes que la
verificación: en la 3.12.0 cambiaron el árbol y hubo que repetir pruebas.

## Test strategy

Rojo primero. Los hooks se prueban con su payload, repos temporales y un
`kanvas.json` ficticio; Kanvas no es dependencia de la batería.

- **Unit**: los scripts de `evals/scripts/` de cada tarea.
- **Integration**: la batería completa en T8 y al cerrar las correcciones.
- **Manual verification**: T10, con la CLI real de Kanvas 0.5.0.

## Verification commands

```
bash -n hooks/*.sh hooks/lib/*.sh install.sh evals/run.sh scripts/*.sh status-line.sh
bash evals/run.sh
WORKFLOW_PROFILE=<perfil> bash evals/run.sh
bash scripts/check-public.sh
HOME=$(mktemp -d) ./install.sh --no-profile --verbose
```

## Implementation risks

- Un guard de Bash por patrones da falsos positivos: las lecturas y `git add`
  de `kanvas.json` tienen que pasar, y van en la tabla.
- `mode.sh` atiende cada prompt: un error ahí afecta a `/vibe` y `/orchestrate`.
- Cada hook nuevo suma tiempo a cada comando: sin tablero, salen al instante.

## Review

Filled in Deploy.

- **bugs**: 4 importantes, corregidos con prueba en rojo antes: los guards
  frenaban commits, PR y lecturas normales, y dejaban pasar un `mv` o `cp`.
  Quedan: un heredoc que nombra el archivo se bloquea, y un comando de más de
  100 KB que nombra el tablero tarda segundos.
- **security**: 3 importantes, corregidos igual: `sed -Ei` pasaba como lectura,
  y dos avisos repetían texto del repo clonado.
- **conformance**: 1 importante, corregido: los casos 136a y 136a3 no
  comprobaban los estados ni la oferta de Kanvas.

Cambios respecto a la tabla: T2, T4 y T5 los hizo la sesión principal; skill
`trust` añadida, porque Claude Code solo acepta un comando que exista;
`hooks/lib/cmd.sh` y `hooks/lib/board.sh` tocados o nuevos; la plantilla
`workflow.json` no cambia (sin la clave, el nivel es 1); T9 se hizo antes que
las baterías de T8 para correrlas una vez.

## Estimate vs actual

Estimado ~55 min sin correcciones; real ~53 min de reloj (13:25Z a 14:18Z), con 8 hallazgos de revisión, 7 del análisis automático y la batería repetida por un fallo de compatibilidad. Núcleo 525/0, perfil 536/0, instalación limpia 482/0. Verificación: verde, evidencia en `evidence/`.

## Outside this plan

Disparadores externos, detección de apps con Makefile, Go o Cargo en
`check.sh`, y activar Kanvas o `/trust 2` en repos concretos.

---
Next stage: Build implements, Test verifies, Deploy opens the PR.
