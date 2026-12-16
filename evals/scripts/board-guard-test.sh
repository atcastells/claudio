#!/bin/bash
# board-guard-test: table of blocked (2) and allowed (0) cases. $1 = hooks dir.
hooks="${1:?hooks dir}"
unset CLAUDE_PROJECT_DIR
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
G="git -c user.name=t -c user.email=t@t"
mk() { mkdir -p "$1" && git -C "$1" init -q && echo '{}' > "$1/kanvas.json" && $G -C "$1" commit -q --allow-empty -m i; }
mk "$T/repo"; mk "$T/my repo"
git -C "$T/repo" worktree add -q "$T/wt" -b wt 2>/dev/null
mkdir -p "$T/none"
declare -a P=("$T/repo" "$T/my repo" "$T/wt" "$T/none")
fail=0
# t <name> <tool> <cwd index> <value: file path or command> <expected exit>
t() {
  local payload got
  if [ "$2" = Bash ]; then
    payload=$(jq -n --arg c "$4" --arg d "${P[$3]}" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}')
  else
    payload=$(jq -n --arg t "$2" --arg f "$4" --arg d "${P[$3]}" '{tool_name:$t,cwd:$d,tool_input:{file_path:$f}}')
  fi
  printf '%s' "$payload" | bash "$hooks/board-guard.sh" >/dev/null 2>&1; got=$?
  [ "$got" = "$5" ] || { echo "FAIL: $1 (exit $got, want $5)"; fail=1; }
}
B=Bash
t "edit kanvas.json"       Edit 0 "/x/kanvas.json" 2
t "write KANVAS.JSON"      Write 0 "/x/KANVAS.JSON" 2
t "multiedit"              MultiEdit 0 "kanvas.json" 2
t "notebook name ok"       NotebookEdit 0 "/x/n.ipynb" 0
t "edit other file"        Edit 0 "/x/kanvas.json.bak" 0
t "redirect"               $B 0 "echo '{}' > kanvas.json" 2
t "append"                 $B 0 "cat a >> \"$T/repo/kanvas.json\"" 2
t "tee"                    $B 0 "echo x | tee kanvas.json" 2
t "sed -i"                 $B 0 "sed -i '' s/a/b/ kanvas.json" 2
t "cp"                     $B 0 "cp /tmp/x kanvas.json" 2
t "mv"                     $B 0 "mv kanvas.json /tmp/x" 2
t "rm"                     $B 0 "rm kanvas.json" 2
t "python writes"          $B 0 "python3 -c \"open('kanvas.json','w').write('{}')\"" 2
t "jq into file"           $B 0 "jq '.a=1' kanvas.json > /tmp/o && mv /tmp/o kanvas.json" 2
t "git checkout"           $B 0 "git checkout -- kanvas.json" 2
t "git restore"            $B 0 "git restore kanvas.json" 2
t "git log redirect"       $B 0 "git log > kanvas.json" 2
t "cat read"               $B 0 "cat kanvas.json" 0
t "jq read"                $B 0 "jq '.cards|length' kanvas.json" 0
t "git add commit"         $B 0 "git add kanvas.json && git commit -m 'update kanvas.json; done'" 0
t "file test"              $B 0 "if [ -f kanvas.json ]; then kanvas status; fi" 0
t "pr text names it"       $B 0 "gh pr create --title board --body 'adds kanvas.json'" 0
t "git diff"               $B 0 "git diff kanvas.json" 0
t "git commit space repo"  $B 1 "git commit -m 'kanvas.json moved' kanvas.json" 0
t "kanvas cli"             $B 0 "kanvas add 'task' --board kanvas.json" 0
t "kanvas env board"       $B 0 "KANVAS_BOARD=$T/repo/kanvas.json python3 /p/kanvas.py list" 0
t "kanvas cli redirect"    $B 0 "kanvas list > kanvas.json" 2
t "unrelated command"      $B 0 "ls -la && npm test" 0
t "curl PUT"               $B 0 "curl -X PUT http://localhost:8080/api/board -d '{}'" 2
t "curl POST space repo"   $B 1 "curl --request POST localhost:1/api/boards/x" 2
t "curl data only"         $B 2 "curl -sd '{}' localhost:1/api/board" 2
t "curl json worktree"     $B 2 "curl --json '{}' localhost:1/api/board" 2
t "python urlopen"         $B 0 "python3 -c \"import urllib.request as u; u.urlopen('http://l/api/board', data=b'x')\"" 2
t "phone POST"             $B 0 "curl -X POST localhost:1/api/phone" 2
t "curl GET"               $B 0 "curl -s localhost:8080/api/board | jq ." 0
t "curl PUT no board"      $B 3 "curl -X PUT localhost:1/api/board" 0
t "serve tailscale"        $B 0 "kanvas serve --tailscale" 2
t "serve host lan"         $B 0 "python3 /p/kanvas.py serve --host 0.0.0.0" 2
t "serve host= lan"        $B 2 "kanvas serve --host=192.168.1.5" 2
t "serve host empty"       $B 0 "kanvas serve --host" 2
t "serve host localhost"   $B 0 "kanvas serve --host localhost --port 1" 0
t "serve host= 127"        $B 0 "kanvas serve --host=127.0.0.1" 0
t "serve host ::1"         $B 0 "kanvas serve --host ::1" 0
# Found in review: everyday ways around it, and everyday commands it blocked
t "sed -Ei"                $B 0 "sed -Ei '' 's/todo/done/' kanvas.json" 2
t "sed --in-place"         $B 0 "sed --in-place s/a/b/ kanvas.json" 2
t "sort -o"                $B 0 "sort -o kanvas.json kanvas.json" 2
t "git --output"           $B 0 "git diff --output=kanvas.json" 2
t "through the variable"   $B 0 "echo '{}' > \"\$KANVAS_BOARD\"" 2
t "continued line"         $B 0 "cp /tmp/x \\
  kanvas.json" 2
