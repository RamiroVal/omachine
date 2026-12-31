#!/bin/bash

# omachine-media and omachine-tools, with everything they call replaced.
set -uo pipefail
bin="$(realpath "$(dirname "$0")/../bin")"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
export STATE="$tmp" PATH="$tmp/bin:$PATH"
mkdir -p "$tmp/bin"
failed=0

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
check() { [[ $(cat "$STATE/log" 2>/dev/null) == "$2" ]] || { echo "FAIL $1: $(cat "$STATE/log" 2>/dev/null)"; failed=1; }; : >"$STATE/log"; }

# Two players: "idle" is stopped and has no title, "song" plays while $STATE/playing exists.
stub busctl 'case "$*" in
*" list "*) [[ -e $STATE/silent ]] || printf "%s\n" "org.freedesktop.Notifications 1" "org.mpris.MediaPlayer2.idle 2" "org.mpris.MediaPlayer2.song 3" ;;
*.song*PlaybackStatus) if [[ -e $STATE/playing ]]; then echo "{\"data\":\"Playing\"}"; else echo "{\"data\":\"Paused\"}"; fi ;;
*PlaybackStatus) echo "{\"data\":\"Stopped\"}" ;;
*.song*Metadata) echo "{\"data\":{\"xesam:title\":{\"type\":\"s\",\"data\":\"A Song\"}}}" ;;
*Metadata) echo "{\"data\":{}}" ;;
*Identity) echo "{\"data\":\"Idle Player\"}" ;;
*" call "*) echo "call ${3##*.} ${*: -1}" >>"$STATE/log" ;;
esac'
stub omarchy-osd 'echo "osd $*" >>"$STATE/log"'
stub sleep true

touch "$STATE/playing"
"$bin/omachine-media" next
check "it controls the player that is playing" $'call song Next\nosd -i media-next -m A Song'
"$bin/omachine-media" playPause
check "it shows what it is doing" $'call song PlayPause\nosd -i media-play -m A Song'
rm "$STATE/playing"
"$bin/omachine-media" previous
check "without a title it shows the player" $'call idle Previous\nosd -i media-previous -m Idle Player'
touch "$STATE/silent"
"$bin/omachine-media" next
check "without players it does nothing" ""
"$bin/omachine-media" explode && { echo "FAIL it accepts any word"; failed=1; }
check "nothing for an unknown word" ""

stub hyprctl 'echo "hyprctl $*" >>"$STATE/log"'
stub uwsm-app 'echo "uwsm-app $*" >>"$STATE/log"'
stub systemd-cat 'echo "$*" >>"$STATE/log"'
"$bin/omachine-tools" open "org.example.Notes.desktop"
check "it opens an app and expects its window" "hyprctl eval omachine.expect('org.example.Notes')
uwsm-app -a omachine-tool-org.example.Notes -- org.example.Notes.desktop"
"$bin/omachine-tools" open "a'); os.execute('x.desktop"
check "names can't become code" "hyprctl eval omachine.expect('a____os.execute__x')
uwsm-app -a omachine-tool-a____os.execute__x -- a'); os.execute('x.desktop"
cp -R "$bin" "$tmp/copy"
printf '#!/bin/bash\necho "console $*" >>"$STATE/log"\n' >"$tmp/copy/omachine-console"
stub pgrep '[[ -e $STATE/launcher ]]'
touch "$STATE/launcher"
"$tmp/copy/omachine-tools" open omachine.desktop
check "Omachine over its launcher only closes the tools" "console tools"
rm "$STATE/launcher"
"$tmp/copy/omachine-tools" open omachine.desktop
check "and over a game it opens the launcher" "console tools
uwsm-app -- $tmp/copy/omachine"
"$bin/omachine-tools" bar
check "it keeps what the panel prints" "-t omachine quickshell -n -p $bin/../shell/tools.qml"
"$bin/omachine-tools" 2>/dev/null && { echo "FAIL it needs an action"; failed=1; }

