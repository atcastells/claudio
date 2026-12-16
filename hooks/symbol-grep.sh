#!/bin/bash
# symbol-grep: a symbol lookup in Rust or GDScript goes to LSP or the tags
# index first, not to grep. Measured in ASTRA (2026-11-20): 0 LSP calls against
# 707 greps, with the bash-habits reminder after each one. 3.10.1 blocked 2 of
# ~135 symbol greps (2026-11-21): alternations, "static func" and short names
# went through; 3.10.2 reads each alternative.
# PreToolUse(Grep|Bash). Exit 2 = block, once: the same search by the same
# agent passes the second time (LSP and tags did not have it, or the repo has
# neither). CLAUDIO_SYMBOL_GREP=allow turns it off.
# 3.10.3 (ASTRA, 2026-11-20..23: 101 blocks, ~21 false positives): a plain
# word is never a symbol on its own, with \b, -w or in tags ('step', 'anchor',
# 'mena|ore'); a keyword alone ('^fn \|^struct ') is not either.
# PreToolUse(Grep|Bash). Exit 2 = block. The identical search (same command, or
# same Grep input) by the same agent is blocked again; a different one is
# judged on its own. `CLAUDIO_GREP_OK=1 <search>` (or that variable in the
# hook's environment) always passes: a repo with neither LSP nor tags.
# CLAUDIO_SYMBOL_GREP=allow turns the hook off.
# A symbol lookup: one alternative of the pattern (a|b, a\|b, x(a|b)y) is one
# identifier with an identifier shape (CamelCase, snake_case, CONST_CASE), a
# definition ("fn name", "pub(crate) async fn name", "static func name",
# "class_name Name"...), or a field or path access (\.label, ::label); and the
# search is scoped to .rs or .gd (Grep glob/type/path; rg -t/-g, grep
# --include, or a path ending in .rs/.gd). Free text, plain words, config,
# docs, test-name prefixes (fn test_) and searches over a command's output
# (cargo test | grep) pass.

# 3.11.0: searches under .sdlc/ pass; code copies there are in neither LSP nor tags.
payload=$(cat)
[ "${CLAUDIO_SYMBOL_GREP:-}" = allow ] && exit 0
[ "${CLAUDIO_GREP_OK:-}" = 1 ] && exit 0
tool=$(printf '%s' "$payload" | jq -r '.tool_name // ""' 2>/dev/null)
sid=$(printf '%s' "$payload" | jq -r '(.agent_id // .session_id // "") | tostring' 2>/dev/null)
printf '%s' "$sid" | grep -qE '^[A-Za-z0-9_-]+$' || exit 0
cwd=$(printf '%s' "$payload" | jq -r '.cwd // ""' 2>/dev/null)

ident='[A-Za-z_][A-Za-z0-9_]*'
mods='((pub([[(][a-z: ]+[])])?|async|unsafe|extern|static|const|@[a-z_]+) )*'
defkw='(fn|struct|enum|trait|impl|type|mod|const|static|func|class|class_name|signal|var|extends|macro_rules!)'
# language keywords and test words: never a symbol on their own
stop=' self Self mut let use pub fn impl match return true false None Some Ok Err test tests todo unwrap expect clone func var const signal extends class_name await async where loop break continue else elif for while struct enum trait type mod static class extern unsafe dyn ref crate super '

