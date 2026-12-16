#!/bin/bash
# Scenarios for hooks/symbol-grep.sh. Exit 0 = every scenario behaved.
#   usage: symbol-grep-test.sh <hooks-dir> [base|alternatives]
set -uo pipefail
hooks="$1"; set_="${2:-base}"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export TMPDIR="$T"
fails=0
fail() { echo "  FAIL $1: $2"; fails=$((fails+1)); }
n=0
# g <want-exit> <label> <tool> <input-json> [agent]
g() {
  local rc
  jq -nc --arg t "$3" --argjson i "$4" --arg a "${5:-ag$n}" --arg cwd "${CWD:-/nowhere}" '{hook_event_name:"PreToolUse", session_id:"s1", agent_id:$a, cwd:$cwd, tool_name:$t, tool_input:$i}' \
    | bash "$hooks/symbol-grep.sh" >/dev/null 2>"$T/err"; rc=$?
  [ "$rc" = "$1" ] || fail "$2" "exit $rc, expected $1 ($(cat "$T/err"))"
  n=$((n+1))
}
if [ "$set_" = base ]; then
g 2 "Grep CamelCase in rs glob" Grep '{"pattern":"RestoreError","glob":"*.rs"}'
g 2 "Grep fn def with type rust" Grep '{"pattern":"fn restore_world","type":"rust"}'
g 2 "Grep snake_case in a .gd path" Grep '{"pattern":"spawn_npc","path":"godot/scripts/npc.gd"}'
g 2 "Grep func in gd glob" Grep '{"pattern":"func _on_body_entered","glob":"**/*.gd"}'
g 2 "rg -t rust identifier" Bash '{"command":"rg -n RestoreError -t rust crates"}'
g 2 "rg quoted impl, -g *.rs" Bash '{"command":"cd /r && rg -n \"impl Restore\" -g \"*.rs\" | head"}'
g 2 "grep --include=*.rs" Bash "{\"command\":\"grep -rn 'struct WorldState' --include=*.rs crates\"}"
g 0 "Grep free text" Grep '{"pattern":"TODO: restore order","glob":"*.rs"}'
g 0 "Grep plain word" Grep '{"pattern":"restore","glob":"*.rs"}'
g 0 "Grep identifier in toml" Grep '{"pattern":"astra_sim","glob":"*.toml"}'
g 0 "Grep identifier with no scope" Grep '{"pattern":"RestoreError"}'
g 0 "rg in md" Bash '{"command":"rg -n RestoreError docs/notes.md"}'
g 0 "not a search" Bash '{"command":"cargo test -p astra_sim restore_world"}'
g 0 "other tool" Read '{"file_path":"src/lib.rs"}'
# 3.10.3: the identical search is blocked again (12 of 30 greps after a block
# in ASTRA were the same command); a different search is judged on its own
g 2 "first try" Grep '{"pattern":"OfferBoard","glob":"*.rs"}' same
g 2 "identical second try blocked again" Grep '{"pattern":"OfferBoard","glob":"*.rs"}' same
g 0 "a different search by the same agent passes" Grep '{"pattern":"offer board","glob":"*.rs"}' same
g 2 "another agent is blocked too" Grep '{"pattern":"OfferBoard","glob":"*.rs"}' other
CLAUDIO_SYMBOL_GREP=allow g 0 "switched off" Grep '{"pattern":"NewThing","glob":"*.rs"}'
# 3.11.0: code copies under .sdlc/ are in neither LSP nor tags
g 0 "cd into .sdlc then grep ." Bash "{\"command\":\"cd /r/.sdlc/s/review/T1/variant && grep -rn 'face_lean' --include='*.rs' .\"}"
g 0 "Grep path under .sdlc" Grep '{"pattern":"face_lean","path":"/r/.sdlc/s/review/T1/variant/src/a.rs"}'
CWD=/r/.sdlc/s/review/T1/variant g 0 "payload cwd under .sdlc" Bash "{\"command\":\"grep -rn 'face_lean' --include='*.rs' .\"}"
CWD=/r g 0 "relative .sdlc target" Bash "{\"command\":\"grep -rn 'face_lean' --include='*.rs' .sdlc/s/review/T1/variant\"}"
CWD=/r g 2 "crates still blocked" Bash "{\"command\":\"grep -rn 'face_lean' --include='*.rs' crates\"}"
else
# 3.10.2, from the ASTRA transcripts of 2026-11-21: 32 alternations, 4 static
# func and 12 short names went through 3.10.1
g 2 "BRE alternation of funcs" Bash "{\"command\":\"grep -rn 'func spawn_npc\\\\|func despawn_npc' --include=*.gd godot\"}"
g 2 "ERE group of names" Grep '{"pattern":"func (spawn|despawn)_npc","glob":"*.gd"}'
g 2 "rg alternation, one CamelCase" Bash "{\"command\":\"rg -n 'RestoreError|restore failed' -t rust crates\"}"
g 2 "group with a struct" Grep '{"pattern":"(struct|enum) WorldState","type":"rust"}'
g 2 "static func in gd" Grep '{"pattern":"static func build_label","glob":"*.gd"}'
g 2 "static func short name" Bash "{\"command\":\"rg -n 'static func make' -g '*.gd'\"}"
g 2 "pub(crate) async fn" Grep '{"pattern":"pub(crate) async fn load","glob":"*.rs"}'
g 2 "fn with an open paren" Grep '{"pattern":"fn spawn_npc\\(","glob":"*.rs"}'
g 2 "short field access" Grep '{"pattern":"\\.label","glob":"*.gd"}'
g 2 "short path access" Grep '{"pattern":"::label","glob":"*.rs"}'
# 3.10.3: a plain word is text, as a word or in tags (ASTRA false positives)
g 0 "plain word as a word" Grep '{"pattern":"\\bcost\\b","glob":"*.rs"}'
g 0 "rg -w plain word" Bash '{"command":"rg -nw label -t gd scripts"}'
mkdir -p "$T/r/.git"; printf 'label\tsrc/ui.gd\t/^var label$/\n' > "$T/r/tags"
CWD="$T/r" g 0 "plain word the tags index defines" Grep '{"pattern":"label","glob":"*.gd"}'
# what must keep passing
g 0 "plain word, no tags" Grep '{"pattern":"cost","glob":"*.rs"}'
g 0 "alternation of free text" Grep '{"pattern":"TODO|FIXME","glob":"*.rs"}'
g 0 "test-name prefix" Bash "{\"command\":\"grep -rn 'fn test_\\\\|#\\\\[test\\\\]' --include=*.rs crates\"}"
g 0 "keyword as a word" Grep '{"pattern":"\\bself\\b","glob":"*.rs"}'
g 0 "test output piped to grep" Bash "{\"command\":\"cargo test -p astra_sim 2>&1 | grep -E 'test result|FAILED|panicked' | head\"}"
g 0 "godot test output piped" Bash "{\"command\":\"godot --headless -s addons/gut/gut_cmdln.gd 2>&1 | grep -E 'Passed|Failed|spawn_npc'\"}"
g 0 "grep on a test log file" Bash "{\"command\":\"grep -n 'RestoreError\\\\|panicked' /tmp/test.log\"}"
g 0 "alternation in toml" Grep '{"pattern":"astra_sim|WorldState","glob":"*.toml"}'
m2=$(jq -nc '{tool_name:"Grep", session_id:"s1", agent_id:"ag-y", tool_input:{pattern:"TODO|spawn_npc", glob:"*.gd"}}' | bash "$hooks/symbol-grep.sh" 2>&1)
printf '%s' "$m2" | grep -q "'spawn_npc'" || fail msg2 "message does not name the symbol alternative: $m2"
fi
if [ "$set_" = adoption ]; then
# 3.10.3, ASTRA 2026-11-20..23: ~21 of 101 blocks were false positives
g 0 "keywords only, empty symbol" Bash "{\"command\":\"grep -rn '^fn \\\\|^struct \\\\|^impl' --include=*.rs crates\"}"
g 0 "keywords only, rg" Bash "{\"command\":\"rg -n '^(pub )?(struct|enum|trait) ' -t rust crates\"}"
for w in of step clear seed figure mena asteroid anchor render; do
  g 0 "common word '$w' as a word" Bash "{\"command\":\"rg -nw $w -t rust crates\"}"
  g 0 "common word '$w' with \\\\b" Grep "{\"pattern\":\"\\\\b$w\\\\b\",\"glob\":\"*.rs\"}"