export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run"
mkdir -p "$HOME/.config/omachine" "$XDG_RUNTIME_DIR"
printf '#!/bin/bash\necho "osd $*" >>"$STATE/log"\n' >"$tmp/copy/console/omarchy-osd"
printf '#!/bin/bash\ncat "$STATE/open" 2>/dev/null || echo "[]"\n' >"$tmp/copy/omachine-games"
stub xdg-user-dir 'echo "$HOME/Imágenes"'
stub date 'n=$(($(cat "$STATE/clock" 2>/dev/null) + 1)); echo $n >"$STATE/clock"; echo "now-$((n / 2))"'
stub hyprctl 'if [[ $* == *activewindow* ]]; then cat "$STATE/window" 2>/dev/null || echo "{}"
else echo "[{\"name\":\"DP-1\",\"focused\":false},{\"name\":\"DP-2\",\"focused\":true}]"; fi'
stub grim '[[ ! -e $STATE/broken ]] || exit 1; echo "grim ${*:1:4}" >>"$STATE/log"; echo image >"${*: -1}"'
stub logger true
stub systemctl '[[ -e $STATE/console ]]'
shoot() { "$tmp/copy/omachine-screenshot" "$@"; }
saved() { (cd "$1" && find . -type f -printf '%P\n' | sort | paste -sd'|'); }
shoot
check "a screenshot of the screen in use" $'grim -l 1 -o DP-2\nosd -i screenshot -k osd.screenshot --place ~/Imágenes/Omachine --detail Omachine_now-0.png'
echo '[{"id":"1","title":"../A/B: \u001bNiño — ™"}]' >"$STATE/open"
shoot; shoot
[[ $(saved "$HOME/Imágenes/Omachine") == "A-B-Niño_now-1.png|A-B-Niño_now-2.png|Omachine_now-0.png" ]] \
  || { echo "FAIL the names: $(saved "$HOME/Imágenes/Omachine")"; failed=1; }
echo '{ "screenshots": "~/shots" }' >"$HOME/.config/omachine/config.json"
: >"$STATE/log"
shoot --from-pad
check "the pad takes none on the desktop" ""
touch "$STATE/console"; shoot --from-pad
[[ $(saved "$HOME/shots") == "A-B-Niño"* ]] || { echo "FAIL the chosen folder"; failed=1; }
: >"$STATE/log"; touch "$STATE/broken"
shoot && { echo "FAIL a screenshot that fails"; failed=1; }
check "says so" "osd -i screenshot -k osd.screenshotFailed"
rm "$STATE/broken"
echo '{ "stableId": "18a", "workspace": { "name": "omachine" } }' >"$STATE/window"; shoot
grep -q -- "^grim -l 1 -T 18a$" "$STATE/log" || { echo "FAIL only the game's window: $(cat "$STATE/log")"; failed=1; }
echo '{ "stableId": "18a", "workspace": { "name": "special:scratchpad" } }' >"$STATE/window"; : >"$STATE/log"; shoot
grep -q -- "-o DP-2" "$STATE/log" || { echo "FAIL a tool isn't the game"; failed=1; }
rm "$STATE/window"
flock "$XDG_RUNTIME_DIR/omachine-osd.lock" /usr/bin/sleep 0.5 &
/usr/bin/sleep 0.2; shoot
[[ $(cat "$XDG_RUNTIME_DIR/omachine-osd.json") == *hidden* ]] || { echo "FAIL the last notice stays in the picture"; failed=1; }
rm "$STATE/clock"; : >"$STATE/log"; shoot --from-tools
check "the tools close first" $'console tools\ngrim -l 1 -o DP-2\nosd -i screenshot -k osd.screenshot --place ~/shots --detail A-B-Niño_now-0.png'

stub quickshell '[[ -z ${LOOK_OUT:-} ]] || { echo "look $LOOK_INPUT" >>"$STATE/log"; echo x >"$LOOK_OUT"; }'
image="$tmp/image.png"
"$bin/look" "$image" nextTab right menu >/dev/null
check "it draws harmless actions" "look nextTab right menu"
for action in accept back close tools search "menu accept" "+accept"; do
  "$bin/look" "$image" "$action" >/dev/null 2>&1 && { echo "FAIL bin/look allows $action"; failed=1; }
done
"$bin/look" --tools "$image" right accept >/dev/null 2>&1 && { echo "FAIL bin/look --tools allows accept"; failed=1; }
check "nothing runs with the others" ""
"$bin/look" --allow-side-effects "$image" menu accept >/dev/null
check "unless it is asked to" "look menu accept"
"$bin/look" --tools "$image" search >/dev/null
check "the tools have their own" "look search"

((failed)) || echo "all good"
exit "$failed"
