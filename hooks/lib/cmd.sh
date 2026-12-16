#!/bin/bash
# cmd.sh: shared classification of a Bash command line, for hooks that must not
# mistake a search or a read for an action (a grep for "pytest" is not a test
# run; an rg for "publish" is not a release). Plain bash + sed, BSD and GNU.

# cmd_strip <cmd>: the command without leading cd/export/source/set steps and
# VAR=value assignments
cmd_strip() {
  printf '%s' "$1" | sed -E \
    -e 's/^[[:space:]]*((cd|export|source|set)[[:space:]]+[^;&|]*(&&|;)[[:space:]]*)+//' \
    -e 's/^([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)+//'
}

# cmd_unquote <cmd>: quoted strings emptied ('a|b' -> ''), so separators and
# words inside a pattern are not read as commands
cmd_unquote() {
  printf '%s' "$1" | sed -E -e "s/'[^']*'/''/g" -e 's/"([^"\\]|\\.)*"/""/g'
}

# cmd_is_search <cmd>: 0 when the first command is grep/rg/ag/ack or git grep
cmd_is_search() {
  cmd_strip "$1" | grep -qE '^[[:space:]]*(grep|egrep|fgrep|rg|ag|ack|git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+grep)([[:space:]]|$)'
}

# cmd_all_read <cmd>: 0 when every command joined by ; && || | only reads or
# searches (grep, rg, cat, head, ls, find without -exec/-delete, jq, read-only
# git...). Quoted text is ignored; a redirection to a file is not a read.
cmd_all_read() {
  local u seg w1 w2
  u=$(cmd_unquote "$(cmd_strip "$1")")
  u=$(printf '%s' "$u" | sed -E -e 's#[0-9&]?>>?[[:space:]]*/dev/null##g' -e 's/[0-9]>&[0-9]//g')
  case "$u" in *'>'*|*'<('*|*'$('*|*'`'*) return 1 ;; esac
  while IFS= read -r seg; do
    seg="${seg#"${seg%%[![:space:]]*}"}"
    [ -n "$seg" ] || continue
    read -r w1 w2 _ <<< "$seg"
    case "$w1" in
      grep|egrep|fgrep|rg|ag|ack|cat|head|tail|less|wc|ls|tree|jq|sort|uniq|cut|tr|stat|file|diff|echo|printf|true|cd) ;;
      sed) case " $seg " in *" -i"*) return 1 ;; esac ;;
      find|fd) case " $seg " in *" -exec"*|*" -delete"*|*" -ok"*|*" -x "*|*" --exec"*) return 1 ;; esac ;;
      git) case "$w2" in grep|log|show|diff|status|blame|ls-files|rev-parse|branch) ;; *) return 1 ;; esac ;;
      *) return 1 ;;
    esac
  done <<< "$(printf '%s' "$u" | awk '{ gsub(/&&|\|\||;|\|/, "\n"); print }')"
  return 0
}
