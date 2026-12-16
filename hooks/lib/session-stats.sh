#!/bin/bash
# Claudio's session statistics: one metadata-only row per Claude Code session.
#   session-stats.sh collect <transcript.jsonl>   upsert that session's row
#   session-stats.sh backfill [projects-dir]       every session under ~/.claude/projects
#   session-stats.sh csv [proposals]               print the sessions (or proposals) as CSV
#   session-stats.sh export <dir> | export off     also copy sessions.csv and proposals.csv there after each collect
#   session-stats.sh export-now                    copy them now
# Store: ${CLAUDIO_STATS_DIR:-~/.claude/workflow/stats}/sessions.jsonl (one row per
# session; a later collect replaces the row). Rows hold timings, tokens, cost,
# tool counts, test outcomes and Claudio-rule signals (the gap before a person's prompt is not active time), never text, code,
# commands or tool output. Subagent transcripts (<session>/subagents/*.jsonl)
# are folded into their session's row.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
jqf="$here/session-stats.jq"
dir="${CLAUDIO_STATS_DIR:-$HOME/.claude/workflow/stats}"
db="$dir/sessions.jsonl"

# Most telling columns first: a spreadsheet pane shows the first few
COLS='["date","project","task_type","model","cost_usd","active_min","sub_active_min","test_min","test_share","flags","test_runs","test_fails","test_full","rerun_noedit","red5","max_streak","greps","lsp","lsp_avail","edits","edits_test","tests_added","reads","bash","subagents","agents","integ_launches","integ_dup","orch","main_code_edits","ask_min","tok_k","out_k","cost_source","claudio","cc_version","entry","org","month","session"]'

