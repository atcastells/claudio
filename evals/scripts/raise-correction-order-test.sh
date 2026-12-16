#!/bin/bash
# The layers of the raise-correction skill are there, strongest first.
#   usage: raise-correction-order-test.sh <path-to-SKILL.md>
got=$(sed -nE 's/^ *\| [1-5] \| \*\*([A-Za-z ]+)\*\*.*/\1/p' "$1" 2>/dev/null | tr '\n' '>')
want='Design>Static analysis>Test>Hook>Written rule>'
[ "$got" = "$want" ] || { echo "FAIL layers: got '$got', want '$want'"; exit 1; }
echo "all passed"