done
g 0 "Spanish/English word alternation" Bash "{\"command\":\"rg -n 'mineral|\\\\bmena\\\\b|ore' -t rust crates\"}"
g 0 "word alternation with a capital" Grep '{"pattern":"anchor|Anchor|legend","glob":"*.gd"}'
# real identifiers keep blocking, through Bash and the Grep tool
g 2 "CamelCase type" Bash '{"command":"rg -n OfferBoard -t rust crates"}'
g 2 "snake_case fn" Grep '{"pattern":"restore_world","type":"rust"}'
g 2 "fn definition" Bash "{\"command\":\"grep -rn 'fn seed' --include=*.rs crates\"}"
g 2 "path access" Grep '{"pattern":"Kind::Ore","glob":"*.rs"}'
g 2 "CONST_CASE" Grep '{"pattern":"MAX_SEEDS","glob":"*.rs"}'
g 2 "Grep tool, real symbol among words" Grep '{"pattern":"anchor|AnchorPoint","glob":"*.gd"}'
# repetition: identical blocked again, different judged on its own, escape
C="{\"command\":\"rg -n 'RestoreError' -t rust crates | head\"}"
g 2 "first block" Bash "$C" rep
g 2 "identical command blocked again" Bash "$C" rep
grep -q 'already blocked' "$T/err" || fail rep-msg "repeat message does not say so: $(cat "$T/err")"
grep -q 'LSP' "$T/err" && grep -q 'tags' "$T/err" || fail rep-msg2 "repeat message does not send to LSP and tags"
g 2 "different symbol grep still judged" Bash '{"command":"rg -n WorldState -t rust crates"}' rep
g 0 "different text grep passes" Bash '{"command":"rg -n restore -t rust crates"}' rep
g 0 "CLAUDIO_GREP_OK=1 prefix passes" Bash "{\"command\":\"CLAUDIO_GREP_OK=1 rg -n 'RestoreError' -t rust crates | head\"}" rep
CLAUDIO_GREP_OK=1 g 0 "CLAUDIO_GREP_OK in the environment passes" Grep '{"pattern":"RestoreError","glob":"*.rs"}' rep
# the hook runs for the Grep tool too (template in the repo, settings.json installed)
st="$hooks/../settings.template.json"; [ -f "$st" ] || st="$hooks/../settings.json"
jq -e '[.hooks.PreToolUse[] | select(.matcher | split("|") | index("Grep")) | .hooks[].command | select(test("symbol-grep"))] | length > 0' "$st" >/dev/null \
  || fail matcher "symbol-grep is not registered for the Grep tool in $st"
fi
[ "$set_" = base ] && {
m=$(jq -nc '{tool_name:"Grep", session_id:"s1", agent_id:"ag-x", tool_input:{pattern:"Zed_Thing", glob:"*.rs"}}' | bash "$hooks/symbol-grep.sh" 2>&1)
printf '%s' "$m" | grep -q 'LSP' || fail msg "message does not name LSP"
}
[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
