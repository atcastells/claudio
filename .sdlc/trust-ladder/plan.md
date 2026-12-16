# Plan: trust-ladder, versión 3.12.0 (confianza)

- **Derived from**: `spec.md` (R1 a R6; R7 a R10 son de la 3.13.0, con su propio plan)
- **Status**: APPROVED BY ENGINEER (Aaron, 2026-12-16)
- **Nothing is implemented until this file is approved.**

## Done means

R1 a R6 cumplen su criterio de `spec.md`; `bash evals/run.sh` verde, también
con el perfil de la organización; `scripts/check-public.sh` exit 0; instalación
limpia en un `HOME` temporal verde; `VERSION` 3.12.0 con `CHANGELOG.md` y
`migrations/3.12.0.md`. La instalación real en `~/.claude` se pide aparte.

## Before starting

La 3.11.0 está sin commit y toca `VERSION` y `CHANGELOG.md`, igual que este
plan. Primero va su commit; después, la rama `feat/3.12.0-trust-ladder` desde
esa punta. Las dos cosas son del desarrollador, salvo que las encargue.

Línea base medida el 2026-12-16 sobre la 3.11.0 sin commit: 498 bien y 1 mal;
con el perfil, 508 y 2. `113b` falla porque existe un archivo ajeno `x` en la
carpeta temporal de macOS, donde el test busca ese nombre; una copia del test
en otra carpeta pasa. El caso de evals
simultáneos falló una vez con el perfil y pasó dos veces por separado.

## Stop and ask if

- Un caso existente se pone rojo por un motivo ajeno a R1-R6.
- El texto no cabe en los presupuestos: núcleo 80 líneas, perfil compuesto 110,
  skill `sdlc` 162 (hoy está justo en 162).
- Hace falta tocar `test-gate`, `orchestrator-guard` o `symbol-grep`.
- The task needs to open windows or apps on the developer's screen.

## Tasks

| # | Task | Files | Test that proves it | Requirement (spec) | Runs on | Depends | Est | Status |
|---|------|-------|---------------------|--------------------|---------|---------|-----|--------|
| T1 | Skill `raise-correction` (buscar otros casos, elegir capa, frenar y luego limpiar). La plantilla de `CLAUDE.md` y `/rules` la nombran antes de escribir prosa | `skills/raise-correction/SKILL.md`, `skills/repo-setup/templates/CLAUDE.md`, `skills/rules/SKILL.md` | 2 casos 135a*: orden de capas en la skill; plantilla con la prosa como último recurso | R1 | main | — | 3m/1.4M | done (cause: none; el script de orden de capas es una prueba más de las previstas) |
| T2 | Hallazgo repetido = capa a la que sube, en la política de revisión y en el supervisor. El supervisor deja la marca `last-report` al acabar | `skills/sdlc/templates/REVIEW.md`, `agents/supervisor.md` | 2 casos 135b*: uno por archivo | R2, R3 | main | — | 3m/1.4M | done (cause: none) |
| T3 | Hook `supervisor-notice` al iniciar sesión: sesiones marcadas en 7 días y sin `last-report` en 7 días. Como mucho un aviso semanal; `CLAUDIO_SUPERVISOR_NOTICE=off` lo calla. Solo muestra cifras | `hooks/supervisor-notice.sh`, `evals/scripts/supervisor-notice-test.sh`, `settings.template.json` | 1 tabla (135c): avisa, no repite, informe reciente, sin marcas, apagado, almacén vacío | R3 | implementer | — | 3m/200k | done |
| T4 | Plantillas `verify-app` y `feature-map.md`; `/repo-setup` las crea si el repo tiene app y ofrece el comando rápido de T6. `check.sh` avisa si falta la skill o si `.sdlc/*/evidence/` no está ignorado | `skills/repo-setup/templates/verify-app/SKILL.md`, `skills/repo-setup/templates/verify-app/feature-map.md`, `skills/repo-setup/SKILL.md`, `skills/repo-setup/check.sh`, `evals/scripts/repo-setup-verify-app-test.sh` | 1 tabla (135d): app sin skill, app con skill, repo sin app, evidencia sin ignorar | R4, R6 | main | — | 4m/1.6M | done (cause: un pipe con pipefail en el test daba rojo falso; corregido y visto rojo con el check.sh anterior) |
| T5 | El `verifier` lee el mapa, guarda en `.sdlc/<slug>/evidence/` y añade `Evidence: <rutas>` o `Evidence: none (<motivo>)`. El hook devuelve el informe sin esa línea | `agents/verifier.md`, `hooks/subagent-report-check.sh`, `evals/scripts/report-evidence-test.sh`, `evals/scripts/report-check-test.sh`, `evals/cases/82a-report-verifier-ok.json` | 1 tabla (135e): con ruta, `none` con motivo, `none` sin motivo, sin línea, otro agente | R5 | implementer | — | 3m/200k | done (report-check-test.sh no tenía informes de verifier: sin tocar) |
| T6 | `check-on-edit.sh "<comando>" [segundos]`: tras editar, ejecuta el comando con límite de 15 s; si falla, exit 2 y las últimas 40 líneas; si agota el tiempo, avisa sin bloquear | `hooks/check-on-edit.sh`, `evals/scripts/check-on-edit-test.sh` | 1 tabla (135f): pasa, falla, se agota el tiempo, sin comando, `.md` editado | R6 | implementer | — | 3m/200k | done |
| T7 | Cierre: una frase sustituida en el núcleo, otra en `sdlc`, docs, migración y versión. Batería, perfil, check-public e instalación limpia | `global/CLAUDE.md`, `skills/sdlc/SKILL.md`, `CLAUDE.md`, `docs/technical.md`, `.gitignore`, `migrations/3.12.0.md`, `VERSION`, `CHANGELOG.md` | Las cuatro baterías de *Done means* | R1-R6 | main | T1, T2, T3, T4, T5, T6 | 6m/2M | done (cause: las revisiones cambiaron el árbol y la batería se repitió entera. Núcleo 513/1, perfil 524/1, instalación limpia 470/1; el único fallo es 113b, previo) |
| T8 | Verificación del cambio y dos flujos vecinos: informes de los otros agentes e inicio de sesión | — | Informe `VERDICT` | R1-R6 | verifier | T7 | 3.4m/561k | done (amber: sin herramienta de mutación para bash; ningún defecto que bloquee) |
| T9 | Revisión: bugs, seguridad y conformidad, en paralelo | — | Tres informes `PASS` | R1-R6 | reviewer | T7 | 3m/1.7M | done |

