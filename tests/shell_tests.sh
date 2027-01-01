#!/bin/bash

source "$(dirname "$0")/shell_sandbox.sh"
failed=0
printf '#!/bin/bash\necho "uwsm-app $*" >>"$STATE/log"\njq -r '\''"played " + .id + " " + (.closeStores | tostring)'\'' <<<"${OMACHINE_GAME:-}" >>"$STATE/log"\n' >"$tmp/stubs/uwsm-app"
printf '#!/bin/bash\necho "hyprctl $*" >>"$STATE/log"\n[[ $1 != repl ]] || printf "0x1\\topen\\tfern\\t\\n"\n' >"$tmp/stubs/hyprctl"

cp "$root/tests/shell_tests.qml" "$tmp/shell/"
timeout 40 quickshell -p "$tmp/shell/shell_tests.qml" >"$tmp/output" 2>&1
grep -E 'FAIL|[A-Za-z]+Error:|\.qml:[0-9]+.*(rror|annot|not defined)' "$tmp/output" && failed=1
grep -q 'finished' "$tmp/output" || { echo "FAIL it didn't finish"; tail -20 "$tmp/output"; failed=1; }

# What the interface opens outlives it.
for _ in {1..50}; do
  [[ $(grep -c '^played' "$STATE/log" 2>/dev/null) == 4 ]] && grep -q 'omachine-tools' "$STATE/log" && break
  sleep 0.1
done

check() { [[ $2 == "$3" ]] || { echo "FAIL $1: $2"; failed=1; }; }
check "plays the chosen games" "$(grep '^played' "$STATE/log" | sort | tr '\n' ' ')" "played epic-Sunflower true played gog-1 true played gog-1 true played steam-1001 true "
check "keeps the settings" "$(jq -c '[.closeStores, .downloadArt, .language, .size, .sources.steam, .versions, .updates, .skippedUpdate]' "$HOME/.config/omachine/config.json")" '[false,false,"es","large",false,{"thepaperfox":"steam-1001"},false,"9.9.9"]'
check "asks Steam for one game" "$(grep 'omachine-steam' "$STATE/log")" "omachine-steam queue 50 0"
check "remembers the last app" "$(jq -c . "$HOME/.config/omachine/tools.json")" '["parrot"]'
check "opens it" "$(grep 'omachine-tools' "$STATE/log")" "omachine-tools open parrot.desktop"

for text in '{ "language": "es", "recents": ' '[1]' '"es"'; do
  printf '%s' "$text" >"$HOME/.config/omachine/config.json"
  timeout 40 env SAVE_ONLY=1 quickshell -p "$tmp/shell/shell_tests.qml" >"$tmp/output" 2>&1
  check "keeps a copy of a damaged config" "$(cat "$HOME/.config/omachine/config.json.damaged")" "$text"
  check "and writes a good one" "$(jq -c .closeStores "$HOME/.config/omachine/config.json")" "false"
done
mv "$HOME/.config/omachine/config.json.damaged" "$tmp/kept"
timeout 40 env SAVE_ONLY=1 quickshell -p "$tmp/shell/shell_tests.qml" >"$tmp/output" 2>&1
[[ ! -e $HOME/.config/omachine/config.json.damaged ]] || { echo "FAIL it copies a good config"; failed=1; }

: >"$STATE/log"
timeout 40 env UPDATE_ONLY=1 quickshell -p "$tmp/shell/shell_tests.qml" >"$tmp/output" 2>&1
for _ in {1..50}; do grep -q '^uwsm-app' "$STATE/log" && break; sleep 0.1; done
check "updates once it is back on the desktop" "$(grep -E '^(omachine-console|uwsm-app)' "$STATE/log")" "omachine-console leave
uwsm-app -- omarchy-launch-floating-terminal-with-presentation omarchy plugin update ramiroval.omachine"

((failed)) || echo "all good"
exit "$failed"
