#!/bin/bash

set -euo pipefail

project="$(cd "$(dirname "$(realpath "$0")")" && pwd)"
app="${HOME:?}/.local/share/omalauncher"
command="$HOME/.local/bin/omalauncher"
entry="$HOME/.local/share/applications/omalauncher.desktop"
icon="$HOME/.local/share/icons/hicolor/scalable/apps/omalauncher.svg"
service="$HOME/.local/bin/omalauncher-pad"
unit="$HOME/.config/systemd/user/omalauncher-pad.service"
log="${XDG_CACHE_HOME:-$HOME/.cache}/omalauncher/install.log"

build() {
  cmake -S "$1" -B "$1/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
  cmake --build "$1/build" --parallel --target omalauncher-library omalauncher-art omalauncher-pad omalauncher-stats omalauncher-sound
}

link() {
  mkdir -p "$(dirname "$command")" "$(dirname "$entry")" "$(dirname "$unit")" "$(dirname "$icon")"
  ln -sfn "$1/bin/omalauncher" "$command"
  ln -sfn "$1/share/omalauncher.desktop" "$entry"
  ln -sfn "$1/share/omalauncher.svg" "$icon"
  ln -sfn "$1/shell/bin/omalauncher-pad" "$service"
  install -m 644 "$1/share/omalauncher-pad.service" "$unit"
  systemctl --user daemon-reload
  systemctl --user enable omalauncher-pad.service
  systemctl --user restart omalauncher-pad.service
}

remove() {
  systemctl --user disable --now omalauncher-pad.service 2>/dev/null || true
  rm -f "$command" "$entry" "$icon" "$service" "$unit"
  [[ ! -e $app/.installed ]] || rm -rf "${app:?}"
  systemctl --user daemon-reload
  echo "OmaLauncher uninstalled."
}

# Omarchy reloads its plugins whenever a file changes in their folders, so the
# plugin is built from a copy kept outside.
install_copy() {
  local next="${app:?}.next" previous="${app:?}.previous"
  rm -rf "${next:?}" "${previous:?}"
  mkdir -p "$next"
  git -C "$project" archive HEAD | tar -x -C "$next"
  build "$next"
  rm -rf "${next:?}/build"
  echo "$1" >"$next/.installed"
  [[ ! -e $app ]] || mv "$app" "$previous"
  mv "$next" "$app"
  rm -rf "${previous:?}"
  link "$app"
}

from_plugin() {
  local version current
  mkdir -p "$(dirname "$log")"
  exec 9>"$log.lock"
  flock 9
  version="$(git -C "$project" rev-parse HEAD)"
  current="$(cat "$app/.installed" 2>/dev/null || true)"
  [[ $version != "$current" ]] || return 0
  if [[ -L $command && $(readlink "$command") != "$app/"* ]]; then
    echo "OmaLauncher is already installed from $(readlink "$command")" >"$log"
    return 0
  fi
  if [[ -e $app && -z $current ]]; then
    echo "$app exists and is not an OmaLauncher installation" >"$log"
    omarchy-notification-send -u critical "OmaLauncher wasn't installed" "See $log"
    return 1
  fi

  omarchy-notification-send "Installing OmaLauncher" "This takes a moment" || true
  # A subshell of its own: "set -e" is ignored in a function tested by "if".
  set +e
  (set -e; install_copy "$version") >"$log" 2>&1 9>&-
  local status=$?
  set -e
  if ((status == 0)); then
    omarchy-notification-send "OmaLauncher is ready" "Open it with the Xbox button or from Super + Space" || true
  else
    omarchy-notification-send -u critical "OmaLauncher wasn't installed" "See $log" || true
    return 1
  fi
}

main() {
  case "${1:-}" in
  "")
    build "$project"
    link "$project"
    echo "Done. Open OmaLauncher with the Xbox button, from Super + Space, or with: omalauncher"
    ;;
  --plugin) from_plugin ;;
  --remove) remove ;;
  *)
    echo "Usage: $0 [--remove]" >&2
    return 1
    ;;
  esac
}

main "$@"; exit
