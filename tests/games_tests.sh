#!/bin/bash

# omachine-games, with invented games and Hyprland replaced.
set -uo pipefail
games="$(realpath "$(dirname "$0")/../bin/omachine-games")"
tmp="$(mktemp -d)"
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "${tmp:?}"' EXIT
export STATE="$tmp" XDG_RUNTIME_DIR="$tmp" PATH="$tmp/bin:$PATH"
dir="$tmp/omachine-games"
mkdir -p "$tmp/bin" "$dir"
failed=0
expect() { [[ $2 == "$3" ]] || { echo "FAIL $1: $2"; failed=1; }; }

printf '#!/bin/bash\n%s\n' 'grep -oE "\)\.[a-z_]+\(.*" <<<"$2" >>"$STATE/log"; cat "$STATE/windows"' >"$tmp/bin/hyprctl"
chmod +x "$tmp/bin/hyprctl"
cp /usr/bin/sleep "$tmp/bin/omachine-run"
open_game() {
  "$tmp/bin/omachine-run" 60 & pid=$!
  jq -nc --arg id "$1" --arg key "$2" '{ id: $id, title: ($id + " \"x\""), key: $key }' >"$dir/$pid"
}
ids() { "$games" list | jq -r 'map(.id) | join(" ")'; }

expect "without games" "$("$games" list)" "[]"
open_game first 'group:app-omachine\x2drun-1.scope'; first=$pid
open_game second steam:7; second=$pid
echo "$second" >"$dir/current"
expect "the one shown goes first" "$(ids)" "second first"
expect "with their titles" "$("$games" list | jq -r '.[0].title')" 'second "x"'

echo 1 >"$STATE/windows"
"$games" show first || { echo "FAIL a game isn't shown"; failed=1; }
expect "it looks for its windows" "$(cat "$STATE/log")" ').show_game([[group:app-omachine\x2drun-1.scope]])'
expect "and it is the current one" "$(ids)" "first second"
echo 0 >"$STATE/windows"
"$games" show second && { echo "FAIL a game without windows is shown"; failed=1; }
"$games" show other && { echo "FAIL an unknown game is shown"; failed=1; }
expect "which changes nothing" "$(ids)" "first second"

: >"$STATE/log"
"$games" close second first
expect "it closes several" "$(cat "$STATE/log")" $').close_game([[steam:7]])\n).close_game([[group:app-omachine\\x2drun-1.scope]])'

: >"$STATE/log"
open_game evil 'steam:7]]) os.execute([[x'
"$games" show evil
expect "a key can't become code" "$(cat "$STATE/log")" ""
kill "$pid"

bash -c "exec -a 'reaper SteamLaunch AppId=7 --' bash -c 'sleep 60 & wait'" & reaper=$!
sleep 0.3
child="$(pgrep -P "$reaper")"
"$games" kill second
sleep 0.2
{ kill -0 "$reaper" || kill -0 "$child"; } 2>/dev/null && { echo "FAIL a game isn't forced to close"; failed=1; }
kill -0 "$first" "$second" || { echo "FAIL it closes something else"; failed=1; }

kill "$first" "$second"; wait "$first" "$second" 2>/dev/null
expect "those that ended aren't open" "$("$games" list)" "[]"
expect "and leave no files" "$(ls "$dir")" current
"$games" 2>/dev/null && { echo "FAIL it needs an action"; failed=1; }

((failed)) || echo "all good"
exit "$failed"
