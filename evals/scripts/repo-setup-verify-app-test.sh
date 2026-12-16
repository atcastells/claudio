#!/bin/bash
# check.sh: a repo with an app needs the verify-app skill, and evidence stays
# out of git. Exit 0 = every scenario behaved.
#   usage: repo-setup-verify-app-test.sh <path-to-check.sh>
set -uo pipefail
check="$1"
fails=0
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export WORKFLOW_HOME="$T/wf" CLAUDE_GLOBAL_MD="$T/none.md"

# expect <id> <repo> <text the output must hold>
expect() {
  local out
  out=$(bash "$check" "$2" 2>/dev/null)  # exits 1: these repos lack CLAUDE.md
  case "$out" in *"$3"*) ;; *) echo "  FAIL $1: no '$3'"; fails=$((fails+1)) ;; esac
}

for r in app skill half lib; do mkdir -p "$T/$r"; done
for r in app skill half; do printf '{"scripts":{"dev":"vite","test":"vitest"}}\n' > "$T/$r/package.json"; done
printf '{"scripts":{"test":"vitest"}}\n' > "$T/lib/package.json"
v=.claude/skills/verify-app
mkdir -p "$T/skill/$v" "$T/half/$v"
: > "$T/skill/$v/SKILL.md"; : > "$T/skill/$v/feature-map.md"; : > "$T/half/$v/SKILL.md"
printf '.env*\n.sdlc/*/evidence/\n' > "$T/skill/.gitignore"
printf '.env*\n' > "$T/app/.gitignore"

expect app-without-skill "$T/app" "WARN  app without $v"
expect app-with-skill "$T/skill" "PASS  $v: skill and feature map"
expect skill-without-map "$T/half" "WARN  $v has no feature-map.md"
expect no-app "$T/lib" "PASS  no app to start"
expect evidence-tracked "$T/app" "WARN  .gitignore does not ignore .sdlc/*/evidence/"
expect evidence-ignored "$T/skill" "PASS  .gitignore ignores .sdlc/*/evidence/"

[ "$fails" = 0 ] && echo "all passed"
exit "$fails"
