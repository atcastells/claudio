#!/bin/bash
# mode: per-session mode switches. /vibe turns Vibe on, /vibe off returns to Spec;
# /orchestrate turns Orchestrate on, /orchestrate off turns it off (independent of
# Spec/Vibe). /orchestrate <dir of .sdlc/<slug>> also records the active chain
# (lib/chain.sh); /orchestrate allow-test <file> lets agents of this session
# weaken that test file for 30 minutes (test-guard reads the list);
# /tests-prune <module dir> lets them remove or merge assertions of the test
# files under that directory for 4 hours (a consolidation, see the tests-prune
# skill). /trust reports the trust level of .claude/workflow.json (main checkout)
# and /trust 1|2 sets it (1 supervised, 2 parallel sessions; trust-guard blocks
# the agent from changing it). Only a typed
# prompt reaches this hook in a session, so a model does not grant itself the
# exception by mistake (running this script by hand would). UserPromptSubmit toggles the session markers; SessionStart re-injects
# the notices after compact/resume and clears the markers on startup/clear. Never
# echoes the prompt. Always exit 0.

. "$(dirname "$0")/lib/mode.sh"
. "$(dirname "$0")/lib/chain.sh"

ON="Claudio: this session is in Vibe mode (/vibe off returns to Spec). Follow ~/.claude/skills/vibe/SKILL.md (read it again after a compaction): read .sdlc/map.md and the open .sdlc/vibe/*.md first. Small, non-final changes open no .sdlc/<slug>/ and need no approval; promote an idea to intent.md when it settles. Git stays with the developer; credentials, the release rule and verifying before claiming still apply."
OFF="Claudio: this session is back in Spec mode: the full artifact chain applies (intent, spec, approved plan)."
ORCH_ON="Claudio: this session is in Orchestrate mode (/orchestrate off turns it off). Follow ~/.claude/skills/orchestrate/SKILL.md (read it again after a compaction): you plan, delegate every task to the integrator agent, read only the header and summary of the artifact it returns, and decide what to persist. You do not explore, edit or run tests; a hook blocks it outside the chain (.sdlc/<slug>/, also another repo's), read-only git and git add/commit/push. Do not call the advisor tool (it would advise this model with itself); if it is on, ask the developer for /advisor off. Meant for a main session on a stronger model than the integrator (Opus 5.5)."
ORCH_OFF="Claudio: Orchestrate mode is off: the main session works as usual."

emit() {
  jq -n --arg e "$1" --arg c "$2" \
    '{hookSpecificOutput:{hookEventName:$e, additionalContext:$c}}'
}

payload=$(cat)
event=$(printf '%s' "$payload" | jq -r '.hook_event_name // ""' 2>/dev/null)
sid=$(printf '%s' "$payload" | jq -r '.session_id // ""' 2>/dev/null)
marker=$(mode_marker "$sid") || exit 0
omarker=$(orch_marker "$sid") || exit 0

# toggle <marker> <first word after the command> <on text> <off text>
toggle() {
  if [ "$2" = off ]; then
    rm -f "$1" 2>/dev/null
    [ -e "$1" ] && exit 0
    emit UserPromptSubmit "$4"
  else
    # Never write through a planted link (shared /tmp): remove, then create exclusively
    rm -f "$1"
    ( set -C; : > "$1" ) 2>/dev/null || exit 0
    emit UserPromptSubmit "$3"
  fi
}

# same_model: a note when the main session already runs the integrator's model,
# read from the last assistant turn of the transcript (empty when unknown)
same_model() {
  local tp m
  tp=$(printf '%s' "$payload" | jq -r '.transcript_path // ""' 2>/dev/null)
  [ -n "$tp" ] && [ -r "$tp" ] || return 0
  m=$(tail -n 400 "$tp" 2>/dev/null | jq -r 'select(.type? == "assistant") | .message.model? // empty' 2>/dev/null | tail -n 1)
  case "$m" in claude-opus*) printf ' Note: this main session runs %s, the integrator'"'"'s model, so the cost split of the mode does not apply; its gain here is a short main context. Fable 5.2 at session start restores it.' "$m" ;; esac
}

# allow_test "<rest of the prompt line>": appends "<epoch> <file>" to the
# session's allow list (never through a link)
allow_test() {
  local f list
  read -r _ f _ <<< "$1"
  list="${marker%/claudio-mode-*}/claudio-allow-$sid"
  if ! printf '%s' "$f" | grep -qE '^[A-Za-z0-9_./~-]+$' || printf '/%s/' "$f" | grep -qF '/../'; then
    emit UserPromptSubmit "Claudio: /orchestrate allow-test needs one test file path (letters, digits, . _ - /). Nothing was allowed."
    return 0
  fi
  [ -L "$list" ] && rm -f "$list"
  printf '%s %s\n' "$(date +%s)" "$f" >> "$list" 2>/dev/null || return 0
  emit UserPromptSubmit "Claudio: the developer allows weakening the test file $f for 30 minutes (test-guard lets any agent of this session edit it). Tell the agent that edits it; say in the report what was removed and why."
}

