# Plan: claudio-3-10-3 · adopción: test-gate que bloquea, symbol-grep sin falsos positivos y la poda que llega a la sesión

- **Derivado de**: revisión de 15 sesiones de ASTRA desde el 2026-11-20 (388 subagentes): test-gate 0 bloqueos y 3 avisos con 86 reejecuciones sin editar; «install verification failed» en todas las sesiones con versión y ninguna versión desde el 21/11 ~22:00; symbol-grep 101 bloqueos con ~21 falsos positivos y 12 repeticiones idénticas que pasaron; Grep 0 usos frente a 3.395 greps por Bash de integradores; tests-prune 0 usos, supervisor 0 lanzamientos, astra_sim con 697 tests.
- **Status**: APPROVED (Aaron, 2026-11-23, por la sesión coordinadora del proyecto).
- **Construido** en la rama `feat/3.10.3-adoption` de `~/claude-sdlc`, sobre `feat/3.10.2-lsp`. Push, PR y `./install.sh` quedan para el desarrollador.

## Evidencia y arreglo

| # | Visto | Causa | Arreglo | Eval |
|---|-------|-------|---------|------|
| 1a | «install verification failed» en todas las sesiones con versión; ninguna versión desde el 21/11 ~22:00 | Los fallos eran los 5 reales de 3.10.1 en macOS (arreglados en 3.10.2). La verificación de 3.10.2 terminó verde el 21/11 a las 22:00 (461/0), y el aviso solo nombraba la versión cuando fallaba: en verde no quedaba rastro | `workflow-version-check` dice una vez por versión instalada «Claudio X installed; install verification green (N cases)» (`install-verify.announced`) | 110c (escenario b, rojo antes) |
| 1b | test-gate: 0 bloqueos, 3 avisos, 86 reejecuciones sin editar | Los logs de ASTRA van con `tee` a `.sdlc/<slug>/review/*.log`, sin trackear ni ignorar: cada ejecución cambiaba la huella del árbol (status + diff + untracked), y la siguiente nunca coincidía. Además la regla era solo un aviso | Huella sin `.sdlc/` ni `*.log`, desde la raíz del repo; clave = el comando desde el runner sin la ruta del log (renombrar el log no cuenta) + directorio + árbol; la repetición idéntica bloquea por defecto (exit 2); `CLAUDIO_TEST_GATE=warn` la deja en aviso | 131b (u-u6 rojas en 3.10.2: 8 fallos) |
| 2a | ~21 falsos positivos: `'^fn \|^struct \|^impl'` con símbolo '', palabras ('step', 'anchor', 'mena'...), alternancias de palabras | Las palabras clave solas no estaban en la lista de parada; una palabra llana bloqueaba con `\b`, `-w` o si `tags` la definía | Una palabra llana nunca es símbolo; bloquean forma de identificador (CamelCase, camelCase, snake_case, CONST_CASE), definición (`fn x`), acceso `\.x`/`::x` o ruta `Kind::Ore`; palabras clave solas y símbolo vacío pasan | 133c (25 fallos en 3.10.2), 133a ajustada |
| 2b | 12 de 30 greps tras un bloqueo eran el comando idéntico | «Once»: la segunda vez pasaba | La búsqueda idéntica (comando Bash o entrada de Grep) se bloquea otra vez, diciendo que ya se bloqueó; una distinta se juzga sola; `CLAUDIO_GREP_OK=1 <búsqueda>` (o en el entorno) pasa siempre | 132c, 133c |
| 3 | Grep 0 usos; 3.395 de 3.600 greps por Bash de integradores; LSP+tags 1 a 34 | El hook ya cubría la herramienta Grep (matcher `Grep\|Bash`); el texto de los agentes no daba el comando de tags ni nombraba el grep por Bash | Párrafo de los 5 agentes con LSP y `## Symbols` del brief: Rust, GDScript y proto, `rg '^Name\t' tags`, grep (herramienta o Bash) solo para texto | 133b ampliada (11 fallos en 3.10.2), 133c comprueba el matcher |
| 4 | tests-prune 0 usos, supervisor 0 lanzamientos, astra_sim 697 tests | La propuesta vivía solo en el supervisor, que nadie lanza | `hooks/lib/test-budget.sh` (test-map + historial diario en `stats/test-map.jsonl`: > 300 tests o +20% frente a un recuento de hace ≥ 7 días) y hook SessionStart `test-budget-notice.sh`: una vez al día por repo, «/tests-prune <módulo>» en la sesión principal. El supervisor usa la misma lib | 133d (nueva) |

## Elegido sin preguntar

- 1b: la repetición idéntica bloquea por defecto; los otros dos avisos de test-gate (suite entera desde un subagente, salida sin fichero) siguen como avisos.
- 2b: «cualquier grep distinto pasa» se lee como «no hereda el bloqueo»: un grep distinto de otro símbolo se bloquea igual; la salida para un repo sin LSP ni tags es `CLAUDIO_GREP_OK=1`.
- 2a: `\.label` y `::label` siguen contando como símbolo (acceso a campo o ruta); `\bcost\b`, `-w cost` y las palabras de `tags` ya no.
- 4: el criterio «L2 > 2 min» no está: no se registra la duración por módulo. El comando es `/tests-prune` (nombre real de la skill).