# alternatives <pattern>: one line per alternative, groups distributed
# ("fn (a|b)_x" -> "fn a_x", "fn b_x"); at most 32
alternatives() {
  printf '%s\n' "$1" | awk '
    function strip(s) {
      gsub(/\\\|/, "|", s); gsub(/\\\(/, "(", s); gsub(/\\\)/, ")", s)
      gsub(/\(\?:/, "(", s)
      # pub(crate) is a visibility, not a group
      while (match(s, /pub\([a-z: ]+\)/)) s = substr(s, 1, RSTART + 2) "[" substr(s, RSTART + 4, RLENGTH - 5) "]" substr(s, RSTART + RLENGTH)
      return s
    }
    {
      q[1] = strip($0); n = 1; out = 0
      while (n > 0 && out < 32) {
        s = q[n]; n--
        # innermost group: a "(" followed by no other paren up to its ")"
        if (match(s, /\([^()]*\)/)) {
          pre = substr(s, 1, RSTART - 1); body = substr(s, RSTART + 1, RLENGTH - 2); post = substr(s, RSTART + RLENGTH)
          k = split(body, alt, "|")
          for (i = k; i >= 1 && n < 64; i--) { n++; q[n] = pre alt[i] post }
          continue
        }
        gsub(/[()]/, "", s)        # an unbalanced paren: "fn spawn(" -> "fn spawn"
        k = split(s, top, "|")
        for (i = 1; i <= k && out < 32; i++) { print top[i]; out++ }
      }
    }'
}

# is_symbol <alternative>
is_symbol() {
  local raw="$1" p acc=0
  # a field or path access: \.label, .label, ::label
  printf '%s' "$raw" | grep -qE '^(\^)?(\\\.|::|\.)[A-Za-z_]' && acc=1
  p=$(printf '%s' "$raw" | sed -E -e 's/^\^//' -e 's/\$$//' -e 's/\\[b<>]//g' -e 's/^(\\\.|::|\.)//' \
      -e 's/\\s[+*]?/ /g' -e 's/\[\[:space:\]\][+*]?/ /g' -e 's/ [+*]/ /g' -e 's/[[:space:]]+/ /g' -e 's/^ //' -e 's/ $//')
  local name=""
  if printf '%s' "$p" | grep -qE "^$mods$defkw $ident\$"; then
    name="${p##* }"
  elif printf '%s' "$p" | grep -qE "^$ident\$"; then
    name="$p"
  elif printf '%s' "$p" | grep -qE "^$ident(::$ident)+\$"; then
    name="${p##*::}"; acc=1                           # a path: Kind::Ore
  else
    return 1
  fi
  [ -n "$name" ] || return 1
  # test-name prefixes and keywords pass: listing tests is not a symbol lookup
  case "$name" in test|test_*|*_) return 1 ;; esac
  case "$stop" in *" $name "*) return 1 ;; esac
  [ "$name" != "$p" ] && return 0                     # a definition
  [ "$acc" = 1 ] && [ ${#name} -ge 3 ] && return 0    # a field or path access
  # an identifier shape; a plain word ('step', 'Anchor', 'mena') is text
  printf '%s' "$name" | grep -qE '^[A-Z][a-z0-9]+[A-Z]|^[a-z][a-z0-9]*_[a-z0-9_]+$|^_?[a-z][a-z0-9]*[A-Z]|^[A-Z][A-Za-z0-9]*_'
}

case "$tool" in
  Grep)
    pat=$(printf '%s' "$payload" | jq -r '.tool_input.pattern // ""' 2>/dev/null)
    scope=$(printf '%s' "$payload" | jq -r '[.tool_input.glob, .tool_input.type, .tool_input.path] | map(select(. != null) | tostring) | join(" ")' 2>/dev/null)
    ;;
  Bash)
    cmd=$(printf '%s' "$payload" | jq -r '.tool_input.command // ""' 2>/dev/null)
    . "$(dirname "$0")/lib/cmd.sh"
    printf '%s' "$cmd" | grep -qE '(^|[;&|[:space:]])(export[[:space:]]+)?CLAUDIO_GREP_OK=1([[:space:]]|;|$)' && exit 0
    cmd_is_search "$cmd" || exit 0
    first=$(cmd_strip "$cmd")
    # the first command only: cut at the first | ; & outside quotes
    first=$(printf '%s' "$first" | awk '{
      q = ""; o = ""
      for (i = 1; i <= length($0); i++) {
        c = substr($0, i, 1)
        if (q == "") { if (c == "\x27" || c == "\"") q = c; else if (c ~ /[|;&]/) break }
        else if (c == q) q = ""
        o = o c
      }
      print o; exit }')
    # -e PATTERN, then the first quoted argument, else the first bare word after the options
    pat=$(printf '%s' "$first" | sed -nE -e "s/.*[[:space:]](-e|--regexp)[[:space:]=]+'([^']*)'.*/\\2/p" | head -n 1)
    [ -n "$pat" ] || pat=$(printf '%s' "$first" | sed -nE -e "s/^[^'\"]*'([^']*)'.*/\\1/p" | head -n 1)
    [ -n "$pat" ] || pat=$(printf '%s' "$first" | sed -nE -e 's/^[^"]*"([^"]*)".*/\1/p' | head -n 1)
    if [ -z "$pat" ]; then
      skip=0
      for w in $first; do
        [ $skip = 1 ] && { skip=0; continue; }
        case "$w" in grep|egrep|fgrep|rg|ag|ack|git) continue ;; -C|-A|-B|-m|-t|-g|--type|--glob|--include|--exclude|-T) skip=1; continue ;; -*) continue ;; esac
        pat="$w"; break
      done
    fi
    scope="$first"
    ;;
  *) exit 0 ;;
