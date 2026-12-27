#!/bin/bash

set -euo pipefail

project="$(cd "$(dirname "$(realpath "$0")")" && pwd)"
app="${HOME:?}/.local/share/omachine"
command="$HOME/.local/bin/omachine"
entry="$HOME/.local/share/applications/omachine.desktop"
icon="$HOME/.local/share/icons/hicolor/scalable/apps/omachine.svg"
service="$HOME/.local/bin/omachine-pad"
unit="$HOME/.config/systemd/user/omachine-pad.service"
log="${XDG_CACHE_HOME:-$HOME/.cache}/omachine/install.log"

build() {
  cmake -S "$1" -B "$1/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
  cmake --build "$1/build" --parallel --target omachine-library omachine-art omachine-pad omachine-stats omachine-sound
}

link() {
  mkdir -p "$(dirname "$command")" "$(dirname "$entry")" "$(dirname "$unit")" "$(dirname "$icon")"
  ln -sfn "$1/bin/omachine" "$command"
  ln -sfn "$1/share/omachine.desktop" "$entry"
  ln -sfn "$1/share/omachine.svg" "$icon"
  ln -sfn "$1/shell/bin/omachine-pad" "$service"
  install -m 644 "$1/share/omachine-pad.service" "$unit"
  systemctl --user daemon-reload
  systemctl --user enable omachine-pad.service
  systemctl --user restart omachine-pad.service
}

remove() {
  systemctl --user disable --now omachine-pad.service 2>/dev/null || true
  rm -f "$command" "$entry" "$icon" "$service" "$unit"
  [[ ! -e $app/.installed ]] || rm -rf "${app:?}"
  systemctl --user daemon-reload
  echo "Omachine uninstalled."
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
    echo "Omachine is already installed from $(readlink "$command")" >"$log"
    return 0
  fi
  if [[ -e $app && -z $current ]]; then
    echo "$app exists and is not an Omachine installation" >"$log"
    omarchy-notification-send -u critical "Omachine wasn't installed" "See $log"
    return 1
  fi

  omarchy-notification-send "Installing Omachine" "This takes a moment" || true
  # A subshell of its own: "set -e" is ignored in a function tested by "if".
  set +e
  (set -e; install_copy "$version") >"$log" 2>&1 9>&-
  local status=$?
  set -e
  if ((status == 0)); then
    omarchy-notification-send "Omachine is ready" "Open it with the Xbox button or from Super + Space" || true
  else
    omarchy-notification-send -u critical "Omachine wasn't installed" "See $log" || true
    return 1
  fi
}

main() {
  case "${1:-}" in
  "")
    build "$project"
    link "$project"
    echo "Done. Open Omachine with the Xbox button, from Super + Space, or with: omachine"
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
