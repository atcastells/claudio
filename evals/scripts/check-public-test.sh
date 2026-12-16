#!/bin/bash
# Scenarios for scripts/check-public.sh on throwaway git repos and a throwaway
# HOME (so the profile installed on this machine plays no part).
# Exit 0 = every scenario behaved as expected.
#   usage: check-public-test.sh <path-to-check-public.sh>
set -uo pipefail
cp_sh="$1"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0
export HOME="$tmp/home"; mkdir -p "$HOME/.claude/workflow"
expect() { # name want_exit dir
  bash "$cp_sh" "$3" >"$tmp/out" 2>&1; local got=$?
  if [ "$got" != "$2" ]; then echo "  FAIL $1: exit $got, expected $2"; sed 's/^/    /' "$tmp/out"; fails=$((fails+1)); fi
}
mkrepo() { # dir -> minimal repo with .gitignore and a private profile carrying a denylist
  mkdir -p "$1/profiles/acme" "$1/profiles/example"
  git -C "$1" init -q
  printf 'profiles/*\n!profiles/example/\n' > "$1/.gitignore"
  printf '# private terms\nacmecorp\njane roe\n' > "$1/profiles/acme/denylist.txt"
  printf 'rules for acmecorp\n' > "$1/profiles/acme/CLAUDE.md"
  printf 'generic example profile\n' > "$1/profiles/example/CLAUDE.md"
  printf 'core rules\n' > "$1/README.md"
}

mkrepo "$tmp/clean";   expect "clean tree passes" 0 "$tmp/clean"

mkrepo "$tmp/term";    printf 'Ask Jane Roe first\n' > "$tmp/term/README.md"
expect "denylisted term in a publishable file fails (case-insensitive)" 1 "$tmp/term"

mkrepo "$tmp/noign";   printf '' > "$tmp/noign/.gitignore"
expect "private profile not ignored fails" 1 "$tmp/noign"

mkrepo "$tmp/example"; printf 'acmecorp\n' > "$tmp/example/profiles/example/CLAUDE.md"
expect "denylisted term inside the public example profile fails" 1 "$tmp/example"

mkrepo "$tmp/nodeny";  mv "$tmp/nodeny/profiles/acme/denylist.txt" "$tmp/nodeny/profiles/acme/terms.bak"
expect "no denylist at all fails (nothing was checked)" 1 "$tmp/nodeny"

# A profile installed from another folder, and what a push would publish
says() { grep -q "$2" "$tmp/out" || { echo "  FAIL $1: output lacks '$2'"; sed 's/^/    /' "$tmp/out"; fails=$((fails+1)); }; }
g() { git -C "$tmp/push" -c user.name=t -c user.email=t@example.com "$@" >/dev/null 2>&1; }
mkrepo "$tmp/push"; rm -rf "$tmp/push/profiles/acme"; printf 'exampleterm\n' > "$tmp/push/profiles/example/denylist.txt"
expect "only example terms still passes" 0 "$tmp/push"; says "only example terms warns" '^WARN.*example'

mkdir -p "$tmp/elsewhere"; printf 'acmecorp\n' > "$tmp/elsewhere/denylist.txt"
printf '%s\n' "$tmp/elsewhere" > "$HOME/.claude/workflow/profile"
g add -A; g commit -m base; g update-ref refs/remotes/origin/main HEAD
printf 'made for AcmeCorp\n' > "$tmp/push/notes.md"
expect "term of the installed profile fails" 1 "$tmp/push"

push() { # name want_exit: what git feeds a pre-push hook for the current HEAD
  local z=0000000000000000000000000000000000000000
  printf 'refs/heads/x %s refs/heads/x %s\n' "$(git -C "$tmp/push" rev-parse HEAD)" "$z" \
    | bash "$cp_sh" --push "${REMOTE:-origin}" "$tmp/push" >"$tmp/out" 2>&1; local got=$?
  if [ "$got" != "$2" ]; then echo "  FAIL $1: exit $got, expected $2"; sed 's/^/    /' "$tmp/out"; fails=$((fails+1)); fi
}
g add -A; g commit -m leak; leak=$(git -C "$tmp/push" rev-parse --short HEAD)
g rm -q notes.md; g commit -m clean
expect "the tree alone is clean again" 0 "$tmp/push"
push "term removed later but still in an unpushed commit fails" 1; says "names the commit" "$leak"
g update-ref refs/remotes/origin/main HEAD; g commit --allow-empty -m next
push "commits already on the remote are not scanned again" 0

g mv README.md acmecorp-notes.md
expect "term in a file name fails" 1 "$tmp/push"
g commit -m rename; g mv acmecorp-notes.md README.md; g commit -m back
push "renamed and renamed back still fails" 1

# Found in review: what the push check left out
g update-ref refs/remotes/origin/main HEAD
g checkout -b side HEAD; printf 'acmecorp\n' > "$tmp/push/old.md"; g add -A; g commit -m old
g update-ref refs/remotes/private/main HEAD; g rm -q old.md; g commit -m gone
REMOTE=new push "a remote with nothing yet: what other remotes have still counts" 1
g update-ref refs/remotes/origin/main HEAD
mkdir -p "$tmp/push/profiles/beta"; echo rules > "$tmp/push/profiles/beta/CLAUDE.md"
g add -f profiles/beta; g commit -m profile; g rm -rq profiles/beta; g commit -m unprofile
push "a private profile removed later still fails" 1
g update-ref refs/remotes/origin/main HEAD
printf 'a\0acmecorp\0b' > "$tmp/push/blob.bin"; g add -A
expect "term inside a binary file fails" 1 "$tmp/push"
g commit -m bin; g rm -q blob.bin; g commit -m nobin
push "binary removed later still fails" 1
g update-ref refs/remotes/origin/main HEAD
mkdir -p "$tmp/push/profiles/compañía"; echo rules > "$tmp/push/profiles/compañía/CLAUDE.md"
g add -f profiles; g commit -m accent; g rm -rq profiles/compañía; g commit -m unaccent
push "a private profile with an accent in its name fails" 1
g update-ref refs/remotes/origin/main HEAD
g tag -a v1 -m 'for acmecorp' || { echo "  FAIL setup: no tag"; fails=$((fails+1)); }
printf 'refs/tags/v1 %s refs/tags/v1 0\n' "$(git -C "$tmp/push" rev-parse v1)" | bash "$cp_sh" --push origin "$tmp/push" >"$tmp/out" 2>&1 \
  && { echo "  FAIL term in a tag message: exit 0"; fails=$((fails+1)); }
printf 'acmecorp\n' > "$tmp/push/staged.md"; g add -A; printf 'clean\n' > "$tmp/push/staged.md"
expect "term staged but no longer in the file fails" 1 "$tmp/push"
g rm -qf staged.md
printf 'exampleterm\nacmecorp\n' > "$tmp/push/profiles/example/denylist.txt"
expect "private term in the public example denylist fails" 1 "$tmp/push"
printf 'exampleterm\n' > "$tmp/push/profiles/example/denylist.txt"
mv "$tmp/elsewhere/denylist.txt" "$tmp/elsewhere/gone"
expect "installed profile without its denylist fails" 1 "$tmp/push"
mv "$tmp/elsewhere/gone" "$tmp/elsewhere/denylist.txt"
expect "clean again" 0 "$tmp/push"; push "nothing left to find" 0

[ "$fails" -eq 0 ] && echo "check-public scenarios: all passed" || echo "check-public scenarios: $fails failed"
[ "$fails" -eq 0 ]
