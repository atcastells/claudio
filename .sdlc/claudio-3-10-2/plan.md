# Plan: claudio-3-10-2 · LSP primero y la verificación de 3.10.1 en macOS

- **Derivado de**: uso de LSP en los transcripts del 2026-11-21 (8 llamadas LSP frente a 437 greps; symbol-grep bloqueó 2 de ~135) y los 5 fallos de la verificación de instalación de 3.10.1.
- **Status**: APPROVED (Aaron, 2026-11-21: "si" a preparar la 3.10.2, en el chat del proyecto).
- **Construido** en la rama `feat/3.10.2-lsp` de `~/claude-sdlc`, sobre `feat/3.10.1-fixes`. Push, PR y `./install.sh` quedan para el desarrollador.

## Evidencia y arreglo

| # | Visto | Arreglo | Eval |
|---|-------|---------|------|
| 1 | 32 greps con alternativas (`a\|b`, `(a\|b)`) pasaron | `alternatives()` reparte grupos y separa `\|`; basta una alternativa símbolo | 133a (roja en 3.10.1: 14 fallos) |
| 2 | 4 `static func X` pasaron | modificadores `static`, `async`, `unsafe`, `pub(crate)`... antes de la palabra clave; `fn x(` y `macro_rules!` | 133a |
| 3 | 12 nombres cortos (`label`, `cost`) pasaron | bloquea un nombre corto solo como palabra (`\b`, `-w`, `\.`, `::`) o si `tags` lo define; nunca palabra suelta | 133a |
| 4 | 1 llamada LSP en 38 sesiones de subagentes | párrafo "Symbols: LSP first" al principio de los 5 agentes con LSP; el integrador lo pone primero en cada prompt anidado; `## Symbols` primera sección del brief | 133b |
| 5a | verificación: test-map rojo en macOS | `-v` multilínea → `ENVIRON` (awk de BSD); un solo fichero de test → `grep -cH` | 131d, 132b (rojas antes) |
| 5b | verificación: presupuesto de tests en CLAUDE.md rojo | 131c leía `global/CLAUDE.md`, que no existe instalado: `file_repo` | 131c |
| 5c | verificación: CLAUDE.md compuesto de 120 líneas (máx. 116) | núcleo de 85 a 75 líneas sin quitar reglas (110 con el perfil de la organización); presupuesto del núcleo 80 | 65, 65b, p-e3-presupuesto |
| 5d | verificación: orchestrator-guard rojo (read-limit) | el hook estaba bien: bash 3.2 de macOS expande llaves en `"{\"a\":1,\"b\":2}"` dentro de `"$(…)"` y el payload salía vacío; payloads con `jq -nc` | 126a, 132b (roja antes) |

## Elegido sin preguntar

- Punto 3: con `tags` o forma de palabra, no por longitud ni lista de nombres, para no bloquear `rg cost` sobre texto.
- Las búsquedas sobre la salida de un comando (`cargo test | grep`) ya pasaban (solo se mira el primer comando); quedan con eval.
