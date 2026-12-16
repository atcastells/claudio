#!/bin/bash
# orchestrator-guard: in Orchestrate mode the main session plans and decides; the
# integrator agent does the work. PreToolUse on Write|Edit|MultiEdit|NotebookEdit|Bash|Agent|Task|Read|SendMessage.
# Acts only when the session's orch marker exists.
# Main session (no agent_id), exit 2 = block. Allowed there:
#   - writes under a chain: .sdlc/<slug>/ of the repo that holds cwd (found by
#     walking up, so a cd into .sdlc/ does not matter), or an existing chain of
#     another repo (.sdlc/<slug>/ with intent, spec, plan or context.md). The
#     chain written becomes the session's active chain (lib/chain.sh);
#   - read-only git (status, diff, log, blame, show, grep, ls-files, ls-tree,
#     rev-parse, merge-base, cat-file -p/-t/-s/-e, branch in list form), also as
#     git -C <dir>, --no-pager, after "cd <dir> &&" and with 2>/dev/null or 2>&1; several of them
#     joined by ; && || and piped into head, tail, wc, cut, sort, uniq or grep
#     (metacharacters inside quotes, as in grep -E "(a|b)", are text);
#   - git add, commit and push, alone, and git checkout -b / switch -c, always
#     answered with permissionDecision "ask";
#   - calibrate.sh and the orchestrate clean.sh, alone;
#   no substitution, redirection, subshell or background.
#   - SendMessage: only to continue an agent on its own task (its actuals row);
#   - Agent: only integrator and scout; a plan row (T1 and up, no letter) is not delegated while the
#     chain's plan.md is still a draft; T0, pre-plan inspection, passes. An integrator whose
#     prompt (or cited brief) names 3+ other tasks' work/T<n>*.md artifacts and no state-*.md is blocked.
#   - Read: an integrator artifact (.sdlc/<slug>/work/*.md but its *-brief.md),
#     review/ output and any file outside .sdlc/ only with limit <= 40 (the
#     frontmatter and summary, or one cited file:line); the rest of the chain,
#     briefs, images and ~/.claude are read freely.
# Agents (agent_id set): git add/commit/push are blocked; an Edit/Write of a file
# another agent of the active chain edited in the last hour gets a warning
# (stdout JSON, exit 0): re-read it first.

. "$(dirname "$0")/lib/mode.sh"
. "$(dirname "$0")/lib/chain.sh"

payload=$(cat)
sid=$(printf '%s' "$payload" | jq -r '.session_id // ""' 2>/dev/null)
mode_is_orch "$sid" || exit 0
aid=$(printf '%s' "$payload" | jq -r '.agent_id // ""' 2>/dev/null)
tool=$(printf '%s' "$payload" | jq -r '.tool_name // ""' 2>/dev/null)
cwd=$(printf '%s' "$payload" | jq -r '.cwd // ""' 2>/dev/null)
cmd=$(printf '%s' "$payload" | jq -r '.tool_input.command // ""' 2>/dev/null)

block() {
  printf '%s\n' "BLOCKED by orchestrator-guard: Orchestrate mode, the main session does not $1.
Delegate it to the integrator agent (it edits, runs tests and launches the other agents) and read the artifact it returns. Allowed here: writing under .sdlc/<slug>/ (this repo's or the active chain's), read-only git, git add/commit/push (the developer confirms). /orchestrate off leaves the mode." >&2
  exit 2
}

# git_words <cmd>: prints "<verb> <rest>" of a git command, skipping -C <dir>,
# --no-pager and -P before the verb; returns 1 when it is not git
git_words() {
  local w rest more d
  read -r w rest <<< "$1"
  [ "$w" = git ] || return 1
  while :; do
    read -r w more <<< "$rest"
    case "$w" in
      --no-pager|-P) rest="$more" ;;
      -C) read -r d rest <<< "$more"; [ -n "$d" ] || return 1 ;;
      *) break ;;
    esac
  done
  [ -n "$rest" ] || return 1
  printf '%s\n' "$rest"
}

