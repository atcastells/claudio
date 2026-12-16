# Spec: escalera de correcciones, evidencias, tablero y worktrees

- **Derived from**: `intent.md`
- **Status**: approved
- **Approved by**: Aaron, 2026-12-16 (primero 3.12.0; 3.13.0 después)

## Punto de partida (comprobado el 2026-12-16)

| Idea | Qué tiene Claudio 3.11.0 | Hueco |
|---|---|---|
| Supervisar primero | Aprobación de `plan.md`, modos Spec y Vibe, estadísticas por sesión | Nada dice cuándo un repo está listo para varias sesiones |
| Subir correcciones repetidas | `incident.md` acaba en eval; hay hooks deterministas | La plantilla de `CLAUDE.md` manda el error repetido a prosa ("What Claude gets wrong"), una de las capas débiles. `/rules` también escribe prosa |
| Verificar con evidencias | El `verifier` prueba el comportamiento y dos flujos vecinos | No guarda capturas ni trazas, y no hay mapa de funcionalidades |
| Paralelizar | Olas de subagentes y `/orchestrate` dentro de una sesión | No hay guía para varias sesiones en worktrees |
| Tablero | Columna *Status* de cada `plan.md` | No hay vista de todos los trabajos abiertos |
| Disparadores externos | Nada | Se deja fuera por ahora |

Además, `~/.claude/workflow/stats/` tiene 561 sesiones y no existe
`proposals.jsonl`: el `supervisor` no tiene ninguna propuesta guardada.

## Requirements

### 3.12.0: confianza

| # | Requirement | Traces to (intent) | Acceptance criterion |
|---|---|---|---|
| R1 | Skill `raise-correction`: busca otros casos del error y elige la capa más fuerte que lo impida: diseño, tipos/lint/CI, test, hook, regla. Explica por qué no una superior. Primero frena casos nuevos; limpiar los antiguos es otra tarea | tweet: subir correcciones | Eval: el orden de capas está en la skill, y la plantilla de `CLAUDE.md` deja la prosa como último recurso |
| R2 | `REVIEW.md` y `supervisor`: un hallazgo repetido nombra la capa a la que debe subir | tweet | Evals de contenido en ambos archivos |
| R3 | Aviso al iniciar sesión, como mucho semanal, si hay sesiones marcadas y ningún informe del supervisor en 7 días | tweet: supervisar sesiones | Eval de hook: avisa, no repite, se puede silenciar |
| R4 | `/repo-setup` crea en repos con app la skill `verify-app` y `feature-map.md`: arranque, cómo llegar a cada función y qué prueba la demuestra | tweet: verificación | Eval de plantilla y `check.sh` avisa si falta |
| R5 | El `verifier` usa ese mapa, guarda la evidencia en `.sdlc/<slug>/evidence/` (ignorada por git) y añade `Evidence:` a su informe | tweet: evidencias | `subagent-report-check` rechaza un informe sin `Evidence:` o sin el motivo de su falta |
| R6 | Comando rápido opcional, declarado como hook de proyecto en `.claude/settings.json`, ejecutado tras cada edición: solo tipos o lint, con límite de tiempo | tweet: capa determinista | Eval de hook: falla, pasa, se agota el tiempo, no configurado |

### 3.13.0: tablero y paralelo

| # | Requirement | Traces to (intent) | Acceptance criterion |
|---|---|---|---|
| R7 | Kanvas opcional por repo. Una tarjeta es un `<slug>`, no una tarea `T<n>`: el detalle sigue en `plan.md` | Kanvas | Eval: la skill `sdlc` define la correspondencia de estados |
| R8 | Hook `board-guard`: el agente no edita `kanvas.json` a mano, no escribe en la API local del tablero y no marca `done` | Kanvas: solo el humano cierra | Eval de hook con cada vía, y los comandos permitidos pasan |
| R9 | Nivel de confianza por repo en `workflow.json` (`trust`: 1 supervisado, 2 paralelo), que solo cambia una persona. Sin valor, 1 | tweet: confianza antes que paralelo | Eval: con 1, la guía de worktrees no propone abrir más sesiones; un hook bloquea que el agente lo cambie |
| R10 | Guía de worktrees: una sesión y un slug por worktree, archivos disjuntos, un solo tablero vía `KANVAS_BOARD` | T3 Code | Prueba real con dos worktrees y un tablero |

## Design

- **Estados**: intent escrito = `proposed`; aprobado por la persona = `todo`;
  en curso = `doing`; verificado, con evidencia y resumen = `review`; cerrado
  por la persona = `done`. La tarjeta no sustituye la aprobación de `plan.md`.
- **Un tablero por repo**: Kanvas usa el `kanvas.json` más cercano. Como se
  versiona, cada worktree tendría su copia; por eso todas las sesiones apuntan
  al del checkout principal.
- **Kanvas no se copia dentro de Claudio**: `/repo-setup` ofrece su instalador
  (`kanvas-board`, MIT) y la persona lo confirma.
- **Presupuesto**: el `CLAUDE.md` instalado con el perfil de la organización ya
  mide 110 líneas, su tope. El núcleo cambia una frase, no suma líneas.
- **Migraciones**: ambas versiones tocan plantillas, así que llevan
  `migrations/3.12.0.md` y `migrations/3.13.0.md`.

## Diferencias deliberadas con el repo piloto

- El piloto lanza toda la batería tras cada edición. Claudio midió que el 62 %
  de las ejecuciones de tests se repetían sin cambios (`hooks/test-gate.sh`);
  por eso R6 se queda en tipos o lint.
- El piloto guarda la evidencia en `evidence/`; aquí va junto a su slug y fuera
  de git, porque puede pesar o mostrar datos de pantalla.

## Policy applied

- **Personal data**: ninguno. Tablero, evidencias y mapa usan datos ficticios.
- **Sensitive business data**: ninguno en tarjetas, capturas ni trazas.
- **Credentials**: ninguna. El tablero no tiene contraseña: solo en local.
- **Decisions about people / high risk**: no. El nivel de confianza es del
  repo, no de personas.

## Out of scope

- **Merge automático** y **YOLO de Kanvas**: cierran trabajo sin revisión
  humana, y Claudio exige separación de funciones.
- **Disparadores externos** (alertas, releases): cuando haya un repo en nivel 2
  con resultados. Solo crearían propuestas en el tablero.
- **T3 Code como dependencia**: la guía sirve para cualquier herramienta de
  worktrees.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| No está confirmado que T3 Code cargue los hooks de `~/.claude` | Sesiones sin barreras | Probarlo antes de recomendarlo. Abre los hilos con acceso total por defecto: usar *Supervised* |
| Ninguna fuente da un umbral para pasar a paralelo | Falsa precisión | Lo decide una persona; las estadísticas solo informan |
| Más texto en skills y agentes | Más coste y menos atención | Evals de presupuesto; sustituir antes que añadir |

## Fuentes

- Charla: https://ai.engineer/talks/O_zcc6Xl12g-all-code-is-slop-except-mine
  (texto editado, no la transcripción completa)
- Análisis: https://redreamality.com/blog/lauren-tan-poteto-trust-before-parallel/
  y https://xiaohu.ai/en/article/lauren-tan-all-code-is-slop/. No coinciden en
  el número de capas (5 y 7); sí en poner código y análisis estático arriba.
- Kanvas: https://github.com/XMihura/Kanvas y el código de la 0.5.0
- T3 Code: https://flaviocopes.com/t3-code.md (leído en parte)

---
Next stage: Build reads this file and writes `plan.md`.
