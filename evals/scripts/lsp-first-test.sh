#!/bin/bash
# Every agent that has the LSP tool says "LSP first" before its first section,
# where a subagent reads it before the task; the brief opens with ## Symbols and
# the integrator copies it into nested prompts. ASTRA 2026-11-21: subagents made
# 1 LSP call in 38 sessions with the rule buried mid-list.
#   usage: lsp-first-test.sh <root>
set -uo pipefail
root="$1"
fails=0
fail() { echo "  FAIL $1"; fails=$((fails+1)); }
n=0
for f in "$root"/agents/*.md; do
  grep -qE '^tools:.*[ ,]LSP(,|[[:space:]]|$)' "$f" || continue
  n=$((n+1))
  # the body up to its first "## " heading
  head=$(awk 'NR==1 && $0=="---" {fm=1; next} fm && $0=="---" {fm=0; next} fm {next} /^## / {exit} {print}' "$f")
  printf '%s' "$head" | grep -q '\*\*Symbols: LSP first.\*\*' || fail "$(basename "$f"): no 'Symbols: LSP first' before its first section"
  printf '%s' "$head" | grep -q 'workspaceSymbol' || fail "$(basename "$f"): LSP paragraph does not name workspaceSymbol"
  # 3.10.3: 3,395 of 3,600 greps went through Bash from integrators
  printf '%s' "$head" | grep -qF "rg '^Name\\t' tags" || fail "$(basename "$f"): LSP paragraph does not give the tags command"
  printf '%s' "$head" | grep -q 'proto' && printf '%s' "$head" | grep -q 'in Bash' || fail "$(basename "$f"): LSP paragraph does not cover proto and grep in Bash"
done
[ "$n" -ge 5 ] || fail "only $n agents with the LSP tool"
b="$root/skills/sdlc/templates/brief.md"
[ "$(grep -m 1 '^## ' "$b")" = "## Symbols" ] || fail "brief: ## Symbols is not the first section"
grep -qF "rg '^Name\\t' tags" "$b" && grep -q 'proto' "$b" || fail "brief: ## Symbols does not give the tags command or cover proto"
grep -q 'nested prompt' "$root/agents/integrator.md" && grep -q 'carries this paragraph as its first lines' "$root/agents/integrator.md" \
  || fail "integrator: nested prompts do not start with the LSP paragraph"
[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