esac
[ -n "$pat" ] || exit 0
# 3.11.0: a search under .sdlc/ passes (a segment of the Grep path, a leading
# cd, a word of the command, or the cwd)
sdlc='(^|[/[:space:]='"'"'"])\.sdlc/'
lcd=$(printf '%s' "${cmd:-}" | sed -nE -e "s/^[[:space:]]*cd[[:space:]]+(['\"]?)([^'\"&;|]*)\1.*/\\2/p" | head -n 1)
printf '%s\n%s\n%s' "$cwd" "$lcd" "${first:-}" | sed -e 's#^~#/home#' | grep -qE "$sdlc|^[^[:space:]]*/\.sdlc\$" && exit 0
[ "$tool" = Grep ] && printf '%s' "$payload" | jq -r '.tool_input.path // ""' | grep -qE "$sdlc" && exit 0
printf '%s' "$scope" | grep -qiE '\.(rs|gd)([^A-Za-z]|$)|(^|[[:space:]])(rust|gdscript|rs|gd)([[:space:]]|$)|(-t|--type)[[:space:]=]*(rust|rs|gd|gdscript)' || exit 0
hit=""
while IFS= read -r a; do
  [ -n "$a" ] || continue
  if is_symbol "$a"; then hit="$a"; break; fi
done <<< "$(alternatives "$pat")"
[ -n "$hit" ] || exit 0

mark="${TMPDIR:-/tmp}"; mark="${mark%/}/claudio-symgrep-$sid"
# the whole search: the Bash command, or the Grep tool input
if [ "$tool" = Bash ]; then key=$(printf '%s' "$cmd" | cksum | tr -d ' \t')
else key=$(printf '%s' "$payload" | jq -cS '.tool_input' 2>/dev/null | cksum | tr -d ' \t'); fi
again=""
if [ -f "$mark" ] && [ ! -L "$mark" ] && grep -qx "$key" "$mark"; then
  again=" This exact search was already blocked: running it again changes nothing."
else
  [ -L "$mark" ] || printf '%s\n' "$key" >> "$mark"
fi
name=$(printf '%s' "$hit" | sed -E -e 's/\\[b<>]//g' -e 's/^[\\.:]+//' -e 's/[[:space:]]+$//' -e 's/.*[[:space:]]//')
printf '%s\n' "BLOCKED by symbol-grep: '$name' (in '$pat') is a symbol in Rust/GDScript code.$again Look it up with the LSP tool first (goToDefinition, findReferences, workspaceSymbol), or in the repo's tags index (\`rg '^$name\t' tags\`). Several names: one LSP call each. Free text or a plain word: a search without the symbol passes. If neither LSP nor tags has it, prefix the search with CLAUDIO_GREP_OK=1." >&2
exit 2
