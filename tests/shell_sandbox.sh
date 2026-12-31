#!/bin/bash

# Sourced by what runs the interface: a copy with invented games, where every program that
# could act on the real session only leaves a note.
set -uo pipefail
root="$(realpath "$(dirname "${BASH_SOURCE[0]}")/..")"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
export HOME="$tmp/home" STATE="$tmp/state" XDG_RUNTIME_DIR="$tmp/run" XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/home/.config"
export OMACHINE_HEROIC_BIN="$HOME/heroic-bin" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" XDG_DATA_DIRS="$HOME/apps" PATH="$tmp/stubs:/usr/bin"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$tmp/none" DBUS_SYSTEM_BUS_ADDRESS="unix:path=$tmp/none" QT_QPA_PLATFORM=offscreen LC_ALL=C.UTF-8
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE OMACHINE_RETURN OMARCHY_LANGUAGE_FILE
mkdir -p "$HOME" "$STATE" "$tmp/bin" "$tmp/stubs"
mkdir -m 700 "$XDG_RUNTIME_DIR"
"$root/tests/demo_home.sh" "$HOME" || exit 1
cp -R "$root/shell" "$tmp/shell"

note() { printf '#!/bin/bash\necho "%s $*" >>"$STATE/log"\n' "$(basename "$1")" >"$1"; chmod +x "$1"; }
for program in "$root"/bin/omachine*; do note "$tmp/bin/$(basename "$program")"; done
for command in uwsm-app hyprctl systemctl xdg-open omarchy-system omarchy-brightness-display omarchy-audio-output-switch; do
  note "$tmp/stubs/$command"
done
note "$tmp/shell/bin/omachine-art"
printf '#!/bin/bash\nexec cat >/dev/null\n' >"$tmp/shell/bin/omachine-sound"
printf '#!/bin/bash\necho '\''{"cpu":48,"gpu":41,"ram":35}'\''\nexec sleep 60\n' >"$tmp/shell/bin/omachine-stats"