# plain_main <cmd>: the command without what reads nothing and writes no file:
# a leading "cd <plain dir> &&" (or ;), and 2>/dev/null, >/dev/null, 2>&1
plain_main() {
  printf '%s' "$1" | sed -E \
    -e 's#^[[:space:]]*cd[[:space:]]+[A-Za-z0-9_./~-]+[[:space:]]*(&&|;)[[:space:]]*##' \
    -e 's#[[:space:]]+[0-9&]?>>?[[:space:]]*/dev/null##g' \
    -e 's#[[:space:]]+[0-9]>&[0-9]##g'
}

# git_read <cmd>: 0 when <cmd> is a read-only git command
git_read() {
  local gw verb rest w list=0 val=0 pos=0
  gw=$(git_words "$1") || return 1
  verb="${gw%% *}"; rest="${gw#* }"; [ "$rest" = "$gw" ] && rest=""
  case " $rest " in *" --ext-diff"*|*" --output"*|*" --textconv"*|*" -o "*) return 1 ;; esac
  case "$verb" in
    status|diff|log|blame|show|ls-files|ls-tree|rev-parse|merge-base) return 0 ;;
    grep) case " $rest " in *" -O"*|*" --open-files-in-pager"*) return 1 ;; *) return 0 ;; esac ;;
    cat-file) case " $rest " in *" -p "*|*" -t "*|*" -s "*|*" -e "*) return 0 ;; *) return 1 ;; esac ;;
    branch)
      # List form only: a bare name would create a branch
      for w in $rest; do
        if [ "$val" = 1 ]; then val=0; continue; fi
        case "$w" in
          -a|-r|-v|-vv|--all|--remotes|--verbose|--show-current|--column|--no-column|--no-color|--color|--sort=*|--format=*|--contains=*|--no-contains=*|--merged=*|--no-merged=*|--points-at=*) ;;
          -l|--list) list=1 ;;
          --contains|--no-contains|--merged|--no-merged|--points-at|--sort|--format) val=1 ;;
          -*) return 1 ;;
          *) pos=1 ;;
        esac
      done
      [ "$pos" = 0 ] || [ "$list" = 1 ] ;;
    *) return 1 ;;
  esac
}

# filter_ok <cmd>: 0 for a filter that only reads stdin or files and writes stdout
filter_ok() {
  local w1 rest w
  read -r w1 rest <<< "$1"
  case "$w1" in
    head|tail|wc|grep|cut) return 0 ;;
    sort|uniq)
      for w in $rest; do case "$w" in -o|-o*|--output*) return 1 ;; -*) ;; *) return 1 ;; esac; done
      return 0 ;;
    *) return 1 ;;
  esac
}

# mask <cmd>: the command with shell metacharacters that sit inside quotes (or
# after a backslash) replaced by _, so "(a|b)" in a grep pattern is not taken
# for a pipe or a subshell. $ and ` stay inside double quotes (they expand
# there). An unterminated quote leaves a ( so the command is blocked.
mask() {
  printf '%s' "$1" | awk -v q="'" -v dq='"' -v bs='\\' 'BEGIN { RS = "\001" } {
    s = $0; o = ""; st = 0; n = length(s)
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (st == 0) {
        if (c == bs) { o = o "__"; i++; continue }
        if (c == q) { st = 1 } else if (c == dq) { st = 2 }
        o = o c; continue
      }
      if (st == 1) {
        if (c == q) { st = 0; o = o c; continue }
        o = o (index("|;&()<>$`", c) ? "_" : c); continue
      }
      if (c == bs) { d = substr(s, i + 1, 1); o = o "_" (index("|;&()<>", d) || d == dq || d == bs ? "_" : d); i++; continue }
      if (c == dq) { st = 0; o = o c; continue }
      o = o (index("|;&()<>", c) ? "_" : c)
    }
    if (st) o = o "("
    printf "%s", o
  }'
}

# read_chain <cmd>: 0 when every command joined by ; && || is a git read,
# optionally piped into filters. Called only once $ ` < > ( ) and newlines
# are ruled out.
read_chain() {
  local c seg part first
  c=$(printf '%s' "$1" | sed -e 's/&&/;/g' -e 's/||/;/g')
  case "$c" in *'&'*) return 1 ;; esac
  while IFS= read -r seg; do
    [ -n "${seg// /}" ] || return 1
    first=1
    while IFS= read -r part; do
      part="${part#"${part%%[! ]*}"}"
      [ -n "$part" ] || return 1
      if [ "$first" = 1 ]; then git_read "$part" || return 1; first=0
      else filter_ok "$part" || return 1; fi
    done <<< "$(printf '%s' "$seg" | tr '|' '\n')"
  done <<< "$(printf '%s' "$c" | tr ';' '\n')"
  return 0
}

