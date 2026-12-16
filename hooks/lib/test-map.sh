#!/bin/bash
# test-map: how many tests each module of a repo has, counted statically (no
# test runs). A module is the nearest directory with Cargo.toml, package.json,
# pyproject.toml, setup.py or go.mod; else the file's top-level directory.
#   test-map.sh [repo] [budget]   (repo: default .; budget: default 300)
# Prints "module<TAB>tests<TAB>files<TAB>flag", biggest first; flag is
# "over_budget" when a module has more tests than the budget. Counts only.
# Multi-line values go to awk through ENVIRON: BSD awk (macOS) rejects a
# newline in -v ("newline in string").
set -uo pipefail
repo="${1:-.}"; budget="${2:-300}"
case "$budget" in ""|*[!0-9]*) budget=300 ;; esac
root=$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null) || { echo "not a git repo: $repo" >&2; exit 1; }
cd "$root" || exit 1

re='#\[(tokio::)?test\]|^[[:space:]]*(it|test)\(|^[[:space:]]*(async[[:space:]]+)?def test_|^func Test[A-Z_]'
manifests=$(git ls-files | grep -E '(^|/)(Cargo\.toml|package\.json|pyproject\.toml|setup\.py|go\.mod)$' | grep -v node_modules | sed -E 's#/?[^/]+$##' | sort -u)

git ls-files -z -- '*.rs' '*.ts' '*.tsx' '*.js' '*.jsx' '*.mjs' '*.py' '*.go' \
  | xargs -0 grep -cHE "$re" 2>/dev/null \
  | TM_MANIFESTS="$manifests" awk -F: -v budget="$budget" '
      BEGIN { n = split(ENVIRON["TM_MANIFESTS"], m, "\n") }
      $NF > 0 {
        f = $0; sub(/:[0-9]+$/, "", f)
        best = ""
        for (i = 1; i <= n; i++) {
          d = m[i]
          if (d == "" ) continue
          if (index(f, d "/") == 1 && length(d) > length(best)) best = d
        }
        if (best == "") { best = f; sub(/\/.*$/, "", best); if (best == f) best = "." }
        t[best] += $NF; c[best] += 1
      }
      END { for (k in t) printf "%s\t%d\t%d\t%s\n", k, t[k], c[k], (t[k] > budget ? "over_budget" : "") }' \
  | sort -t "$(printf '\t')" -k2,2nr
