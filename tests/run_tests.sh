#!/bin/bash

set -uo pipefail
run="$(realpath "$(dirname "$0")/../bin/omachine-run")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home/.local/share/Steam/steamapps/downloading/7"
export HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" STATE="$tmp/state" XDG_RUNTIME_DIR="$tmp" PATH="$tmp/bin:$PATH"
failed=0

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stub pgrep '[[ $1 == -u ]] || exit 1; shift 2; case "$*" in
  "-x steam") [[ -e $STATE/steam ]] ;;
  *"shell/shell"*) [[ -e $STATE/launcher ]] ;;
  "-xo heroic") pid=$(cat "$STATE/heroic" 2>/dev/null) && kill -0 "$pid" 2>/dev/null && echo "$pid" ;;
  *legendary*) [[ -e $STATE/busy ]] ;;
  *SteamLaunch*) n=$(cat "$STATE/playing" 2>/dev/null || echo 0); ((n > 0)) && echo $((n - 1)) >"$STATE/playing" && echo 999999 ;;
esac'
stub steam 'echo "steam $*" >>"$STATE/log"; [[ $1 == -shutdown ]] && rm -f "$STATE/steam"; true'
stub uwsm-app 'shift; echo "app $(basename "$1") ${*:2}" >>"$STATE/log"; case "$1" in steam|heroic) exec /usr/bin/sleep 30 ;; esac'
stub hyprctl '[[ $1 == eval ]] && { grep -oE "set_enabled\((true|false)\)" <<<"$2" >>"$STATE/hypr"; exit 0; }; echo "[]"'
stub waitpid '[[ -e $STATE/game.pid ]] && exec /usr/bin/waitpid "$@"; true'
stub quickshell 'echo "quickshell ${*: -2}" >>"$STATE/log"'
export OMACHINE_PROCS=/dev/null
stub sleep 'true'
stub logger 'true'
stub omarchy-notification-send 'echo "notify $*" >>"$STATE/log"'
stub thegame 'echo "game $*" >>"$STATE/log"; exit ${EXIT:-0}'

check() {
  OMACHINE_GAME="$2" timeout 5 "$run" >/dev/null 2>&1 || [[ $? != 124 ]] || echo "FAIL $1: timed out"
  local got want
  got="$(/usr/bin/sleep 0.2; sort "$STATE/log")" want="$(sort <<<"$3")"
  if [[ $got != "$want" ]]; then echo "FAIL $1"; diff <(echo "$want") <(echo "$got"); failed=1; fi
}
reset() { rm -rf "$STATE"; mkdir -p "$STATE"; : >"$STATE/log"; }
epic() { jq -nc --argjson close "$1" --argjson setup "${2:-[]}" --arg prefix "${3:-}" \
  '{id:"epic-A",title:"A",source:"epic",appId:"A",section:"1",closeStores:$close,prefix:$prefix,env:["EXIT='"${EXIT:-0}"'"],launch:["thegame","a b"],setup:$setup}'; }
back='app omachine --return 1:epic-A'

reset; touch "$XDG_RUNTIME_DIR/omachine-console-left"
check "stays on the desktop" "$(epic false)" "game a b"
rm "$XDG_RUNTIME_DIR/omachine-console-left"

reset; touch "$STATE/steam"
/usr/bin/sleep 60 & echo $! >"$STATE/heroic"
check "closes the stores" "$(epic true)" $'steam -shutdown\ngame a b\napp heroic --no-gui\napp steam -silent\n'"$back"
kill -0 "$(cat "$STATE/heroic")" 2>/dev/null && { /usr/bin/sleep 0.2; kill -0 "$(cat "$STATE/heroic")" 2>/dev/null && { echo "FAIL Heroic is still running"; failed=1; }; }

open_games="$XDG_RUNTIME_DIR/omachine-games"
[[ -z $(find "$open_games" -type f ! -name current) ]] || { echo "FAIL a game that ended still counts as open"; failed=1; }
cp /usr/bin/sleep "$tmp/bin/omachine-run"
"$tmp/bin/omachine-run" 60 & another=$!
other_game() { echo "{\"id\":\"other\",\"title\":\"O\",\"key\":\"$1\"}" >"$open_games/$another"; }

