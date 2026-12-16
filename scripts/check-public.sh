#!/bin/bash
# check-public: fails if publishing this repo would leak a private profile.
#   usage: scripts/check-public.sh [--push <remote>] [repo-root]
# Checks, deterministically:
#   1. nothing under profiles/ except profiles/example/ is tracked, staged, or
#      addable (i.e. private profiles are really ignored);
#   2. no publishable file, as it is now or as staged, has in its content or
#      name a term from any profiles/*/denylist.txt or from the denylist.txt of
#      the installed profile, which may live in another folder
#      (case-insensitive substring, fixed strings; # starts a comment);
#   3. with --push, no commit, tag or ref about to be pushed has such a term or
#      a private profile file. What was removed later is still published by the
#      older commit. Reads what git gives a pre-push hook on stdin.
# Publishable = tracked + untracked-not-ignored. Exit 1 on any finding.
# Not checked: the author's name and email, and text inside compressed or
# UTF-16 files.
set -uo pipefail
remote=""
if [ "${1:-}" = --push ]; then remote="${2:-origin}"; shift; [ $# -gt 0 ] && shift; fi
root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$root" 2>/dev/null || { echo "FAIL  no such directory: $root"; exit 1; }
git rev-parse --git-dir >/dev/null 2>&1 || { echo "FAIL  not a git repository: $root"; exit 1; }

# Names with accents as they are, not as "\303\261"
git() { command git -c core.quotePath=false "$@"; }

fail=0
terms=$(mktemp); private=$(mktemp)
trap 'rm -f "$terms" "$private"' EXIT
example=profiles/example/denylist.txt

# 1. Private profiles stay out of git
leak=$( { git ls-files --cached -- profiles; git ls-files --others --exclude-standard -- profiles; } \
        | grep -v '^profiles/example/' | sort -u)
if [ -n "$leak" ]; then
  echo "FAIL  private profile files would be published (check .gitignore, never 'git add -f'):"
  printf '%s\n' "$leak" | sed 's/^/        /'
  fail=1
else
  echo "PASS  private profiles are ignored"
fi

# 2. Denylisted terms in publishable files
read_terms() { sed -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$@" 2>/dev/null | grep -v '^$' | sort -u; }
installed=$(head -n 1 "$HOME/.claude/workflow/profile" 2>/dev/null)
lists=()
for f in profiles/*/denylist.txt ${installed:+"$installed/denylist.txt"}; do
  [ -f "$f" ] || continue
  lists+=("$f")
  case "$f" in "$example"|*/"$example") ;; *) read_terms "$f" >> "$private" ;; esac
done
[ "${#lists[@]}" -gt 0 ] && read_terms "${lists[@]}" > "$terms"
if [ -n "$installed" ] && [ ! -f "$installed/denylist.txt" ]; then
  echo "FAIL  the installed profile has no readable denylist.txt: $installed"
  fail=1
fi
if [ ! -s "$terms" ]; then
  echo "FAIL  no denylist terms found in profiles/*/denylist.txt or the installed profile: nothing was checked"
  exit 1
fi
[ -s "$private" ] || echo "WARN  only example terms were checked: no private denylist was found"

# Print file:line:term only, never the whole line
hits=$( {
  git ls-files -co --exclude-standard -z | grep -zvxF "$example" | xargs -0 grep -ainoHF -f "$terms" -- 2>/dev/null
  git grep --cached -ainoF -f "$terms" -- . ":(exclude)$example" 2>/dev/null
  git ls-files -co --exclude-standard | grep -iF -f "$terms" | sed 's/$/ (file name)/'
  # The example list is public: it may hold its own terms, not the private ones
  [ -s "$private" ] && grep -ainoHF -f "$private" -- "$example" 2>/dev/null
} | sort -u)
if [ -n "$hits" ]; then
  echo "FAIL  denylisted terms in publishable files ($(printf '%s\n' "$hits" | wc -l | tr -d ' ')):"
  printf '%s\n' "$hits" | sed 's/^/        /'
  fail=1
else
  echo "PASS  no denylisted terms ($(wc -l < "$terms" | tr -d ' ') terms checked)"
fi

# 3. Commits, tags and refs about to be pushed
found() {
  [ "$bad" = 0 ] && echo "FAIL  not to be published on $remote (removing it later does not unpublish it):"
  echo "        $1"; bad=1; fail=1
}
# added <commit> <pathspec...>: the lines it adds, binary files included
added() { local c="$1"; shift; git show -m --format= --text --no-color --no-textconv --no-ext-diff "$c" -- "$@" 2>/dev/null | grep -a '^+'; }
match() { grep -aioF -f "$1" | sort -fu | tr '\n' ' '; }

if [ -n "$remote" ]; then
  bad=0; n=0
  # Only what this remote already has is left out: another one may be private
  while read -r lref sha rref rsha; do
    printf '%s' "$sha" | grep -q '[^0]' || continue   # all zeros: a deleted ref
    t=$(printf '%s\n%s\n' "$lref" "$rref" | match "$terms"); [ -z "$t" ] || found "ref name: $t"
    if [ "$(git cat-file -t "$sha" 2>/dev/null)" = tag ]; then
      t=$(git cat-file -p "$sha" | sed '1,/^$/d' | match "$terms"); [ -z "$t" ] || found "tag $(git rev-parse --short "$sha"): $t"
    fi
    has=("--remotes=$remote")
    git cat-file -e "$rsha^{commit}" 2>/dev/null && has+=("$rsha")
    commits=$(git rev-list "$sha" --not "${has[@]}" 2>/dev/null) || { found "cannot read what is pushed: $sha"; continue; }
    for c in $commits; do
      n=$((n+1)); s=$(git rev-parse --short "$c")
      names=$(git show -m --format= --name-only "$c") || { found "cannot read commit $s"; continue; }
      t=$( { git log -1 --format=%B "$c"; printf '%s\n' "$names"; added "$c" . ":(exclude)$example"; } | match "$terms")
      [ -s "$private" ] && t="$t$(added "$c" "$example" | match "$private")"
      [ -z "$t" ] || found "$s: $t"
      p=$(printf '%s\n' "$names" | grep '^profiles/' | grep -v '^profiles/example/' | head -n 1)
      [ -z "$p" ] || found "$s: private profile file $p"
    done
  done
  [ "$bad" = 0 ] && echo "PASS  $n commits to push checked"
fi

# Advisory only
if [ -f LICENSE ] && grep -q '<copyright holder>' LICENSE; then
  echo "WARN  LICENSE still has the <copyright holder> placeholder"
fi
if [ -f README.md ] && grep -q 'github.com/OWNER/' README.md; then
  echo "WARN  README install line still points to github.com/OWNER/: set the real owner"
fi

[ "$fail" -eq 0 ]
