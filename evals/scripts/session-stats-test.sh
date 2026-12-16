#!/bin/bash
# Scenarios: lib/session-stats.sh turns a transcript (plus its subagents) into
# one metadata-only row, upserts it, and the Stop hook never blocks.
#   usage: session-stats-test.sh <hooks-dir>
set -uo pipefail
hooks="$1"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" CLAUDIO_STATS_DIR="$tmp/stats" CLAUDIO_STATS_VERSION=9.9.9
mkdir -p "$HOME" "$tmp/p/repo"
fails=0
fail() { echo "  FAIL $1"; fails=$((fails+1)); }
sid=11111111-2222-3333-4444-555555555555
tr="$tmp/p/repo/$sid.jsonl"
a() { jq -nc --arg t "$1" --argjson c "$2" '{type:"assistant", timestamp:$t, cwd:"/x/demo", entrypoint:"cli", version:"2.1.0",
      message:{id:("m"+$t), model:"claude-opus-5-5", usage:{input_tokens:10, cache_read_input_tokens:1000, output_tokens:100}, content:$c}}' >> "$tr"; }
u() { jq -nc --arg t "$1" --argjson c "$2" --argjson r "${3:-null}" '{type:"user", timestamp:$t, message:{content:$c}, toolUseResult:$r}' >> "$tr"; }
tu() { jq -nc --arg id "$1" --arg n "$2" --argjson i "$3" '[{type:"tool_use", id:$id, name:$n, input:$i}]'; }
tr_() { jq -nc --arg id "$1" '[{type:"tool_result", tool_use_id:$id, content:"ok"}]'; }
u 2026-11-18T10:00:00.000Z '"SECRET-PROMPT-TEXT"'
a 2026-11-18T10:00:05.000Z "$(tu t1 Bash '{"command":"cargo test"}')"
u 2026-11-18T10:01:05.000Z "$(tr_ t1)" '{"stdout":"test result: FAILED. 1 passed; 2 failed","stderr":""}'
a 2026-11-18T10:01:10.000Z "$(tu t2 Bash '{"command":"cargo test"}')"
u 2026-11-18T10:02:10.000Z "$(tr_ t2)" '{"stdout":"test result: ok. 3 passed","stderr":""}'
a 2026-11-18T10:02:20.000Z "$(tu e1 Edit '{"file_path":"/x/demo/src/lib.rs","old_string":"#[test]\nfn a() {}","new_string":"#[test]\nfn a() {}\n#[test]\nfn b() {}\n#[tokio::test]\nasync fn c() {}"}')"
u 2026-11-18T10:02:21.000Z "$(tr_ e1)"
a 2026-11-18T10:02:30.000Z "$(tu g1 Grep '{"pattern":"foo"}')"
u 2026-11-18T10:02:31.000Z "$(tr_ g1)"
a 2026-11-18T10:02:32.000Z "$(tu g2 Bash '{"command":"cd /x/demo && rg \"import pytest\" tests/ | head"}')"
u 2026-11-18T10:02:33.000Z "$(tr_ g2)"
a 2026-11-18T10:02:40.000Z "$(tu i1 Agent '{"subagent_type":"integrator","description":"T1 table","prompt":"[sdlc:demo/T1 est=5m/100k] go"}')"
u 2026-11-18T10:03:40.000Z "$(tr_ i1)"
a 2026-11-18T10:03:50.000Z "$(tu i2 Agent '{"subagent_type":"integrator","description":"T1 table","prompt":"[sdlc:demo/T1 est=5m/100k] again"}')"
u 2026-11-18T10:04:50.000Z "$(tr_ i2)"
# same tag, other work (its own description): not a duplicate
a 2026-11-18T10:05:00.000Z "$(tu i3 Agent '{"subagent_type":"integrator","description":"T1 docs review","prompt":"[sdlc:demo/T1 est=5m/100k] review"}')"
u 2026-11-18T10:05:30.000Z "$(tr_ i3)"
# a 2-hour idle gap is not active time
a 2026-11-18T12:04:50.000Z '[{"type":"text","text":"done"}]'
echo '{"type":"cost-state","startTime":1,"totalCostUSD":3.25}' >> "$tr"
echo 'not json' >> "$tr"
mkdir -p "$tmp/p/repo/$sid/subagents"; st="$tmp/p/repo/$sid/subagents/agent-x.jsonl"
jq -nc '{type:"assistant", timestamp:"2026-11-18T10:03:00.000Z", message:{id:"s1", model:"claude-opus-5-5", usage:{}, content:[{type:"tool_use", id:"s1t", name:"Bash", input:{command:"cargo nextest run -p demo 2>&1 | tee /tmp/x.log"}}]}}' > "$st"
jq -nc '{type:"user", timestamp:"2026-11-18T10:03:30.000Z", message:{content:[{type:"tool_result", tool_use_id:"s1t", content:[{type:"text", text:"Tests:  1 failed, 2 passed"}]}]}}' >> "$st"

bash "$hooks/lib/session-stats.sh" collect "$tr"
db="$CLAUDIO_STATS_DIR/sessions.jsonl"
[ -f "$db" ] || { echo "  FAIL no store"; exit 1; }
row=$(jq -c --arg s "$sid" 'select(.session == $s)' "$db")
chk() { [ "$(printf '%s' "$row" | jq -r "$1")" = "$2" ] || fail "$1 = $(printf '%s' "$row" | jq -r "$1"), want $2"; }
chk .project demo
chk .claudio 9.9.9
chk .cost_usd 3.25
chk .cost_source claude
chk .test_runs 3
chk .test_fails 2
chk .test_full 2
chk .rerun_noedit 1
chk .tests_added 2
chk .subagents 1
chk .greps 2
chk .edits 1
chk .integ_launches 3
chk .integ_dup 1
chk .orch true
chk .main_code_edits 1
chk .active_min 5.5
chk '.flags | contains("principal_edita")' true
chk '.flags | contains("integrador_duplicado")' true
grep -q 'SECRET-PROMPT-TEXT\|cargo test\|lib.rs' "$db" && fail "store holds transcript text"
# a second collect replaces the row
bash "$hooks/lib/session-stats.sh" collect "$tr"
[ "$(wc -l < "$db" | tr -d ' ')" = 1 ] || fail "collect twice left $(wc -l < "$db") rows"
# export and csv
mkdir -p "$tmp/out"; bash "$hooks/lib/session-stats.sh" export "$tmp/out" >/dev/null
[ "$(head -1 "$tmp/out/sessions.csv" | cut -d, -f1)" = '"date"' ] || fail "export has no header"
[ "$(wc -l < "$tmp/out/sessions.csv" | tr -d ' ')" = 2 ] || fail "export rows"
# hook: silent, exit 0, also with bad input
out=$(printf '{"hook_event_name":"Stop","transcript_path":"%s"}' "$tr" | CLAUDIO_STATS_SYNC=1 bash "$hooks/session-stats.sh"; echo "rc=$?")
[ "$out" = "rc=0" ] || fail "hook printed or failed: $out"
out=$(printf 'garbage' | bash "$hooks/session-stats.sh"; echo "rc=$?")
[ "$out" = "rc=0" ] || fail "hook with bad payload: $out"
[ $fails -eq 0 ] && echo "all passed"