T5 cambia el formato exigido al `verifier`, así que el caso 82a y los ejemplos
válidos de `report-check-test.sh` ganan la línea `Evidence:`. Es el cambio que
pide R5, no un test debilitado: ninguna comprobación se quita.

## Schedule

| Wave | Tasks (in parallel) | Longest | Then (main) |
|------|---------------------|---------|-------------|
| 1 | T3, T5, T6 en implementers; T1, T2, T4 seguidas en main | 10m | `git diff --stat` frente a Files y lectura de cada diff |
| 2 | T7 | 6m | — |
| 3 | T8, T9 | 3.4m | corregir hallazgos y repetir solo lo que falló |

- **Estimated wall-clock**: ~20m, sin contar correcciones ni permisos
- **Sequential sum**: ~31m
- **Estimated tokens**: ~9.3M, casi todo lectura de caché

## Order and dependencies

En la ola 1 ningún archivo se comparte. T7 va después porque el texto del
núcleo y la migración citan nombres que fijan T1 a T6.

## Decisiones de diseño

- **El comando de R6 vive en `.claude/settings.json` del repo**, no en
  `workflow.json` como decía la spec. Un hook global que ejecutara un comando
  leído de cualquier repo correría código de un repo ajeno recién clonado. En
  `settings.json` es un hook de proyecto normal de Claude Code. La spec queda
  corregida.
- **El aviso de R3 no lanza al supervisor**: propone `/claudio-stats report`.
- **La evidencia no va a git**: puede pesar o mostrar datos de pantalla.

## Test strategy

Rojo primero en cada tarea. Los hooks se prueban con su payload y un `HOME` y
almacén temporales, en tablas.

- **Unit**: los cuatro scripts nuevos de `evals/scripts/`.
- **Integration**: la batería, una vez al cerrar la ola 1 y otra en T7.
- **Manual verification**: un repo de ejemplo con app, pasado por `check.sh`.

## Verification commands

```
bash -n hooks/*.sh hooks/lib/*.sh install.sh evals/run.sh scripts/*.sh status-line.sh
bash evals/run.sh
WORKFLOW_PROFILE=profiles/<name> bash evals/run.sh
bash scripts/check-public.sh
HOME=$(mktemp -d) ./install.sh --no-profile --verbose
```

## Implementation risks

- macOS no trae `timeout`: T6 necesita su propio límite, sin dejar procesos vivos.
- `subagent-report-check` sirve a cuatro agentes: T5 solo cambia al `verifier`.
- Los repos ya configurados no tendrán `verify-app` hasta `/repo-setup upgrade`;
  hasta entonces el `verifier` trabaja como hoy y explica `Evidence: none`.

## Review

- **bugs**: 0 importantes. Corregidos: límite con cero inicial leído en octal y
  aviso repetido si no se puede escribir la marca. Aceptado: una línea
  `**Evidence:**` en negrita se devuelve una vez.
- **security**: 1 importante, corregido: en un repo sin la migración la
  evidencia podía acabar en un commit. El `verifier` comprueba antes
  `git check-ignore` y, si falla, guarda fuera del repo (135e3). También:
  salida recortada a 300 caracteres por línea, sin cabeceras ni cookies en la
  evidencia, y arranque solo si la configuración no apunta a producción.
- **conformance**: 2 importantes, corregidos: faltaban evals de la capa del
  supervisor (135b3) y de las plantillas de `verify-app` (135d2 a 135d4).

## Estimate vs actual

De `actuals.jsonl`. T2, T4 y T7 no tienen medida de cierre: su estado se cambió
desde un script y no con Edit.

| # | Runs on | Est | Actual | Deviation | Cause |
|---|---------|-----|--------|-----------|-------|
| T1 | main | 3m/1.4M | 2.9m/1.3M | -3 % | none |
| T3 | implementer | 3m/200k | 1.1m/287k | -63 % | tarea más corta de lo previsto |
| T5 | implementer | 3m/200k | 2.1m/408k | -30 % / +104 % tok | 31 casos vecinos comprobados |
| T6 | implementer | 3m/200k | 0.9m/154k | -70 % | tarea más corta de lo previsto |
| T8 | verifier | 3.4m/561k | 8.7m/1.7M | +156 % | cuatro comprobaciones reales y dos flujos vecinos |
| T9 | reviewer (3) | 3m/1.7M | 4.9m/1.9M | +63 % | la pasada de bugs probó muchos casos límite |

## Outside this plan

Tablero Kanvas, `board-guard`, nivel de confianza y worktrees (3.13.0);
disparadores externos; subir a GitHub las versiones pendientes.

---
Next stage: Build implements, Test verifies, Deploy opens the PR.
