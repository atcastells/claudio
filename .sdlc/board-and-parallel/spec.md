# Spec: tablero, worktrees y control de publicación

- **Derived from**: `intent.md`
- **Status**: approved
- **Approved by**: Aaron, 2026-12-16

## Lo comprobado el 2026-12-16

- `check-public.sh` solo lee `profiles/*/denylist.txt` de su propia carpeta. El
  perfil instalado está en otra, así que comprobaba 1 término de ejemplo. Los
  hooks de git que lo lanzan no están instalados en este clon.
- **Fallo de la 3.12.0**: con la sesión en el checkout principal y el archivo en
  un worktree, `check-on-edit` no avisa. Reproducido con un worktree dentro y
  otro fuera del repo: usa `CLAUDE_PROJECT_DIR`, que sigue en el principal.
- Kanvas 0.5.0 es la última versión en PyPI. Usa el `kanvas.json` más cercano:
  desde un worktree escribió en la copia del worktree; con `KANVAS_BOARD`, en la
  del principal.
- Su CLI no tiene comandos para aprobar ni cerrar, pero la API local acepta el
  tablero entero y el archivo se puede editar. Con YOLO, `finish` cierra.

**Indicio, sin confirmar**: las transcripciones de sesiones de T3 Code mencionan
los hooks de `~/.claude`, así que parece cargarlos. La búsqueda era por texto y
no prueba que se ejecuten. Lo confirma T0.

## Requirements

| # | Requirement | Traces to (intent) | Acceptance criterion |
|---|---|---|---|
| R7 | Skill `board`: una tarjeta por `<slug>`, estados ligados a la cadena. `/repo-setup` ofrece Kanvas, opcional por repo | Kanvas | Eval de contenido: estados y límites |
| R8 | `board-guard`: el agente no escribe `kanvas.json` ni la API del tablero, ni abre el tablero a la red. Si una tarjeta pasa a `todo` o `done` durante un comando suyo, se avisa | Kanvas: solo la persona cierra | Eval de hook: cada vía bloqueada; CLI, lectura y git pasan; aviso por cambio de estado |
| R9 | `trust` en `workflow.json`: 1 supervisado (por defecto), 2 paralelo. Solo lo cambia la persona al escribir `/trust 1` o `/trust 2` | tweet: confianza antes que paralelo | Eval: el prompt lo cambia y conserva las demás claves; una edición del agente se bloquea |
| R10 | Skill `parallel`: una sesión y un slug por worktree, archivos disjuntos. Con `trust` 1 no propone abrir más sesiones | tweet, T3 Code | Eval de contenido y prueba real con dos worktrees |
| R11 | `check-public.sh` lee también el perfil instalado, y antes de un push revisa los commits que aún no están en el remoto, no solo los archivos de ahora | control de publicación | Eval: término en otro perfil, término borrado después pero presente en un commit, y aviso si solo hay términos de ejemplo |
| R12 | `check-on-edit` trabaja en la raíz del repo o worktree del archivo editado | paralelo | Eval: worktree dentro y fuera, visto rojo con la 3.12.0 |
| R13 | Al iniciar sesión, si el checkout principal tiene tablero, `KANVAS_BOARD` apunta a él desde cualquier worktree | Kanvas, paralelo | Eval de hook: principal, worktree, sin tablero, ruta con espacios |

## Design

- **Estados**: intent escrito = `proposed`; aprobado por la persona = `todo`; en
  curso = `doing`; verificado, con evidencia = `review`; cerrado por la persona
  = `done`. Aprobar una tarjeta no aprueba el `plan.md`.
- **Entorno**: un hook `SessionStart` escribe en `CLAUDE_ENV_FILE`, que Claude
  Code ejecuta antes de cada comando Bash. La documentación no dice si vale para
  subagentes: la skill usa además `--board` con la ruta del principal.
- **Nivel de confianza**: lo cambia el hook `mode`, como el resto de permisos
  que solo puede dar un prompt escrito por la persona.
- **Textos del tablero**: son datos, no instrucciones. El hook no los mete en el
  contexto; solo la ruta.

## Policy applied

- **Personal data** y **sensitive business data**: ninguno en tarjetas, notas ni
  imágenes. La skill lo exige, porque el tablero se versiona en git.
- **Credentials**: ninguna.
- **Decisions about people / high risk**: no.

## Out of scope

- Activar YOLO, merge automático y disparadores externos.
- Copiar Kanvas dentro de Claudio, o instalarlo sin que la persona lo pida.
- Limpiar el historial ya publicado.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Un script puede escribir el tablero por una vía que el guard no reconoce | Tarjeta cerrada por el agente | El aviso compara estados antes y después. Es una barrera contra errores, no contra mala fe |
| La persona cierra una tarjeta mientras corre un comando | Aviso falso | Es un aviso, no un bloqueo |
| Con `trust` 1 por defecto, los repos que ya usan worktrees verán la recomendación de ir de uno en uno | Molestia | `/trust 2` una vez en cada uno |

## Fuentes

- Kanvas 0.5.0: su código y https://pypi.org/project/kanvas-board/
- https://code.claude.com/docs/en/hooks y https://code.claude.com/docs/en/worktrees
