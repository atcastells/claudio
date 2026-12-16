#!/bin/bash
# trust-guard: PreToolUse. The trust level (key "trust" of .claude/workflow.json,
# 1 supervised when absent, 2 parallel) is changed only by the person typing
# /trust 1 or /trust 2 (hooks/mode.sh). Blocks (exit 2) an Edit, Write or
# MultiEdit of that file whose result has another effective trust, or is not
# valid JSON while mentioning "trust"; other keys pass. A Bash command that may
# write the file is blocked whatever it changes, since its result is not known
# before it runs: the agent uses Edit. Works from the payload alone (no
# CLAUDE_PROJECT_DIR). Known gaps: a link to the file under another name, and a
# script that builds the path.
payload=$(cat)
tool=$(printf '%s' "$payload" | jq -r '.tool_name // ""' 2>/dev/null)
block() { echo "trust-guard: $1" >&2; exit 2; }
ASK="Only the person changes the trust level, by typing /trust 1 or /trust 2: ask them, do not edit it yourself."

case "$tool" in
  Bash)
    cmd=$(printf '%s' "$payload" | jq -r '.tool_input.command // ""' 2>/dev/null)
    name='\.claude/(\.?/)*workflow\.json'
    # inside .claude, or after going there, the bare name is the same file
    case "$(printf '%s' "$payload" | jq -r '.cwd // ""' 2>/dev/null)" in */.claude|*/.claude/) name='workflow\.json' ;; esac
    printf '%s' "$cmd" | grep -qiE '(cd|pushd)[[:space:]]+[^;&|]*\.claude' && name='workflow\.json'
    printf '%s' "$cmd" | grep -qiE -e "$name" || exit 0
    . "$(dirname "$0")/lib/cmd.sh"
    cmd_may_write "$cmd" "$name" \
      && block "this command may write .claude/workflow.json. Change its other keys with Edit or Write. $ASK"
    ;;
  Edit|Write|MultiEdit)
    file=$(printf '%s' "$payload" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
    cwd=$(printf '%s' "$payload" | jq -r '.cwd // "."' 2>/dev/null)
    # the path as given or the real one: /./, .. or .claude being a link
    real="$file"
    dir=$(cd "$cwd" 2>/dev/null; cd "$(dirname "$file")" 2>/dev/null && pwd -P) && real="$dir/$(basename "$file")"
    printf '%s\n%s\n' "$file" "$real" | grep -qiE '(^|/)\.claude/workflow\.json$' || exit 0
    file="$real"
    cur=$(cat "$file" 2>/dev/null)
    # prints "block" or nothing; the replacement is literal, in jq
    verdict=$(printf '%s' "$payload" | jq -r --arg cur "$cur" '
      def eff: try (fromjson | if type == "object" then (.trust // 1) else 1 end) catch 1;
      def rep($e): if ($e.old_string // "") == "" then (if . == "" then $e.new_string // "" else . end)
        elif $e.replace_all == true then split($e.old_string) | join($e.new_string)
        else split($e.old_string) as $p
          | if ($p | length) < 2 then . else $p[0] + $e.new_string + ($p[1:] | join($e.old_string)) end
        end;
      .tool_input as $i
      | (if .tool_name == "Write" then $i.content // ""
         elif .tool_name == "Edit" then ($cur | rep($i))
         else reduce ($i.edits // [])[] as $e ($cur; rep($e)) end) as $new
      | ($new | try (fromjson | type == "object") catch false) as $ok
      | if $ok then (if ($new | eff) != ($cur | eff) then "block" else empty end)
        elif ($new | test("trust")) then "block" else empty end' 2>/dev/null)
    [ "$verdict" = block ] && block "$ASK"
    ;;
esac
exit 0
