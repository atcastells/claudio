# T0: variables de SessionStart (2026-12-16, Claude Code 2.1.348)

Sesión real (`claude -p`) en un repo temporal. Un hook SessionStart del
proyecto escribe `export T0_PROBE='llega con espacio'` en `CLAUDE_ENV_FILE`.

```
main=[llega con espacio]
sub=[llega con espacio]
resumed=[llega con espacio]
```

Llega a la sesión principal, a un subagente y tras reanudar (el hook corre otra
vez con source=resume).

## T3 Code

La fila de estadísticas de una sesión solo recibe la versión de Claudio cuando
la escribe el hook `session-stats` (la carga masiva la deja vacía). Hay filas de
hoy con `entry` = `t3-code` y `claudio` = `3.12.0`, instalada hoy: T3 Code
ejecuta los hooks de `~/.claude`.