reset; touch "$STATE/steam"; other_game group:other
check "leaves the stores to the last game" "$(epic true)" $'steam -shutdown\ngame a b\n'"$back"
[[ $(cat "$open_games/stores") == steam ]] || { echo "FAIL the closed stores are forgotten"; failed=1; }

reset; other_game steam:9
stub thegame "echo \"game \$*\" >>\"\$STATE/log\"; echo $another >\"$open_games/current\""
check "ends quietly behind another game" "$(epic true)" "game a b"
reset; touch "$STATE/launcher"; other_game steam:9
check "but tells the launcher" "$(epic true)" $'game a b\n'"$back"
reset; touch "$STATE/steam"; other_game steam:9
echo steam >"$open_games/stores"
check "leaves alone a Steam that is open again" "$(epic false)" "game a b"
kill "$another"
reset
check "a game that is gone doesn't count" "$(epic true)" $'game a b\n'"$back"
stub thegame 'echo "game $*" >>"$STATE/log"; exit ${EXIT:-0}'

reset; touch "$STATE/steam"
stub sleep 'exec /usr/bin/sleep "$@"'
OMACHINE_GAME="$(epic true)" "$run" >/dev/null 2>&1
check "doesn't open the stores between two games" "$(epic true)" $'steam -shutdown\ngame a b\ngame a b\n'"$back"$'\n'"$back"
/usr/bin/sleep 4
[[ $(grep -c 'steam -silent' "$STATE/log") == 1 ]] || { echo "FAIL Steam doesn't come back after the last one: $(cat "$STATE/log")"; failed=1; }
stub sleep 'true'

reset; touch "$STATE/steam"
check "respects the setting" "$(epic false)" $'game a b\n'"$back"

reset; touch "$STATE/steam" "$STATE/busy"; touch "$HOME/.local/share/Steam/steamapps/downloading/7/part"
/usr/bin/sleep 60 & other=$!; echo $other >"$STATE/heroic"
check "keeps downloads going" "$(epic true)" $'game a b\n'"$back"
kill $other 2>/dev/null || { echo "FAIL closed a busy Heroic"; failed=1; }

reset
first='quickshell status status.firstTime'
check "sets up once" "$(epic true '[["thegame","setup 1"]]' "$tmp/prefix")" "$first"$'\ngame setup 1\ngame a b\n'"$back"
reset
check "but not twice" "$(epic true '[["thegame","setup 1"]]' "$tmp/prefix")" $'game a b\n'"$back"

reset
EXIT=3 check "reports a failure" "$(EXIT=3 epic true)" "game a b
$back closed"

reset
secret="hidden-$$"
stub thegame "echo \"\$SECRET \${OMACHINE_GAME:-clean} \$(pgrep_real -fc '^timeout.*$secret|^env.*$secret|omachine-run.*$secret')\" >>\"\$STATE/log\""
ln -s /usr/bin/pgrep "$tmp/bin/pgrep_real"
check "keeps the variables out of the arguments" \
  "$(epic true '[["thegame"]]' "$tmp/secret" | jq -c ".env=[\"SECRET=$secret\"]")" \
  "$first"$'\n'"$secret clean 0"$'\n'"$secret clean 0"$'\n'"$back"

reset
stub background '/usr/bin/setsid /usr/bin/sleep 1 >/dev/null 2>&1 & echo $! >"$STATE/game.pid"'
started=$EPOCHREALTIME
OMACHINE_PROCS="$STATE/game.pid" check "waits for a detached game" "$(epic true | jq -c '.launch=["background"]')" "$back"
((${EPOCHREALTIME/[.,]/} - ${started/[.,]/} > 900000)) || { echo "FAIL returned before it ended"; failed=1; }