# prune_module "<module dir>": appends "<epoch> <dir>" to the session's prune
# list (never through a link)
prune_module() {
  local d list
  read -r d _ <<< "$1"
  d="${d%/}"
  list="${marker%/claudio-mode-*}/claudio-prune-$sid"
  if [ -z "$d" ] || ! printf '%s' "$d" | grep -qE '^[A-Za-z0-9_./~-]+$' || printf '/%s/' "$d" | grep -qF '/../'; then
    emit UserPromptSubmit "Claudio: /tests-prune needs one module directory (letters, digits, . _ - /). Nothing was allowed."
    return 0
  fi
  [ -L "$list" ] && rm -f "$list"
  printf '%s %s\n' "$(date +%s)" "$d" >> "$list" 2>/dev/null || return 0
  emit UserPromptSubmit "Claudio: the developer opened a test prune of $d for 4 hours: test-guard lets agents of this session remove or merge assertions in the test files under it (skips and commented-out tests stay blocked). Follow ~/.claude/skills/tests-prune/SKILL.md: baseline first, and the prune is kept only if the mutation score does not drop."
}

# trust_cmd "<rest of the prompt line>": /trust reports the level of the main
# checkout's .claude/workflow.json, /trust 1|2 sets it (temp file + mv, never
# through a link, every other key kept)
trust_cmd() {
  local a extra cwd gc root f tmp lvl
  read -r a extra <<< "$1"
  cwd=$(printf '%s' "$payload" | jq -r '.cwd // ""' 2>/dev/null)
  [ -d "$cwd" ] || cwd=.
  gc=$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
  case "$gc" in */.git) root="${gc%/.git}" ;; "") root="$cwd" ;; *) root="$gc" ;; esac
  f="$root/.claude/workflow.json"
  if [ -z "$a" ]; then
    # The file comes with the repo: never repeat a value that is not 1 or 2
    lvl=1; [ "$(jq -c '.trust' "$f" 2>/dev/null)" = 2 ] && lvl=2
    emit UserPromptSubmit "Claudio: the trust level is $lvl (1 supervised, 2 parallel sessions). /trust 1 or /trust 2 changes it."
    return 0
  fi
  if { [ "$a" != 1 ] && [ "$a" != 2 ]; } || [ -n "$extra" ]; then
    emit UserPromptSubmit "Claudio: /trust takes 1 or 2 only. Nothing changed."
    return 0
  fi
  if [ ! -f "$f" ] || [ -L "$f" ] || [ -L "$root/.claude" ] || ! jq -e 'type == "object"' "$f" >/dev/null 2>&1; then
    emit UserPromptSubmit "Claudio: $f is missing, a link or not a JSON object, so the trust level was not written. Run /repo-setup first."
    return 0
  fi
  tmp=$(mktemp "$root/.claude/.workflow.XXXXXX") || return 0
  cp -p "$f" "$tmp" 2>/dev/null  # keeps the original's permissions
  if jq --argjson t "$a" '.trust = $t' "$f" > "$tmp" 2>/dev/null && mv "$tmp" "$f"; then
    if [ "$a" = 1 ]; then
      emit UserPromptSubmit "Claudio: trust is now 1 (supervised): one session at a time; the agent does not propose opening more."
    else
      emit UserPromptSubmit "Claudio: trust is now 2: the agent may propose parallel sessions, one per worktree (see ~/.claude/skills/parallel/SKILL.md)."
    fi
  else
    rm -f "$tmp"
  fi
}

case "$event" in
  UserPromptSubmit)
    first=$(printf '%s' "$payload" | jq -r '.prompt // "" | split("\n")[0]' 2>/dev/null)
    first="${first#"${first%%[![:space:]]*}"}"
    first="${first%"${first##*[![:space:]]}"}"
    case "$first" in "/tests-prune "*) prune_module "${first#/tests-prune }"; exit 0 ;; esac
    case "$first" in "/trust"|"/trust "*) trust_cmd "${first#/trust}"; exit 0 ;; esac
    for cmd in vibe orchestrate; do
      rest="${first#/$cmd}"
      [ "$first" = "/$cmd" ] || [ "${rest# }" != "$rest" ] || continue
      read -r word _ <<< "$rest"
      if [ "$cmd" = vibe ]; then toggle "$marker" "$word" "$ON" "$OFF"; exit 0; fi
      if [ "$word" = allow-test ]; then allow_test "$rest"; exit 0; fi
      if [ "$word" != off ] && [ "$word" != on ] && [ -n "$word" ]; then
        ( toggle "$omarker" on "$ORCH_ON" "$ORCH_OFF" ) >/dev/null
        chain=$(cd "${word/#\~/$HOME}" 2>/dev/null && pwd -P)
        if chain_ok "$chain"; then
          chain_set "$sid" "$chain"
          emit UserPromptSubmit "$ORCH_ON Active chain: $chain$(same_model)"
        else
          emit UserPromptSubmit "$ORCH_ON No active chain recorded: the argument is not a .sdlc/<slug>/ directory with intent, spec, plan or context.md. Writing the chain's plan.md records it.$(same_model)"
        fi
        exit 0
      fi
      if [ "$word" = off ]; then toggle "$omarker" off "$ORCH_ON" "$ORCH_OFF"
      else toggle "$omarker" "" "$ORCH_ON$(same_model)" "$ORCH_OFF"; fi
      exit 0
    done
    ;;
  SessionStart)
    src=$(printf '%s' "$payload" | jq -r '.source // ""' 2>/dev/null)
    case "$src" in
      compact|resume)
        ctx=""
        [ -e "$marker" ] && ctx="$ON"
        [ -e "$omarker" ] && ctx="${ctx:+$ctx }$ORCH_ON"
        [ -n "$ctx" ] && emit SessionStart "$ctx"
        ;;
      startup|clear) rm -f "$marker" "$omarker" "${marker%/claudio-mode-*}/claudio-allow-$sid" "${marker%/claudio-mode-*}/claudio-prune-$sid" ;;
    esac
    ;;
esac
exit 0