# row <main.jsonl>: prints one JSON row, or nothing when the file is not a session
row() {
  local main="$1" sid subdir lsp=false claudio=""
  sid=$(basename "$main" .jsonl)
  case "$sid" in ""|*[!A-Za-z0-9_-]*) return 0 ;; esac
  subdir="$(dirname "$main")/$sid/subagents"
  grep -q 'Language Server Protocol' "$main" "$subdir"/*.jsonl 2>/dev/null && lsp=true
  [ -n "${CLAUDIO_STATS_VERSION:-}" ] && claudio="$CLAUDIO_STATS_VERSION"
  {
    jq -nR --argjson sub false -f "$jqf" "$main" 2>/dev/null
    for s in "$subdir"/*.jsonl; do
      [ -f "$s" ] && jq -nR --argjson sub true -f "$jqf" "$s" 2>/dev/null
    done
  } | jq -sc --arg sid "$sid" --argjson lsp "$lsp" --arg claudio "$claudio" '
    def r1: . * 10 | round / 10;
    def r2: . * 100 | round / 100;
    def sumk($k): map(.[$k] // 0) | add // 0;
    def tool($k): map(.tools[$k] // 0) | add // 0;
    .[0] as $m | .[1:] as $s
    | select($m != null and $m.first != null)
    | (($m.cwd // "") | sub("/\\.claude/worktrees/.*$"; "") | split("/") | map(select(. != "")) | last // "unknown") as $project
    | (. | sumk("test_runs")) as $runs
    | ($m.active_min + ($s | sumk("active_min"))) as $act
    | ([.[] | .tools | to_entries[] | .value] | add // 0) as $calls
    | (tool("edit")) as $edits | (tool("read")) as $reads | (tool("grep")) as $greps | (tool("lsp")) as $lspn
    | ($m.tools | to_entries | map(.value) | add // 0) as $mcalls
    | ($m.tools.edit // 0) as $medits | (($m.tools.read // 0) + ($m.tools.grep // 0)) as $mreads
    | (. | sumk("test_min")) as $tmin
    | {
        session: $sid,
        date: ($m.first | todate), month: ($m.first | todate | .[0:7]),
        project: $project, org: (($m.org // "") | .[0:8]), entry: ($m.entry // ""),
        claudio: $claudio, cc_version: ($m.cc_version // ""), model: ($m.model // ""),
        task_type: (if $runs == 0 and ($calls == 0 or $edits / $calls < 0.15) then "exploración/consulta"
                    elif $act > 0 and $tmin / $act > 0.35 then "testing/depuración"
                    elif ($s | length) >= 3 and ($m.tools.agent // 0) * 3 >= $medits then "mixta/orquestación"
                    elif $mcalls > 0 and $medits / $mcalls >= 0.25 then "implementación"
                    elif $mcalls > 0 and $mreads / $mcalls >= 0.4 then "revisión/lectura"
                    else "mixta/orquestación" end),
        active_min: ($m.active_min | r1), sub_active_min: ($s | sumk("active_min") | r1), subagents: ($s | length),
        cost_usd: ((if $m.cost_usd != null then $m.cost_usd else (. | sumk("est_usd")) end) | r2),
        cost_source: (if $m.cost_usd != null then "claude" else "estimado" end),
        tok_k: ([.[] | .tok | .in + .cc + .cr + .out] | add / 1000 | round),
        out_k: ([.[] | .tok.out] | add / 1000 | round),
        test_runs: $runs, test_fails: (. | sumk("test_fails")), test_full: (. | sumk("test_full")),
        test_min: ($tmin | r1), test_share: (if $act > 0 then ($tmin / $act | r2) else 0 end),
        rerun_noedit: (. | sumk("rerun_noedit")), red5: (. | sumk("red5")), max_streak: (map(.max_streak) | max),
        ask_min: ($m.ask_min | r1), edits: $edits, edits_test: (. | sumk("edits_test")), tests_added: (. | sumk("tests_added")),
        reads: $reads, greps: $greps, lsp: $lspn, lsp_avail: $lsp, bash: tool("bash"),
        agents: ($m.agents | to_entries | map("\(.key)=\(.value)") | join(" ")),
        integ_launches: $m.integ_launches, integ_dup: $m.integ_dup, orch: $m.orch, main_code_edits: $m.main_code_edits
      }
    | .flags = ([
        (if .red5 > 0 then "rojo_x5" else empty end),
        (if .test_runs >= 4 and .rerun_noedit / .test_runs > 0.5 then "repite_sin_editar" else empty end),
        (if .test_runs >= 4 and .test_full / .test_runs > 0.7 then "suite_completa" else empty end),
        (if .tests_added > 15 then "muchos_tests_nuevos" else empty end),
        (if .lsp_avail and .greps >= 10 and .lsp == 0 then "grep_sin_lsp" else empty end),
        (if .orch and .main_code_edits > 0 then "principal_edita" else empty end),
        (if .integ_dup > 0 then "integrador_duplicado" else empty end)
      ] | join(" "))'
}

# upsert <json rows...> (stdin): replaces rows with the same session, under a mkdir lock
upsert() {
  local new lock="$db.lock" n=0
  new=$(cat); [ -n "$new" ] || return 0
  mkdir -p "$dir" || return 1
  while ! mkdir "$lock" 2>/dev/null; do
    n=$((n+1)); [ $n -gt 50 ] && return 1
    sleep 0.1
  done
  {
    [ -f "$db" ] && jq -c --argjson ids "$(printf '%s\n' "$new" | jq -sc 'map(.session)')" \
      'select(.session as $s | $ids | index($s) | not)' "$db"
    printf '%s\n' "$new"
  } > "$db.tmp" && mv "$db.tmp" "$db"
  rmdir "$lock"
}

PCOLS='["id","date","signal","evidence","proposal","component","expected_effect","status"]'
csv() {
  local f="$db" cols="$COLS"
  [ "${1:-}" = proposals ] && { f="$dir/proposals.jsonl"; cols="$PCOLS"; }
  [ -f "$f" ] || return 0
  jq -nr --argjson cols "$cols" '$cols, ([inputs] | sort_by(.date) | .[] | .date |= (sub("T"; " ") | .[0:16]) | [.[$cols[]]]) | @csv' "$f"
}

export_copy() {
  local to
  [ -f "$dir/export-dir" ] || return 0
  to=$(cat "$dir/export-dir"); [ -d "$to" ] || return 0
  csv > "$to/sessions.csv.tmp" && mv "$to/sessions.csv.tmp" "$to/sessions.csv"
  [ -f "$dir/proposals.jsonl" ] && csv proposals > "$to/proposals.csv.tmp" && mv "$to/proposals.csv.tmp" "$to/proposals.csv"
  return 0
}

cmd="${1:-}"; shift || true
case "$cmd" in
  collect)
    [ -f "${1:-}" ] || exit 0
    [ -z "${CLAUDIO_STATS_VERSION:-}" ] && [ -f "$HOME/.claude/workflow/VERSION" ] && CLAUDIO_STATS_VERSION=$(tr -d '[:space:]' < "$HOME/.claude/workflow/VERSION")
    export CLAUDIO_STATS_VERSION="${CLAUDIO_STATS_VERSION:-}"
    row "$1" | upsert && export_copy ;;
  backfill)
    root="${1:-$HOME/.claude/projects}"; n=0
    for f in "$root"/*/*.jsonl; do
      [ -f "$f" ] || continue
      r=$(row "$f"); [ -n "$r" ] && { printf '%s\n' "$r"; n=$((n+1)); }
    done | upsert
    export_copy
    echo "sessions: $(jq -s length "$db" 2>/dev/null || echo 0) in $db" ;;
  csv) csv "${1:-}" ;;
  export-now) export_copy ;;
  export)
    mkdir -p "$dir"
    if [ "${1:-}" = off ]; then rm -f "$dir/export-dir"; echo "export off"
    else [ -d "${1:-}" ] || { echo "no such directory: ${1:-}" >&2; exit 1; }
      (cd "$1" && pwd) > "$dir/export-dir"; export_copy; echo "export: $(cat "$dir/export-dir")/sessions.csv"; fi ;;
  *) sed -n '2,6p' "$0"; exit 2 ;;
esac
