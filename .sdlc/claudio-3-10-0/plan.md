# Plan: claudio-3-10-0 · Estrategia de testing escalable

- **Derivado de**: petición de Aaron (2026-11-20): "un plan de testing escalable, que nos permita ser ágiles sin perder visión… a la mínima tenemos 1000 tests en un módulo".
- **Estado**: APROBADO por Aaron (2026-11-20, "Implementar, solo avisos"): `test-gate` avisa por defecto; `CLAUDIO_TEST_GATE=block` lo convierte en bloqueo. Presupuesto 3 y mutation testing solo si la herramienta está instalada (mi recomendación; Aaron aún no lo ha confirmado).
- **Construido** en la rama `feat/3.10.0-testing` de `~/claude-sdlc`; push, PR y `./install.sh` quedan para el desarrollador.
- **Diferencias con la propuesta**: C4 (quinto rojo seguido) no está en `test-gate`; ya lo cubren la regla de los agentes y el flag `rojo_x5` de Claudio Stats, y detectarlo antes de ejecutar exigiría leer la salida del test.
- **Base**: rama `feat/3.9.0-supervisor` (3.9.0). Global para cualquier proyecto y lenguaje.

## Diagnóstico

| # | Dato | Fuente |
|---|------|--------|
| D1 | 521 sesiones, 13.545 ejecuciones de tests: **62% repiten sin editar**, **52% suite completa**, 37% en rojo | Claudio Stats `sessions.csv` (20 nov) |
| D2 | Ediciones de ficheros de test: 420 en octubre, **1.358 en noviembre** (x3), con un 50% más de ediciones totales | ídem, por mes |
| D3 | `astra_sim`: **697 tests** en un crate (astra: 1.215 en total). `restore.rs` tiene 75: uno por variante de error, uno por round-trip de cada campo nuevo, uno por `Display` de cada error | conteo de `#[test]` en el repo |
| D4 | Las reglas ya existen (filtrar mientras se itera, log en fichero, no relanzar sin cambios, máx. 4 intentos) y **no se cumplen**: `bash-habits` solo avisa | `agents/implementer.md`, `hooks/bash-habits.sh` |
| D5 | Nada limita cuántos tests escribe una tarea, ni mide si sobran. `test-guard` impide borrar aserciones, así que los tests solo crecen | `hooks/test-guard.sh`, `templates/plan.md` |

Conclusión: el problema tiene dos mitades. **Ejecución** (cuándo y cuánto se lanza) ya tiene reglas, pero les falta un mecanismo que las haga cumplir. **Volumen** (cuántos tests se escriben y cómo se mantienen) no tiene ninguna regla.

## Principio

**La visión no es el número de tests, es qué comportamientos están cubiertos y si los tests detectan un fallo.** Se mide con trazabilidad requisito→test y con mutation testing, no con el contador. La agilidad es ejecutar el subconjunto correcto en el momento correcto.

## La estrategia, en cinco piezas

### A. Escribir menos tests y mejores (presupuesto)

- Un test por **comportamiento del spec**, no por función, variante o campo.
- Patrones obligatorios para lo que hoy genera decenas de tests:
  - variantes de error y su `Display` → **un test de tabla** (`rstest`, `test.each`, `pytest.parametrize`);
  - round-trips y serialización → **un test de propiedad** (`proptest`, `fast-check`, `hypothesis`) o un fixture rico;
  - validaciones → tabla de casos (entrada, error esperado).
- **Presupuesto por tarea: hasta 3 tests nuevos.** Más necesita una línea de justificación en la fila del plan; si no la hay, se para y se pregunta.
- El reviewer señala tests redundantes como `[MINOR]`.

### B. Cuatro niveles de ejecución, declarados por repo

Cada `CLAUDE.md` de repo (vía `repo-setup`) declara los comandos y su tiempo objetivo:

| Nivel | Qué | Cuándo | Quién | Objetivo |
|-------|-----|--------|-------|----------|
| L0 check | compilar tests / typecheck (`cargo check --tests`, `tsc --noEmit`) | tras cada edición | todos | < 15 s |
| L1 afectados | tests filtrados al fichero o módulo tocado | mientras se itera | implementer, integrator | < 30 s |
| L2 módulo | suite del crate o paquete tocado | una vez al cerrar la tarea | implementer, integrator | < 2 min |
| L3 completa | workspace + doctests | una vez por ola y antes del PR | sesión principal; el verifier lee su log | < 5 min |
| slow | e2e, UI, rendimiento (marcados `#[ignore]`, `@slow`…) | solo si el cambio toca esa zona, o antes del PR | verifier | sin límite |

Si L2 o L3 superan su objetivo, `project-profile` lo avisa y propone mover tests a `slow` o consolidar (pieza E).

### C. Que se cumpla: un hook que bloquea, no que avisa

Nuevo `hooks/test-gate.sh` (PreToolUse Bash), sustituye los avisos de tests de `bash-habits`:

1. **Repetición idéntica**: mismo comando de test, con el árbol de trabajo igual que la última vez (huella de `git status` + `git diff`, así cuenta también lo que cambie un script o el usuario) y con su log → bloquea: "lee `<log>` con grep o Read". Se permite un reintento con `CLAUDIO_FLAKY=1` y queda registrado.
2. **Suite completa (L3) desde un subagente** que no es el verifier → bloquea y propone el comando L1/L2 del `CLAUDE.md` del repo.
3. **Test sin log** (sin `tee` ni `>`) en subagentes → bloquea con el comando reescrito. En la sesión principal sigue siendo aviso.
4. **Quinto rojo seguido del mismo test** → bloquea y pide parar como `blocked` (ya es la regla de las 4 ejecuciones, ahora con mecanismo).

