# Spec: integrator-warm-start

- **Derived from**: `intent.md`
- **Status**: draft
- **Approved by**: Aaron

## Requirements

| # | Requirement | Traces to (intent) | Acceptance criterion |
|---|-------------|--------------------|----------------------|
| R1 | `symbol-grep` deja pasar una búsqueda cuyo destino está bajo un directorio `.sdlc/`: la ruta de Grep, el destino de un `cd` al principio del comando Bash, un argumento de ruta de la primera orden, o el `cwd` del payload | symbol-grep en copias sin índice | `cd /r/.sdlc/s/review/T1/variant && grep -rn 'face_lean' --include='*.rs' .` → exit 0; Grep `{"pattern":"face_lean","path":"/r/.sdlc/s/review/x.rs"}` → 0; `grep -rn 'face_lean' --include=*.rs crates` sigue → 2 |
| R2 | Una serie de tareas sobre el mismo paso comparte un fichero de estado `.sdlc/<slug>/work/state-<serie>.md` (≤ 40 líneas: interruptores, comandos, cifras de partida, reglas vigentes, defectos abiertos; sin historia). El brief lo nombra con una línea `state:`; el integrator lo lee en lugar de los artefactos previos y lo reescribe entero antes de informar (lo crea si no existe) | Arranque caro de la serie | Texto en `agents/integrator.md`, `skills/orchestrate/SKILL.md` y `templates/brief.md` (caso de agujas) |
| R3 | `orchestrator-guard` bloquea el lanzamiento de un `integrator` cuyo prompt, o el brief que cita, nombra 3 o más artefactos `work/T<n>…md` distintos de otras tareas, salvo T0 o si nombra un `state-*.md`. El mensaje dice que pase el estado al fichero de la serie | El orquestador citaba 4 artefactos como estado | Escenarios en `orchestrator-guard-test.sh`: 3 citados → 2; 2 citados → 0; 3 citados + `state:` → 0; T0 con 4 → 0; 3 en el brief citado → 2 |

## Design

- **R1** (`hooks/symbol-grep.sh`): antes del cálculo de `hit`, `in_sdlc` = 0 si `.sdlc/` aparece como segmento de ruta en: `tool_input.path` (Grep); el destino del primer `cd` del comando (antes de `cmd_strip`) o la primera orden (`$first`) (Bash); o `cwd`. En ese caso `exit 0`. Comentario de cabecera con la medida de T138. Una búsqueda que mezcla `crates/` y `.sdlc/` pasa: rara y documentada.
- **R2** (texto): `integrator.md` «What you receive» añade la línea del estado; «What you report» añade reescribirlo. `orchestrate/SKILL.md` «Delegating» añade una frase: una serie comparte `state-<serie>.md`, el brief lo nombra, nunca los artefactos previos. `templates/brief.md` añade `## State` con `state: .sdlc/<slug>/work/state-<serie>.md` (borrar si no es una serie).
- **R3** (`hooks/orchestrator-guard.sh`, rama `Agent|Task`, solo `subagent_type=integrator`): tras leer `tag`, si `task != T0` y el texto (prompt + el brief `work/T<n>-brief.md` que el prompt cite, si existe bajo la cadena) no contiene `state-`, contar `work/T[0-9]+[a-z]?(-[a-z0-9-]+)?\.md` distintos cuyo `T<n>` no sea la tarea propia ni `*-brief.md`; ≥ 3 → exit 2. Va antes de la comprobación de plan en borrador.

## Policy applied

- **Personal data**: none
- **Sensitive business data**: none (los ejemplos de ASTRA citan rutas y nombres de símbolo, no datos)
- **Credentials**: none
- **Decisions about people / high risk**: no

## Out of scope

- Partir los briefs por punto y obligar a usar `implementer` (propuesta 2 de la revisión).
- Partir la sesión madre por fase (propuesta 4) y lecturas parciales de ficheros grandes (propuesta 5).
- Crear `context.md` en la cadena de ASTRA: es del repo ASTRA.

## Risks

| Risk | Impact | Mitigation |
|------|--------|------------|
| R1 deja pasar greps de símbolos en código real que vive bajo `.sdlc/` | Se pierde el empujón a LSP ahí | Bajo `.sdlc/` solo hay copias y medidas; LSP y `tags` no las indexan |
| R3 bloquea una tarea de revisión que cita muchos artefactos | Un relanzamiento | T0 pasa; nombrar un `state-*.md` pasa; el mensaje dice cómo |
| El integrator deja crecer el fichero de estado | Vuelve el coste | Límite de 40 líneas en el texto; el guard ya limita la lectura del orquestador a 40 |
