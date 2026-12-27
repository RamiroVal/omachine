#!/bin/bash

set -uo pipefail
console="$(realpath "$(dirname "$0")/../bin/omalauncher-console")"
tmp="$(mktemp -d)"
export OMALAUNCHER_UNIT="omalauncher-console-test-$$" OMARCHY_PATH="$tmp/omarchy" OMALAUNCHER_PLAYERS="^sleep 9$$\$"
export PATH="$tmp/bin:$PATH"
trap 'systemctl --user stop "$OMALAUNCHER_UNIT" 2>/dev/null; pkill -f "quickshell -n -p $tmp"; pkill -f "^sleep 9$$\$"; rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$OMARCHY_PATH/shell"
failed=0

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
# Like Hyprland, outside the unit that asks for it, which systemd is about to clean up.
open_shell="systemd-run --user --quiet --collect $tmp/bin/quickshell -n -p $OMARCHY_PATH/shell >/dev/null 2>&1 </dev/null"
stub hyprctl "case \$1 in
dispatch) $open_shell ;;
eval) case \$2 in *'enter()') echo enter ;; *'leave()') echo leave ;; esac >>$tmp/hypr ;;
esac
true"
stub quickshell "case \$1 in
kill) pkill -f 'quickshell -n -p $OMARCHY_PATH/shell\$' ;;
-n) while :; do sleep 1; done ;;
esac"
stub omarchy-shell 'echo true'
stub omarchy-hyprland-session-locked "[[ -e $tmp/locked ]]"
stub omarchy-system-lock "touch $tmp/locked"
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

echo "   boolean true" >>"$tmp/bus"; shell_is on "before suspend"
touch "$tmp/locked"; sleep 1.5; shell_is on "suspended"
rm "$tmp/locked"; shell_is off "after unlock"

"$console" leave; shell_is on "on leave"
"$console" start; shell_is off "on entering again"
pkill -f "^sleep 9$$\$"; shell_is on "when the launcher dies"

player; "$console" start; shell_is off "once more"
systemctl --user kill --signal=KILL "$OMALAUNCHER_UNIT"; shell_is on "when the guard is killed"

touch "$tmp/locked"; "$console" start; sleep 1; shell_is on "stays on while locked"

got="$(uniq "$tmp/hypr" | tr '\n' ' ')"
[[ $got == "enter leave enter leave enter leave "* ]] || { echo "FAIL key bindings: $got"; failed=1; }

((failed)) || echo "all good"
exit "$failed"
