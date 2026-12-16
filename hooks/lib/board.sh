#!/bin/bash
# board.sh: shared lookup of the Kanvas board of a project. Source it; no side
# effects. Plain bash + git, BSD and GNU.

# board_main <cwd>: the kanvas.json at the top of the MAIN checkout of cwd's
# repo, also from a worktree; returns 1 when there is none.
board_main() {
  local common
  common=$(git -C "${1:-.}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
  case "$common" in */.git) ;; *) return 1 ;; esac
  [ -f "${common%/.git}/kanvas.json" ] && printf '%s\n' "${common%/.git}/kanvas.json"
}

# board_path <cwd>: board_main, or else the nearest kanvas.json going up from cwd.
board_path() {
  local d
  board_main "${1:-.}" && return 0
  d=$(cd "${1:-.}" 2>/dev/null && pwd -P) || return 1
  while :; do
    if [ -f "$d/kanvas.json" ]; then printf '%s\n' "$d/kanvas.json"; return 0; fi
    [ "$d" = / ] && return 1
    d=$(dirname "$d")
  done
}