steam_json='{"id":"steam-7","title":"S","source":"steam","appId":"7","section":"0","closeStores":true,"env":[],"setup":[],"launch":["steam","-applaunch","7"]}'
logs="$HOME/.local/share/Steam/logs"
mkdir -p "$logs"
echo '[x] GameAction [AppID 7, ActionID 9] : LaunchApp changed task to Completed with "" (from another day)' >"$logs/console_log.txt"
echo '[x] Still replaying 7 (94%, 16952/20603).' >"$logs/shader_log.txt"

steam_says() {
  local step
  { echo 'shift; echo "app $*" >>"$STATE/log"; [[ $1 == steam ]] || exit 0'
    for step in "$@"; do
      case "$step" in
      -) echo '/usr/bin/sleep 0.3' ;;
      game) echo 'echo 3 >"$STATE/playing"' ;;
      setup) echo 'echo 1 >"$STATE/playing"; /usr/bin/sleep 0.3; echo 0 >"$STATE/playing"' ;;
      *) echo "echo '[x] GameAction [AppID 7, ActionID 1] : LaunchApp $step \"\"' >>'$logs/console_log.txt'" ;;
      esac
    done
    echo 'exec /usr/bin/sleep 30'; } >"$tmp/steam_says"
  stub uwsm-app "$(cat "$tmp/steam_says")"
}
here="$(dirname "$run")"
home="app $here/omachine --return 0:steam-7"

reset
steam_says 'changed task to ProcessingInstallScript with' setup 'changed task to ProcessingShaderCache with' \
  'waiting for user response to ProcessingShaderCache' - game 'changed task to Completed with'
check "waits for the shaders" "$steam_json" "app steam -silent -applaunch 7
quickshell status status.preparing
quickshell status status.shadersAt 94
$home closed"
/usr/bin/sleep 0.3
[[ $(tr -d '\n' <"$STATE/hypr") == "set_enabled(true)set_enabled(false)" ]] || { echo "FAIL Steam window: $(cat "$STATE/hypr")"; failed=1; }

reset; touch "$STATE/steam"
steam_says 'changed task to SynchronizingCloud with' - 'failed with AppError_1'
check "returns when Steam fails" "$steam_json" "app steam -applaunch 7
quickshell status status.cloud
$home failed"

