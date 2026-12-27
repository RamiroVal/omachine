#!/bin/bash

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
failed=0
fail() { echo "FAIL $1"; failed=1; }

buttons='["A","B","LB","LT","Menu","RB","RT","View","X","Y"]'
for family in shell/gamepads/*.json; do
  jq -e . "$family" >/dev/null || { fail "$family is not valid JSON"; continue; }
  check() { jq -e --argjson buttons "$buttons" "$2" "$family" >/dev/null || fail "$family: $1"; }
  check "only name, ids, drivers, labels and colors" 'keys == ["colors","drivers","ids","labels","name"]'
  check "a name" '.name | type == "string" and . != ""'
  check "labels are the ten buttons, with a text each" '.labels | keys == $buttons and all(type == "string" and . != "")'
  check "colors are the theme's, on A, B, X or Y" '.colors | (keys - ["A","B","X","Y"] == [])
    and (map(.) - ["red","green","yellow","blue","magenta","cyan"] == [])'
  check "ids are a vendor, or vendor:product, in lowercase" '.ids | all(test("^[0-9a-f]{4}(:[0-9a-f]{4})?$"))'
  check "drivers are names" '.drivers | all(test("^[a-z0-9_-]+$"))'
done

repeated="$(jq -r '.ids[], .drivers[]' shell/gamepads/*.json | sort | uniq -d)"
[[ -z $repeated ]] || fail "in more than one family: $repeated"
jq -e '.ids == [] and .drivers == []' shell/gamepads/generic.json >/dev/null || fail "generic must not claim any gamepad"

files="$(basename -s .json -a shell/gamepads/*.json | sort)"
known="$(sed -n 's/.*property var known: //p' shell/Gamepad.qml | jq -r '.[]' | sort)"
[[ $files == "$known" ]] || fail "shell/gamepads and the list in Gamepad.qml differ: $(diff <(echo "$files") <(echo "$known"))"

used="$(grep -rhoE '"(A|B|X|Y|LB|RB|LT|RT|View|Menu)"' shell/*.qml | sort -u | wc -l)"
((used == 10)) || fail "the interface doesn't use the ten buttons"

((failed)) || echo "all good"
exit "$failed"
