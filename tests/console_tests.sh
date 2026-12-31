#!/bin/bash

set -uo pipefail
systemctl --user show-environment >/dev/null 2>&1 || { echo "FAIL it needs systemd's user session"; exit 1; }
console="$(realpath "$(dirname "$0")/../bin/omachine-console")"
tmp="$(mktemp -d)"
export OMACHINE_UNIT="omachine-console-test-$$" OMARCHY_PATH="$tmp/omarchy" OMACHINE_PLAYERS="^sleep 9$$\$"
export PATH="$tmp/bin:$PATH"
trap 'systemctl --user stop "$OMACHINE_UNIT" 2>/dev/null; pkill -f "quickshell -n -p $tmp"; pkill -f "^sleep 9$$\$"; rm -rf "$tmp" "$XDG_RUNTIME_DIR/$OMACHINE_UNIT"-*' EXIT
mkdir -p "$tmp/bin" "$OMARCHY_PATH/shell"
failed=0

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
# Like Hyprland, outside the unit that asks for it, which systemd is about to clean up.
open_shell="systemd-run --user --quiet --collect $tmp/bin/quickshell -n -p $OMARCHY_PATH/shell >/dev/null 2>&1 </dev/null"
stub hyprctl "case \$1 in
dispatch) $open_shell ;;
eval) case \$2 in *'enter()') echo enter ;; *'leave()') echo leave ;; *'tools()') echo tools >>$tmp/tools ;; esac >>$tmp/hypr
[[ -e $tmp/broken ]] && echo 'error: broken' || echo ok ;;
esac
true"
stub quickshell "case \$1 in
ipc) echo \"\${*: -2}\" >>$tmp/told ;;
kill) pkill -f 'quickshell -n -p $OMARCHY_PATH/shell\$' ;;
-n) while :; do sleep 1; done ;;
esac"
stub omarchy-shell 'echo true'
stub omarchy-hyprland-session-locked "[[ -e $tmp/locked ]]"
stub omarchy-system-lock "touch $tmp/locked"
stub logger "echo \"\${*:4}\" >>$tmp/log"
stub dbus-monitor "tail -n 0 -F $tmp/bus 2>/dev/null"

shell_is() {
  local want="$1" i got
  for ((i = 0; i < 60; i++)); do
    pgrep -f "quickshell -n -p $OMARCHY_PATH/shell\$" >/dev/null && got=on || got=off
    [[ $got == "$want" ]] && return
    sleep 0.1
  done
  echo "FAIL $2: the shell is $got"; failed=1
}
players="$(sed -n 's/^players="${OMACHINE_PLAYERS:-\(.*\)}"$/\1/p' "$console")"
for line in "/bin/bash /x/bin/omachine-run" "/bin/bash /x/bin/omachine" "quickshell -n -p /x/bin/../shell/shell.qml"; do
  [[ -n $players && $line =~ $players ]] || { echo "FAIL not taken as a player: $line"; failed=1; }
done
player() { setsid sleep "9$$" >/dev/null 2>&1 </dev/null & }

touch "$tmp/bus"
"$tmp/bin/hyprctl" dispatch; player
shell_is on "at first"
"$console" start; shell_is off "on enter"
"$console" start; shell_is off "entering twice"

pkill -f "^sleep 9$$\$"; sleep 1; player; sleep 3
shell_is off "between game and launcher"

"$console" lock & sleep 1.5
shell_is on "on lock"
rm "$tmp/locked"; shell_is off "on unlock"; wait $!

stub omarchy-system-lock true
OMACHINE_LOCK_TRIES=5 "$console" lock; shell_is off "when it can't lock"
grep -q "lockFailed" "$tmp/told" || { echo "FAIL a failed lock is not reported"; failed=1; }

echo "   boolean true" >>"$tmp/bus"; shell_is on "before suspend"
touch "$tmp/locked"; sleep 1.5; shell_is on "suspended"
rm "$tmp/locked"; shell_is off "after unlock"

"$console" tools
[[ -e $tmp/tools ]] || { echo "FAIL the tools don't open"; failed=1; }
touch "$tmp/broken"; "$console" tools; rm "$tmp/broken"
grep -q "tools failed: error: broken" "$tmp/log" || { echo "FAIL errors aren't logged: $(cat "$tmp/log")"; failed=1; }

"$console" leave; shell_is on "on leave"
"$console" tools
grep -q "outside console mode" "$tmp/log" || { echo "FAIL tools outside console mode"; failed=1; }
"$console" start; shell_is off "on entering again"
pkill -f "^sleep 9$$\$"; shell_is on "when the launcher dies"

player; "$console" start; shell_is off "once more"
systemctl --user kill --signal=KILL "$OMACHINE_UNIT"; shell_is on "when the guard is killed"

touch "$tmp/locked"; "$console" start; sleep 1; shell_is on "stays on while locked"
rm "$tmp/locked"

# As with Waybar or any other shell in place of Omarchy's.
stays_off() { sleep 1.5; shell_is off "$1"; }
sleep 1; "$tmp/bin/quickshell" kill; shell_is off "with another shell"
"$console" start; "$console" leave; stays_off "on leave with another shell"
"$console" start; sleep 0.5; pkill -f "^sleep 9$$\$"; sleep 4; stays_off "when the launcher dies with another shell"
player; "$console" start; sleep 0.5
echo "   boolean true" >>"$tmp/bus"; stays_off "before suspend with another shell"
stub omarchy-system-lock "touch $tmp/locked"
"$console" lock & sleep 1.5
shell_is on "on lock with another shell"
rm "$tmp/locked"; wait $!; stays_off "on unlock with another shell"
"$console" leave
"$tmp/bin/hyprctl" dispatch; shell_is on "back to Omarchy's"
"$console" start; shell_is off "on enter with Omarchy's again"
"$console" leave; shell_is on "on leave with Omarchy's again"

got="$(uniq "$tmp/hypr" | tr '\n' ' ')"
[[ $got == "enter leave enter leave enter leave "* ]] || { echo "FAIL key bindings: $got"; failed=1; }

((failed)) || echo "all good"
exit "$failed"