# --- Agents --------------------------------------------------------------
if [ -n "$aid" ]; then
  case "$tool" in
    Bash)
      if gw=$(git_words "$cmd"); then
        case "${gw%% *}" in add|commit|push)
          printf '%s\n' "BLOCKED by orchestrator-guard: in Orchestrate mode the integrator and its agents do not write to git. Report what is ready in your artifact; the main session commits with the developer's confirmation." >&2
          exit 2 ;;
        esac
      fi
      ;;
    Write|Edit|MultiEdit|NotebookEdit)
      chain=$(chain_active "$sid") || exit 0
      printf '%s' "$aid" | grep -qE '^[A-Za-z0-9_-]+$' || exit 0
      f=$(printf '%s' "$payload" | jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' 2>/dev/null)
      [ -n "$f" ] || exit 0
      case "$f" in /*) ;; *) [ -n "$cwd" ] && f="${cwd%/}/$f" || exit 0 ;; esac
      case "$f" in "$chain"/*) exit 0 ;; esac
      dir="$chain/work/.edits"
      mkdir -p "$dir" 2>/dev/null || exit 0
      key=$(printf '%s' "$f" | cksum | tr ' ' '-')
      rec="$dir/$key"
      other=""
      if [ -f "$rec" ] && [ ! -L "$rec" ] && [ -n "$(find "$rec" -mmin -60 2>/dev/null)" ]; then
        other=$(head -n 1 "$rec" 2>/dev/null)
      fi
      [ -L "$rec" ] && rm -f "$rec"
      printf '%s\n' "$aid" > "$rec" 2>/dev/null
      if [ -n "$other" ] && [ "$other" != "$aid" ]; then
        jq -n --arg c "orchestrator-guard: another agent of this chain edited $(basename "$f") in the last hour. Read the file again right before this edit and keep its changes; mention the shared file in your report." \
          '{hookSpecificOutput:{hookEventName:"PreToolUse", additionalContext:$c}}'
      fi
      ;;
  esac
  exit 0
fi

# --- Main session --------------------------------------------------------
case "$tool" in
  SendMessage)
    # Continue an agent only for its own task: another plan row gets a new
    # integrator (clean context, its own actuals and plan row). The agent's
    # task comes from its actuals row (agent_id), written when it stopped.
    to=$(printf '%s' "$payload" | jq -r '.tool_input.to // ""' 2>/dev/null)
    tag=$(printf '%s' "$payload" | jq -r '.tool_input.message // ""' 2>/dev/null \
      | sed -nE '1,3s/.*\[sdlc:([a-z0-9-]+)\/(T[0-9]+)[a-z]? est=[^]]*\].*/\1 \2/p' | head -n 1)
    [ -n "$tag" ] && [ -n "$to" ] || exit 0
    slug="${tag% *}"; task="${tag#* }"
    chain=$(chain_dir "$cwd" "$slug" "$sid") || exit 0
    [ -f "$chain/actuals.jsonl" ] || exit 0
    had=$(jq -R -r --arg id "$to" 'fromjson? | select(type == "object" and .agent_id == $id) | .task' \
      "$chain/actuals.jsonl" 2>/dev/null | tail -n 1 | sed -E 's/[a-z]$//')
    [ -n "$had" ] || exit 0
    [ "$had" = "$task" ] && exit 0
    printf '%s\n' "BLOCKED by orchestrator-guard: that integrator ran $had; $task is another plan row. Launch a new integrator with the [sdlc:$slug/$task ...] tag and its brief: a fresh context costs less than re-reading this one, and $task gets its own actuals and plan row. SendMessage is for answering the same task (a needs-decision)." >&2
    exit 2
    ;;
  Read)
    f=$(printf '%s' "$payload" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
    lim=$(printf '%s' "$payload" | jq -r '.tool_input.limit // "" | tostring' 2>/dev/null)
    [ -n "$f" ] || exit 0
    case "$f" in /*) ;; *) [ -n "$cwd" ] && f="${cwd%/}/$f" || exit 0 ;; esac
    case "$f" in "$HOME"/.claude/*) exit 0 ;; esac
    # Screenshots and other images: the developer asks to see them
    case "$(printf '%s' "$f" | tr '[:upper:]' '[:lower:]')" in *.png|*.jpg|*.jpeg|*.gif|*.webp|*.bmp) exit 0 ;; esac
    case "$f" in
      */.sdlc/*/work/*-brief.md) exit 0 ;;
      */.sdlc/*/work/*|*/.sdlc/*/review/*) what="an integrator artifact or review output whole" ;;
      */.sdlc/*) exit 0 ;;
      *) what="code or docs outside .sdlc/ whole" ;;
    esac
    case "$lim" in ''|*[!0-9]*) ;; *) [ "$lim" -le 40 ] && exit 0 ;; esac
    printf '%s\n' "BLOCKED by orchestrator-guard: Orchestrate mode, the main session does not read $what.
Read with limit 40 (the frontmatter and summary, or one cited file:line with offset), or have the integrator summarize it: a follow-up T0 for the spec, or the task's artifact. Briefs, intent, spec, plan and context.md are read freely." >&2
    exit 2
    ;;
  Agent|Task)
    st_=$(printf '%s' "$payload" | jq -r '.tool_input.subagent_type // ""' 2>/dev/null)
    case "$st_" in
      integrator|scout) ;;
      *) printf '%s\n' "BLOCKED by orchestrator-guard: Orchestrate mode, the main session launches only the integrator (and scouts for a quick lookup), not '${st_:-general-purpose}'.
Give the task to the integrator: it launches implementer, verifier and reviewer as nested T<n>a, T<n>b and writes their findings to review/." >&2
        exit 2 ;;
    esac
    tag=$(printf '%s' "$payload" | jq -r '.tool_input.prompt // ""' 2>/dev/null \
      | sed -nE '1,3s/.*\[sdlc:([a-z0-9-]+)\/(T[0-9]+) est=[^]]*\].*/\1 \2/p' | head -n 1)
    [ -n "$tag" ] || exit 0
    slug="${tag% *}"; task="${tag#* }"
    [ "$task" = T0 ] && exit 0
    chain=$(chain_dir "$cwd" "$slug" "$sid") || exit 0
    if [ "$st_" = integrator ]; then
      txt=$(printf '%s' "$payload" | jq -r '.tool_input.prompt // ""' 2>/dev/null)
      bf=$(printf '%s' "$txt" | grep -oE 'work/T[0-9]+[a-z]?-brief\.md' | head -n 1)
      [ -n "$bf" ] && [ -f "$chain/$bf" ] && txt="$txt
$(head -c 200000 "$chain/$bf")"
      case "$txt" in *state-*.md*) ;; *)
        prior=$(printf '%s\n' "$txt" | grep -oE 'work/T[0-9]+[a-z]?(-[A-Za-z0-9_-]+)?\.md' | grep -vE -e '-brief\.md$' \
          | sed -E 's#^work/(T[0-9]+).*#\1#' | grep -vx "$task" | sort -u | tr '\n' ' ')
        set -- $prior
        if [ "$#" -ge 3 ]; then
          printf '%s\n' "BLOCKED by orchestrator-guard: $task cites $# prior artifacts ($*). A series of tasks shares one state file: have the previous integrator write .sdlc/$slug/work/state-<series>.md (<= 40 lines: switches, commands, starting figures, rules in force, open defects) and name it in the brief with a \`state:\` line instead of the artifacts." >&2
          exit 2
        fi ;;
      esac
    fi
    [ -f "$chain/plan.md" ] || exit 0
    st=$(grep -m 1 -E '^- \*\*Status\*\*:' "$chain/plan.md" 2>/dev/null)
    case "$st" in *APPROVED*|*approved*) exit 0 ;; esac
    case "$st" in *[Dd]raft*)
      printf '%s\n' "BLOCKED by orchestrator-guard: $task of $slug is a plan row and plan.md is still a draft. Ask the developer to approve the plan (set its Status) before delegating it to the integrator; only T0, the pre-plan inspection, runs before that." >&2
      exit 2 ;;
    esac
    exit 0
    ;;
  Write|Edit|MultiEdit|NotebookEdit)
    f=$(printf '%s' "$payload" | jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' 2>/dev/null)
    [ -n "$f" ] && [ -n "$cwd" ] || block "edit files"
    case "$f" in /*) ;; *) f="${cwd%/}/$f" ;; esac
    case "/$f/" in */../*|*/./*) block "edit files outside .sdlc/<slug>/" ;; esac
    # Physical path: the deepest existing directory resolved, the rest appended
    d=$(dirname "$f")
    while [ ! -d "$d" ]; do d=$(dirname "$d"); done
    pd=$(cd "$d" 2>/dev/null && pwd -P) || block "edit files outside .sdlc/<slug>/"
    tail="${f#"$d"}"
    pf="${pd%/}$tail"
    chain=$(printf '%s' "$pf" | sed -nE 's#^(.*/\.sdlc/[a-z0-9-]+)/.+$#\1#p')
    [ -n "$chain" ] || block "edit files outside .sdlc/<slug>/"
    case "$chain" in */.sdlc/*/.sdlc/*) block "edit files outside .sdlc/<slug>/" ;; esac
    root=$(sdlc_root "$cwd")
    if [ -n "$root" ] && [ "$chain" = "$root/.sdlc/$(basename "$chain")" ]; then
      chain_set "$sid" "$chain"; exit 0
    fi
    chain_ok "$chain" || block "edit files outside .sdlc/<slug>/ (another repo's chain must already hold intent, spec, plan or context.md)"
    chain_set "$sid" "$chain"
    exit 0
    ;;
  Bash)
    cmd=$(plain_main "$cmd")
    # A $ that closes a quoted regex ("\.png$") or stands alone expands nothing
    mcmd=$(mask "$cmd")
    bare=$(printf '%s' "$mcmd" | sed -E 's/\$(["'"'"' |]|$)/\1/g')
    case "$bare" in *[\`\$\>\<\(\)]*|*$'\n'*) block "run commands (only plain git and the orchestrate scripts)" ;; esac
    case "$mcmd" in
      *[\;\&\|]*)
        read_chain "$mcmd" && exit 0
        block "run commands (only read-only git, chained or piped into head, tail, wc, cut, sort, uniq or grep)" ;;
    esac
    read -r w1 w2 rest <<< "$cmd"
    if [ "$w1" = bash ]; then
      case "$w2" in
        "~/.claude/skills/sdlc/calibrate.sh"|"$HOME/.claude/skills/sdlc/calibrate.sh") exit 0 ;;
        "~/.claude/skills/orchestrate/clean.sh"|"$HOME/.claude/skills/orchestrate/clean.sh") exit 0 ;;
      esac
    fi
    gw=$(git_words "$cmd") || block "run commands, explore or run tests"
    verb="${gw%% *}"
    case "$verb" in
      status|diff|log|blame|show|ls-files|ls-tree|rev-parse|merge-base|cat-file|branch|grep)
        git_read "$cmd" && exit 0
        block "run git $verb in that form (read-only git only; git branch only lists)" ;;
      add|commit|push)
        case " ${gw#* } " in *" --no-verify"*|*" -n "*|*" --force"*|*" -f "*) block "skip git hooks or force a push" ;; esac
        # Always the developer's call, also for git -C forms no permission rule matches
        jq -n --arg r "Orchestrate mode: git $verb from the main session needs the developer's confirmation." \
          '{hookSpecificOutput:{hookEventName:"PreToolUse", permissionDecision:"ask", permissionDecisionReason:$r}}'
        exit 0 ;;
      checkout|switch)
        # Creating the task's branch is the developer's call, not a block
        case " ${gw#* } " in
          *" -b "*|*" -B "*|*" -c "*|*" -C "*|*" --create "*)
            jq -n --arg r "Orchestrate mode: creating a branch from the main session needs the developer's confirmation." \
              '{hookSpecificOutput:{hookEventName:"PreToolUse", permissionDecision:"ask", permissionDecisionReason:$r}}'
            exit 0 ;;
        esac
        block "run git $verb (only creating a branch, with -b or -c, and the developer confirms)" ;;
      *) block "run git $verb" ;;
    esac
    ;;
esac
exit 0