### D. Visión sin volumen

- **Mapa de tests por módulo** en Claudio Stats: número de tests, tiempo de L2 y crecimiento semanal (`cargo test -- --list`, `vitest list`, `pytest --collect-only`). El supervisor marca un módulo como `tests_sobre_presupuesto` si pasa de 300 tests, si L2 pasa de 2 min o si crece más de un 20% en una semana.
- **Mutation testing sobre el diff** como señal de calidad: el verifier lanza `cargo mutants --in-diff` (Stryker en JS/TS, mutmut en Python) solo sobre el código cambiado y con timeout. Informa de los mutantes que sobreviven. **No es un bloqueo**, es un hallazgo.
- **Trazabilidad**: la columna "Requirement" del plan ya existe. El verifier lista los requisitos del spec sin test y los tests que no cubren ningún requisito.
- La cobertura de líneas (`llvm-cov`, `c8`) es un informe opcional y nunca un objetivo: empuja a escribir más tests, no mejores.

### E. Poda y consolidación periódica

Nueva skill `/tests prune <módulo>`, que el supervisor propone cuando un módulo está sobre presupuesto:

1. Línea base: mutation score del módulo, número de tests y tiempo de L2.
2. Detecta redundancia: tests que no matan ningún mutante que otro no mate ya, y grupos que encajan en una tabla o una propiedad.
3. Consolida en una rama.
4. **Condición de aceptación:** el mutation score no baja, y el número de tests y el tiempo de L2 sí bajan.
5. `test-guard` permite quitar aserciones solo dentro de una poda activa con línea base registrada. Fuera de la poda sigue igual.

Piloto propuesto: `astra_sim/src/restore.rs` (75 tests), en un hilo aparte.

## Tareas (3.10.0)

| # | Tarea | Ficheros | Test |
|---|-------|----------|------|
| T1 | Principio y presupuesto en las reglas globales (≤ 8 líneas) | `global/CLAUDE.md` | eval: el texto nombra niveles, presupuesto y patrones |
| T2 | Plantilla de plan: columna de tests nuevos por tarea, presupuesto 3 y "stop and ask" si se supera; implementer e integrator la siguen; reviewer marca redundancia | `skills/sdlc/templates/plan.md`, `agents/implementer.md`, `agents/integrator.md`, `agents/reviewer.md` | eval de plantilla |
| T3 | `repo-setup` rellena L0–L3 y `slow` con tiempos medidos; plantilla de `CLAUDE.md` de repo con esa tabla | `skills/repo-setup/SKILL.md`, `templates/CLAUDE.md` | eval: un repo Rust y uno JS salen con los 4 niveles |
| T4 | `test-gate.sh` (reglas C1–C4) y retirar los avisos de tests de `bash-habits` | `hooks/test-gate.sh`, `hooks/bash-habits.sh`, `settings.template.json` | rerun idéntico bloqueado; rerun tras edit permitido; L3 desde implementer bloqueado y desde verifier permitido; `CLAUDIO_FLAKY=1` una vez |
| T5 | Stats: tests añadidos por sesión, bloqueos de `test-gate` y mapa por módulo; flag `tests_sobre_presupuesto` en el supervisor | `hooks/lib/session-stats.sh`, `agents/supervisor.md` | fila de stats con los campos nuevos |
| T6 | Verifier: mutation testing sobre el diff (si la herramienta está instalada; si no, lo sugiere) y requisitos sin test | `agents/verifier.md` | eval con un diff de ejemplo |
| T7 | Skill `/tests prune` y excepción acotada en `test-guard` | `skills/tests-prune/SKILL.md`, `hooks/test-guard.sh` | quitar aserción fuera de poda bloqueado; dentro, con línea base, permitido |
| T8 | VERSION 3.10.0, CHANGELOG, migración, suite de evals por lotes, commit en rama (sin push) | `VERSION`, `CHANGELOG.md`, `migrations/` | `review/final-evals.log` |

## Cómo sabremos que funciona (2 semanas después, con Claudio Stats)

| Métrica | Hoy | Objetivo |
|---------|-----|----------|
| Repeticiones sin editar | 62% | < 20% |
| Ejecuciones con suite completa | 52% | < 15% |
| % de tiempo activo en tests | 14% | < 8% |
| Tests nuevos por tarea (mediana) | sin medir | ≤ 3 |
| Mutation score de los módulos podados | línea base | igual o mayor |

## Decisiones abiertas

1. **Bloquear o avisar** en `test-gate`. Recomiendo bloquear: los avisos llevan semanas y las cifras no bajan (D4).
2. **Presupuesto de 3 tests nuevos por tarea**: ¿te encaja o prefieres otro número?
3. **Mutation testing** necesita instalar `cargo-mutants` (y Stryker/mutmut donde aplique). En Rust puede ser lento aunque sea solo sobre el diff; por eso va con timeout y no bloquea.

## Parar y preguntar si

- `test-gate` bloquea un flujo que consideras normal (por ejemplo, relanzar tras cambiar un fichero de datos que no es una edición de Claude).
- Un repo no tiene forma de filtrar tests por módulo y L1/L2 no se pueden definir.
