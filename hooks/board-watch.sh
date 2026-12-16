#!/bin/bash
# board-watch: tells the agent when a Kanvas card was approved or closed while
# one of its Bash commands ran, since only the person does that. PreToolUse
# (Bash) stores the state of each card; PostToolUse and PostToolUseFailure
# compare. Reported: any card that reaches `done`, or `todo` from anything but
# `doing` (that one is `kanvas pause`). A notice, never a block: the person may
# have moved the card meanwhile. Silent without a board. Only card ids and
# known states are printed: the rest of the file is other people's text.
payload=$(cat)
. "$(dirname "$0")/lib/board.sh"
IFS=$'\t' read -r event tool sid use cwd <<< "$(printf '%s' "$payload" | jq -r '[.hook_event_name, .tool_name, .session_id, .tool_use_id, .cwd] | map(. // "-") | @tsv' 2>/dev/null)"
[ "$tool" = Bash ] || exit 0
case "$sid$use" in *[!A-Za-z0-9_-]*) exit 0 ;; esac
snap="${TMPDIR:-/tmp}"; snap="${snap%/}/claudio-board-$sid-$use"
umask 077
states() {
  jq -ce '[.tasks[] | {(.id | tostring): (.state as $s | if ["proposed","todo","doing","review","done"] | index($s) then $s else "other" end)}] | add // {}' "$1" 2>/dev/null
}

case "$event" in
  PreToolUse)
    board=$(board_path "$cwd") && now=$(states "$board") || exit 0
    rm -f "$snap"
    ( set -C; printf '%s\n%s\n' "$board" "$now" > "$snap" ) 2>/dev/null ;;
  PostToolUse|PostToolUseFailure)
    [ -f "$snap" ] && [ ! -L "$snap" ] || exit 0
    { IFS= read -r board; IFS= read -r old; } < "$snap"
    rm -f "$snap"
    now=$(states "$board") || exit 0
    moved=$(jq -rn --argjson a "$old" --argjson b "$now" '
      [$b | to_entries[] | ($a[.key] // "new") as $was
       | select(.value != $was and (.value == "done" or (.value == "todo" and $was != "doing")))
       | select(.key | test("^[A-Za-z0-9_-]{1,20}$"))
       | "\(.key) (\($was) -> \(.value))"] | join(", ")' 2>/dev/null)
    [ -n "$moved" ] || exit 0
    jq -nc --arg e "$event" --arg m "board-watch: while this command ran, the board changed: $moved. Only the person approves or closes cards. If your command did it, tell them which card and how; if they did it, carry on." \
      '{hookSpecificOutput: {hookEventName: $e, additionalContext: $m}}' ;;
esac
exit 0
