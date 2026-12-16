#!/bin/bash
# Scenarios for hooks/lib/test-map.sh. Exit 0 = every scenario behaved.
#   usage: test-map-test.sh <path-to-test-map.sh>
set -uo pipefail
tm="$1"
fails=0
fail() { echo "  FAIL $1: $2"; fails=$((fails+1)); }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
r="$T/r"; mkdir -p "$r/crates/a/src" "$r/crates/b/tests" "$r/web/src" "$r/scripts"
printf '[package]\n' > "$r/crates/a/Cargo.toml"; printf '[package]\n' > "$r/crates/b/Cargo.toml"
printf '{}\n' > "$r/web/package.json"
printf '#[test]\nfn a() {}\n#[test]\nfn b() {}\n#[tokio::test]\nasync fn c() {}\n' > "$r/crates/a/src/lib.rs"
printf '#[test]\nfn d() {}\n' > "$r/crates/b/tests/it.rs"
printf "it('x', () => {})\ntest('y', () => {})\n  it('z', () => {})\n" > "$r/web/src/a.test.ts"
printf 'def test_x():\n    pass\n' > "$r/scripts/test_tool.py"
printf 'fn main() {}\n' > "$r/crates/a/src/main.rs"
git -C "$r" init -q && git -C "$r" add .
out=$(bash "$tm" "$r" 2)
row() { printf '%s\n' "$out" | awk -F'\t' -v m="$1" '$1 == m'; }
[ "$(row crates/a | cut -f2)" = 3 ] || fail a "crates/a should have 3 tests: $(row crates/a)"
[ "$(row crates/a | cut -f4)" = over_budget ] || fail b "crates/a over a budget of 2 not flagged"
[ "$(row crates/b | cut -f2)" = 1 ] || fail c "crates/b should have 1 test: $(row crates/b)"
[ -z "$(row crates/b | cut -f4)" ] || fail d "crates/b flagged under budget"
[ "$(row web | cut -f2)" = 3 ] || fail e "web should have 3 tests: $(row web)"
[ "$(row scripts | cut -f2)" = 1 ] || fail f "scripts (no manifest, top-level dir) should have 1: $(row scripts)"
[ "$(printf '%s\n' "$out" | head -n 1 | cut -f1)" != crates/b ] || fail g "not sorted biggest first"
# one test file only: grep -c prints no file name unless -H (3.10.1 put it in ".")
s="$T/s"; mkdir -p "$s/crates/one/src"; printf '[package]\n' > "$s/crates/one/Cargo.toml"
printf '#[test]\nfn a() {}\n' > "$s/crates/one/src/lib.rs"; git -C "$s" init -q && git -C "$s" add .
[ "$(bash "$tm" "$s" | cut -f1,2)" = "crates/one	1" ] || fail i "a single test file is not mapped to its module: $(bash "$tm" "$s")"
bash "$tm" "$T/nope" >/dev/null 2>&1 && fail h "a non-repo did not fail"
[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
