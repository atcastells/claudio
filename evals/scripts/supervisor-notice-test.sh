#!/bin/bash
# Table scenarios for hooks/supervisor-notice.sh. Exit 0 = every row behaved.
#   usage: supervisor-notice-test.sh <hooks-dir>
set -uo pipefail
hooks="$1"
fails=0
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
unset CLAUDE_PROJECT_DIR CLAUDIO_SUPERVISOR_NOTICE
export CLAUDIO_STATS_DIR="$T/stats"
# row <session> <date> <flags>
row() { jq -nc --arg s "$1" --arg d "$2" --arg f "$3" '{session:$s,date:$d,flags:$f,project:"secret-proj"}'; }
# case <name> <expect: warn|quiet> <today> <store lines (\n)> <last-report> <stamp> <env>
check() {
  local name="$1" want="$2" today="$3" store="$4" rep="$5" stamp="$6" env="$7" out got
  rm -rf "$CLAUDIO_STATS_DIR"; mkdir -p "$CLAUDIO_STATS_DIR"
  [ -n "$store" ] && printf '%b\n' "$store" > "$CLAUDIO_STATS_DIR/sessions.jsonl"
  [ -n "$rep" ] && printf '%s\n' "$rep" > "$CLAUDIO_STATS_DIR/last-report"
  [ -n "$stamp" ] && printf '%s\n' "$stamp" > "$CLAUDIO_STATS_DIR/supervisor-notice"
  out=$(echo '{"hook_event_name":"SessionStart","source":"startup"}' | env $env CLAUDIO_TODAY="$today" bash "$hooks/supervisor-notice.sh" 2>/dev/null); local rc=$?
  [ "$rc" = 0 ] || { echo "  FAIL $name: exit $rc"; fails=$((fails+1)); }
  got=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)
  if [ "$want" = warn ]; then
    case "$got" in *"/claudio-stats report"*) ;; *) echo "  FAIL $name: no notice"; fails=$((fails+1)) ;; esac
    case "$got" in *secret-proj*|*rojo_x5*) echo "  FAIL $name: store content leaked"; fails=$((fails+1)) ;; esac
    case "$got" in *" 2 "*) ;; *) echo "  FAIL $name: count missing (want 2): $got"; fails=$((fails+1)) ;; esac
  else
    [ -z "$got" ] || { echo "  FAIL $name: unexpected notice"; fails=$((fails+1)); }
  fi
  [ "$want" = warn ] && { [ "$(cat "$CLAUDIO_STATS_DIR/supervisor-notice" 2>/dev/null)" = "$today" ] || { echo "  FAIL $name: stamp not written"; fails=$((fails+1)); }; }
  return 0
}
D=2026-12-16
two="$(row a 2026-12-14 rojo_x5)\n$(row b 2026-12-10T09:08:02Z 'suite_completa grep_sin_lsp')\n$(row a 2026-12-15 rojo_x5)\n$(row c 2026-12-15 '')\n$(row d 2026-11-01 rojo_x5)"
check warns            warn  $D "$two" "" "" ""
check not-repeated     quiet $D "$two" "" "2026-12-12" ""
check warns-after-7    warn  $D "$two" "" "2026-12-08" ""
check recent-report    quiet $D "$two" "2026-12-13" "" ""
check old-report       warn  $D "$two" "2026-12-01" "" ""
check no-flags         quiet $D "$(row a 2026-12-15 '')" "" "" ""
check off              quiet $D "$two" "" "" "CLAUDIO_SUPERVISOR_NOTICE=off"
check missing-store    quiet $D "" "" "" ""
check corrupt-line     warn  $D "not json\n$two\n{\"date\":" "" "" ""
check corrupt-stamp    warn  $D "$two" "" "garbage" ""
[ "$fails" = 0 ] && echo "all passed"
exit "$fails"
