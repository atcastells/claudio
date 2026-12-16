# Plan: integrator-warm-start

- **Derived from**: `spec.md`
- **Status**: APPROVED BY ENGINEER (Aaron, 2026-11-24)
- **Construido** en la rama `feat/3.11.0-integrator-warm-start` de `~/claude-sdlc`, desde la punta de 3.10.3.

## Done means

`symbol-grep` deja pasar búsquedas bajo `.sdlc/` y sigue bloqueando las de `crates/`; `orchestrator-guard` bloquea un integrator con ≥ 3 artefactos previos citados y sin `state:`; el texto de integrator, orchestrate y brief describe el fichero de estado; `bash evals/run.sh` verde (y con el perfil de la organización), `scripts/check-public.sh` exit 0, instalación limpia verde, `VERSION` 3.11.0 con su entrada en `CHANGELOG.md`.

## Stop and ask if

- Hace falta tocar `hooks/test-budget-notice.sh` o `evals/scripts/test-budget-test.sh` (cambios sin commitear ajenos a este plan).
- Un caso existente de `symbol-grep` o `orchestrator-guard` se pone rojo por motivos ajenos a R1/R3.
- `agents/integrator.md` o `SKILL.md` tienen un presupuesto de líneas en algún caso y no cabe el texto.
- The task needs to open windows or apps on the developer's screen.

## Tasks

| # | Task | Files | Test that proves it | Requirement (spec) | Runs on | Depends | Est | Status |
|---|------|-------|---------------------|--------------------|---------|---------|-----|--------|
| T1 | Escenarios rojos de `.sdlc/` y excepción en symbol-grep | `hooks/symbol-grep.sh`, `evals/scripts/symbol-grep-test.sh` | 1: tabla de 4 escenarios en `symbol-grep-test.sh` base (cd a `.sdlc`, Grep path `.sdlc`, cwd `.sdlc` → 0; `crates` → 2), rojo antes | R1 | implementer | — | 10m/800k | done (cause: none; 5 escenarios, 4 rojos antes; 132c/133a/133c verdes) |
| T2 | Bloqueo de integrator con ≥ 3 artefactos previos sin `state:` | `hooks/orchestrator-guard.sh`, `evals/scripts/orchestrator-guard-test.sh` | 1: tabla de 5 escenarios de la spec, rojo antes | R3 | implementer | — | 15m/1.2M | done (cause: none; 6 escenarios, 2 rojos antes; main restringió la excepción a `state-*.md`) |
| T3 | Fichero de estado de serie en integrator, orchestrate y brief | `agents/integrator.md`, `skills/orchestrate/SKILL.md`, `skills/sdlc/templates/brief.md`, `evals/cases/134a-series-state-file.json` | 1: caso 134a con agujas `state-` en los tres ficheros, rojo antes | R2 | main | — | 10m/600k | done (cause: `file_contains` admite una aguja: 134a, 134a2, 134a3, rojos antes; SKILL.md en 80/80 y brief en 20/20) |
| T4 | Casos 134b/134c, versión 3.11.0, CHANGELOG y verificación | `evals/cases/134b-symbol-grep-sdlc-copies.json`, `evals/cases/134c-guard-series-state.json`, `VERSION`, `CHANGELOG.md` | suite verde (núcleo y perfil), `check-public.sh` exit 0, instalación limpia verde | R1, R2, R3 | main | T1, T2, T3 | 15m/1M | done (cause: sin 134b, los escenarios van en el conjunto base que ya corre 132c; núcleo 499/0, perfil de la organización 510/0, check-public exit 0, instalación limpia 456/0; el grep real bloqueado en el thread pasa con el hook nuevo y sigue bloqueado con el instalado) |

Sin `migrations/3.11.0.md`: nada de lo que deja `/repo-setup` en los proyectos cambia.

## Schedule

| Wave | Tasks (in parallel) | Longest | Then (main) |
|------|---------------------|---------|-------------|
| 1 | T1, T2, T3 | 15m | `git diff --stat` frente a los Files |
| 2 | T4 | 15m | — |

- **Estimated wall-clock**: ~30m
- **Sequential sum**: 50m
- **Estimated tokens**: ~3.6M

## Order and dependencies

T1, T2 y T3 tocan ficheros disjuntos. T4 registra los casos que llaman a los scripts de T1 y T2 y cierra la versión.

## Test strategy

Rojo primero en cada tarea; los scripts de escenarios son tablas (una prueba nueva por comportamiento de la spec).

- **Unit**: `bash evals/scripts/symbol-grep-test.sh hooks base`, `bash evals/scripts/orchestrator-guard-test.sh hooks`.
- **Integration**: `bash evals/run.sh` una vez al cerrar la ola 1 y otra en T4; con `WORKFLOW_PROFILE=profiles/<name>`.
- **Manual verification**: el `verifier` reproduce el payload real de T138 (el `grep` bloqueado y el prompt de 4 artefactos) contra los hooks del árbol.

## Verification commands

```
bash -n hooks/*.sh hooks/lib/*.sh install.sh evals/run.sh scripts/*.sh status-line.sh
bash evals/run.sh
WORKFLOW_PROFILE=profiles/<name> bash evals/run.sh
bash scripts/check-public.sh
HOME=$(mktemp -d) ./install.sh --no-profile --verbose
```

## Implementation risks

- `orchestrator-guard` tiene 325 líneas y muchos casos: la comprobación nueva va solo en la rama `Agent|Task` y solo para `integrator`.
- Detectar el `cd` antes de `cmd_strip`: un `cd` con comillas o con `~` debe seguir funcionando.
- `check-public.sh`: los ejemplos de los escenarios no pueden nombrar ASTRA ni EST-011; usar rutas genéricas.

## Review

Filled in Deploy.

## Estimate vs actual

| # | Runs on | Est | Actual | Deviation | Cause |
|---|---------|-----|--------|-----------|-------|

## Outside this plan

- Briefs de un punto y uso real de `implementer` desde el integrator (propuesta 2).
- Sesión madre nueva por fase (propuesta 4) y lecturas por rangos (propuesta 5).
- `./install.sh` real en `~/.claude`, push y PR: según la regla de Kiln/ASTRA, este repo no está cubierto; quedan para el desarrollador.
