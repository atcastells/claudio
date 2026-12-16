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
      sed) printf '%s' "$seg" | grep -qE -e '[[:space:]](-[a-zA-Z]*i|--in-place)' && return 1 ;;
      find|fd) case " $seg " in *" -exec"*|*" -delete"*|*" -ok"*|*" -x "*|*" --exec"*) return 1 ;; esac ;;
      git) case "$w2" in grep|log|show|diff|status|blame|ls-files|rev-parse|branch) ;; *) return 1 ;; esac ;;
      *) return 1 ;;
    esac
  done <<< "$(printf '%s' "$u" | awk '{ gsub(/&&|\|\||;|\||&/, "\n"); print }')"
  return 0
}

# cmd_segments <cmd>: one simple command per line, split on && || ; | & ( ) $( `
# and newlines outside quotes; comments dropped, continued lines joined
cmd_segments() {
  printf '%s' "$1" | tr '\n' '\001' | awk '{
    gsub(/\\\001/, " "); n=length($0); q=""; i=1
    while (i<=n) { c=substr($0,i,1); d=substr($0,i,2)
      if (q!="") { if (c=="\\" && q=="\"") { printf "%s", d; i+=2; continue }
        if (c==q) q=""; printf "%s", (c=="\001" ? " " : c); i++; continue }
      if (c=="\\") { printf "%s", d; i+=2; continue }
      if (c=="\047" || c=="\"") { q=c; printf "%s", c; i++; continue }
      if (c=="#" && (i==1 || substr($0,i-1,1) ~ /[ \t\001]/)) { while (i<=n && substr($0,i,1)!="\001") i++; continue }
      if (d=="&&" || d=="||" || d=="$(") { printf "\n"; i+=2; continue }
      # & in >&, <& and &> belongs to a redirection
      if (c==";" || (c=="|" && substr($0,i-1,1)!=">") || (c=="&" && d!="&>" && substr($0,i-1,1) !~ /[<>]/) || c=="(" || c==")" || c=="`" || c=="\001") { printf "\n"; i++; continue }
      printf "%s", c; i++ }
    print "" }'
}

# cmd_may_write <cmd> <file regex>: 0 when a simple command that names the file
# may write it. An allowlist: reads, file tests, gh, and git commands that leave
# the working tree alone pass; anything else that names the file may write it.
cmd_may_write() {
  local seg s part="\"[^\"]*\"|'[^']*'|[^[:space:]<>\"']"  # pieces of one word
  while IFS= read -r seg; do
    printf '%s' "$seg" | grep -qiE -e "$2" || continue
    s=$(printf '%s' "$seg" | sed -E -e 's/^[[:space:]]*((if|then|elif|else|while|until|do|!|\{)[[:space:]]+)*//')
    s=$(cmd_strip "$s")
    case "$(cmd_unquote "$s")" in
      *'>'*)
        printf '%s' "$s" | grep -qiE -e ">[>|&]?[[:space:]]*($part)*([\"'][^\"']*)?($2)" && return 0
        s=$(printf '%s' "$s" | sed -E -e "s/[0-9&]?>[>|&]?[[:space:]]*($part)+//g") ;;
    esac
    # reads that can also write
    printf '%s' "$s" | grep -qiE -e "^uniq[[:space:]].*[^[:space:]][[:space:]]+[^[:space:]]*($2)" -e "^find[[:space:]].*-f(print[0f]?|ls)[[:space:]]+[^[:space:]]*($2)" \
      -e "^(sort|git|tree)([[:space:]].*)?[[:space:]](-[a-z]*o|--output)[=[:space:]]*[\"']?[^[:space:]\"']*($2)" \
      -e "^sed[[:space:]].*w[[:space:]]+[^[:space:]]*($2)" && return 0
    printf '%s' "$s" | grep -qE -e '^git([[:space:]]+(-C|-c)[[:space:]]+[^[:space:]]+|[[:space:]]+--[a-z-]+(=[^[:space:]]+)?)*[[:space:]]+(add|commit|diff|log|show|status|blame|ls-files|check-ignore)([[:space:]]|$)' && continue
    printf '%s' "$s" | grep -qE -e '^(\[\[?|test|gh)[[:space:]]' && continue
    cmd_all_read "$s" && continue
    return 0
  done <<< "$(cmd_segments "$1")"
  return 1
}