# Steam logs each request to open its window, which must not count as an answer.
asks() {
  stub uwsm-app "shift; echo \"app \$*\" >>\"\$STATE/log\"
if [[ \$1 == steam ]]; then
  echo '[x] GameAction [AppID 7, ActionID 1] : LaunchApp waiting for user response to ShowEula \"\"' >>'$logs/console_log.txt'
  exec /usr/bin/sleep 30
fi
echo '[x] ExecuteSteamURL: \"steam://open/main\"' >>'$logs/console_log.txt'
n=\$(grep -c open/main \"\$STATE/log\"); ((n < 3)) || exit 0
$1"
}
cp -R "$here" "$tmp/quick"
here="$tmp/quick"
sed 's/read -r -t 2 /read -r -t 0.1 /' "$run" >"$here/omachine-run"
run="$here/omachine-run" home="app $here/omachine --return 0:steam-7"
asked="app steam -applaunch 7
quickshell launcher hide
app $here/omachine-steam open steam://open/main"

reset; touch "$STATE/steam"
asks "/usr/bin/sleep 1; echo '[x] GameAction [AppID 7, ActionID 1] : LaunchApp failed with AppError_1' >>'$logs/console_log.txt'"
check "shows Steam once when it asks" "$steam_json" "$asked
$home failed"

reset; touch "$STATE/steam"
asks '/usr/bin/sleep 0.6; touch "$STATE/launcher"'
check "stops waiting once the launcher is open again" "$steam_json" "$asked"

reset; touch "$STATE/steam"
asks '/usr/bin/sleep 0.6; touch "$XDG_RUNTIME_DIR/omachine-console-left"'
check "stops waiting on the desktop" "$steam_json" "$asked"
rm -f "$XDG_RUNTIME_DIR/omachine-console-left"

reset; touch "$STATE/steam"
asks '/usr/bin/sleep 0.6; rm "$STATE/steam"'
check "returns when Steam is closed" "$steam_json" "$asked
$home failed"

[[ $(stat -c %a "$(find "$tmp" -name launch.log | head -1)") == 600 ]] || { echo "FAIL other users can read launch.log"; failed=1; }

reset
stub uwsm-app 'shift; echo "app $*" >>"$STATE/log"'
"$here/omachine-steam" queue 7 1 8 0
/usr/bin/sleep 0.1
[[ $(cat "$STATE/log") == "app steam -silent +app_install 7 1 +app_install 8 0" ]] || { echo "FAIL install: $(cat "$STATE/log")"; failed=1; }
[[ $(tr -d '\n' <"$STATE/hypr") == "set_enabled(true)set_enabled(false)" ]] || { echo "FAIL install window: $(cat "$STATE/hypr")"; failed=1; }
reset
marker="$XDG_RUNTIME_DIR/omachine-steam-stopped"
says() { echo "[x] AppID $1 state changed : $2" >>"$logs/content_log.txt"; }
is() { [[ $(cat "$STATE/log") == "$2" ]] || { echo "FAIL $1: $(cat "$STATE/log")"; failed=1; }; }
: >"$logs/content_log.txt"
touch "$STATE/steam"
"$here/omachine-steam" stop
/usr/bin/sleep 0.1
is "pauses everything" "app steam -silent +app_download_enable 0"
: >"$STATE/log"
says 7 "Fully Installed,"
"$here/omachine-steam" only 7 1 & only=$!
/usr/bin/sleep 0.4
says 7 "Update Required,Update Queued,Update Running,"
"$here/omachine-steam" only 8 0 & other=$!
/usr/bin/sleep 0.4
says 8 "Update Required,Update Queued,Update Running,"
says 7 "Update Required,Update Queued,"
says 8 "Fully Installed,"
/usr/bin/sleep 0.4
[[ $(cat "$marker") == 7 ]] || { echo "FAIL still wants 7: $(cat "$marker")"; failed=1; }
is "leaves the rest for later" $'app steam -silent +app_install 7 1\napp steam -silent +app_install 8 0'
says 7 "Fully Installed,"
timeout 8 tail --pid="$only" --pid="$other" -f /dev/null
/usr/bin/sleep 0.2
is "pauses again when they end" $'app steam -silent +app_install 7 1\napp steam -silent +app_install 8 0\napp steam -silent +app_download_enable 0'
[[ -e $marker ]] || { echo "FAIL forgot that it was paused"; failed=1; }

: >"$STATE/log"
"$here/omachine-steam" only 7 1 & only=$!
/usr/bin/sleep 0.4
"$here/omachine-steam" queue 7 1 9 0
timeout 8 tail --pid="$only" -f /dev/null
says 7 "Update Queued,"; says 7 "Fully Installed,"
/usr/bin/sleep 0.2
is "resumes everything" $'app steam -silent +app_install 7 1\napp steam -silent +app_install 7 1 +app_install 9 0'
[[ ! -e $marker ]] || { echo "FAIL still paused"; failed=1; }
reset
"$here/omachine-steam" remove 7
/usr/bin/sleep 0.1
[[ $(cat "$STATE/log") == "app steam -silent +app_uninstall 7" ]] || { echo "FAIL uninstall: $(cat "$STATE/log")"; failed=1; }
reset
"$here/omachine-steam" compat 7 GE-Proton10-1
/usr/bin/sleep 0.1
[[ $(cat "$STATE/log") == "app steam -silent +app_change_compat_tool 7 GE-Proton10-1  250" ]] || { echo "FAIL compatibility: $(cat "$STATE/log")"; failed=1; }
reset
"$here/omachine-steam" compat 7 '+quit' && { echo "FAIL runs any command"; failed=1; }
"$here/omachine-steam" compat 'x' proton_11 && { echo "FAIL changes anything"; failed=1; }
"$here/omachine-steam" remove '7 +quit' && { echo "FAIL uninstalls anything"; failed=1; }
"$here/omachine-steam" queue '7; true' 1 && { echo "FAIL installs anything"; failed=1; }
[[ -s $STATE/log ]] && { echo "FAIL ran: $(cat "$STATE/log")"; failed=1; }

((failed)) || echo "all good"
exit "$failed"
