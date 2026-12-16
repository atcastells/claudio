#!/bin/bash
# The installed scripts run on macOS: BSD sed, sort and awk. Flags GNU-only
# forms that pass on Linux and fail there (3.10.0: test-gate's "p; t; s..."
# printed "undefined label" 41 times in one ASTRA session).
#   usage: bsd-compat-test.sh <root>
set -uo pipefail
root="$1"
fails=0
fail() { echo "  FAIL $1"; fails=$((fails+1)); }
files=$(ls "$root"/hooks/*.sh "$root"/hooks/lib/*.sh "$root"/status-line.sh "$root"/install.sh "$root"/skills/*/*.sh 2>/dev/null)
[ -n "$files" ] || { echo "no scripts under $root"; exit 1; }
# 1. sed branch with an empty label inside one -e: "...p; t; s/..." or "; b;"
hits=$(grep -nE "sed[[:space:]].*;[[:space:]]*[tb][[:space:]]*(;|')" $files)
[ -z "$hits" ] || fail "sed branch with an empty label (BSD: undefined label): $hits"
# 2. sort -V does not exist in BSD sort
hits=$(grep -nE 'sort[^|;]*[[:space:]]-V' $files)
[ -z "$hits" ] || fail "sort -V: $hits"
# 3. suffix-less sed -i (BSD needs sed -i '')
hits=$(grep -nE "sed[[:space:]]+(-[A-Za-z]*[[:space:]]+)*-i[[:space:]]+[^'\"[:space:]-]|sed[[:space:]]+-i[[:space:]]+'s" $files)
[ -z "$hits" ] || fail "sed -i without a suffix: $hits"
# 4. On BSD sed itself (macOS), the forms the hooks use must parse
if ! sed --version >/dev/null 2>&1; then
  out=$(printf 'a | tee x.log\n' | sed -nE -e 's/.*tee[[:space:]]+([^[:space:]]+).*/\1/p' 2>&1)
  [ "$out" = x.log ] || fail "BSD sed: -nE -e capture gave '$out'"
fi
# 6. bash 3.2 (macOS /bin/bash) brace-expands a double-quoted "{\"a\":1,\"b\":2}"
#    inside "$(...)": the JSON splits at the comma (3.10.1: orchestrator-guard
#    read-limit red on macOS). Build such payloads with jq -nc.
ev=$(ls "$root"/evals/scripts/*.sh 2>/dev/null)
hits=$( [ -n "$ev" ] && grep -nE '\$\(.*"\{\\".*,.*\}"' $ev )
[ -z "$hits" ] || fail "double-quoted JSON with a comma inside \$(...) (bash 3.2 splits it): $hits"
# 5. awk -v with a multi-line value: BSD awk stops with "newline in string"
#    (3.10.1: test-map.sh passed its manifest list that way). Checked by
#    running test-map with the one-true-awk when it is installed (macOS awk is it).
bwk=$(command -v original-awk || true)
[ -z "$bwk" ] && awk --version 2>&1 | grep -q '^awk version' && bwk=$(command -v awk)
if [ -n "$bwk" ] && [ -f "$root/hooks/lib/test-map.sh" ]; then
  T=$(mktemp -d); mkdir -p "$T/bin" "$T/r/a" "$T/r/b"; ln -s "$bwk" "$T/bin/awk"
  printf '[package]\n' > "$T/r/a/Cargo.toml"; printf '[package]\n' > "$T/r/b/Cargo.toml"
  printf '#[test]\nfn t() {}\n' > "$T/r/a/l.rs"
  git -C "$T/r" init -q && git -C "$T/r" add .
  out=$(PATH="$T/bin:$PATH" bash "$root/hooks/lib/test-map.sh" "$T/r" 2>&1)
  printf '%s' "$out" | grep -q '^a	1	' || fail "test-map under BSD awk: $out"
  rm -rf "$T"
fi
[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