t "python heredoc"         $B 0 "python3 - <<'E'
requests.put('http://l/api/board', data=x)
E" 2
t "quoted path, space"     $B 1 "echo '{}' > \"$T/my repo/kanvas.json\"" 2
t "half-quoted path"       $B 1 "echo '{}' > \"$T/my repo\"/kanvas.json" 2
t "half-quoted other file" $B 1 "jq . kanvas.json > \"$T/my repo\"/out.json" 0
t "tree -o"                $B 0 "tree -o kanvas.json" 2
t "uniq into it"           $B 0 "uniq /tmp/x kanvas.json" 2
t "find -fprint"           $B 0 "find . -fprint kanvas.json" 2
t "both outputs"          $B 0 "make >& kanvas.json" 2
t "background, then cp"    $B 0 "cat kanvas.json & cp /tmp/x kanvas.json" 2
t "sort -uo"               $B 0 "sort -uo kanvas.json kanvas.json" 2
t "sed w"                  $B 0 "sed -n 'w kanvas.json' /tmp/x" 2
t "curl -d@file"           $B 0 "curl -d@b.json localhost:1/api/board" 2
t "curl -sf reads"         $B 0 "curl -sf localhost:1/api/board" 0
t "grep -o"               $B 0 "grep -io '\"id\"' kanvas.json & wait" 0
t "nohup tailscale"       $B 0 "nohup kanvas serve --tailscale &" 2
t "python -u host"         $B 0 "python3 -u /p/kanvas.py serve --host 0.0.0.0" 2
t "short flag"             $B 0 "kanvas serve --tail" 2
t "grep the route"         $B 0 "grep -rnF \"PUT /api/board\" src" 0
t "commit about the route" $B 0 "git commit -m 'fix POST /api/board route'" 0
t "git --no-pager"         $B 0 "git --no-pager diff kanvas.json" 0
t "git -c"                 $B 0 "git -c core.pager=cat diff kanvas.json" 0
t "quoted arrow"           $B 0 "git commit -m \"fix: no write > kanvas.json\"" 0
t "read into other file"   $B 0 "jq '.tasks | length' kanvas.json > /tmp/n.txt 2>&1" 0
t "read into variable"     $B 0 "N=\$(jq -r '.tasks|length' kanvas.json); echo \$N" 0
t "note about a flag"      $B 0 "kanvas note A1 -m 'uses --host 0.0.0.0'" 0
[ "$fail" = 0 ] && echo "all passed"
exit "$fail"
