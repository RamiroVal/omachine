#!/bin/bash

set -euo pipefail

project="$(cd "$(dirname "$0")" && pwd)"
command="$HOME/.local/bin/omalauncher"
entry="$HOME/.local/share/applications/omalauncher.desktop"
icon="$HOME/.local/share/icons/hicolor/scalable/apps/omalauncher.svg"
service="$HOME/.local/bin/omalauncher-pad"
unit="$HOME/.config/systemd/user/omalauncher-pad.service"

case "${1:-}" in
"") ;;
--remove)
  systemctl --user disable --now omalauncher-pad.service 2>/dev/null || true
  rm -f "$command" "$entry" "$icon" "$service" "$unit"
  systemctl --user daemon-reload
  echo "OmaLauncher uninstalled."
  exit 0
  ;;
*)
  echo "Usage: $0 [--remove]" >&2
  exit 1
  ;;
esac

cmake -S "$project" -B "$project/build" -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$project/build" --target omalauncher-library omalauncher-art omalauncher-pad omalauncher-stats omalauncher-sound

mkdir -p "$(dirname "$command")" "$(dirname "$entry")" "$(dirname "$unit")" "$(dirname "$icon")"
ln -sfn "$project/bin/omalauncher" "$command"
ln -sfn "$project/share/omalauncher.desktop" "$entry"
ln -sfn "$project/share/omalauncher.svg" "$icon"
ln -sfn "$project/shell/bin/omalauncher-pad" "$service"
install -m 644 "$project/share/omalauncher-pad.service" "$unit"

systemctl --user daemon-reload
systemctl --user enable omalauncher-pad.service
systemctl --user restart omalauncher-pad.service

echo "Done. Open OmaLauncher with the Xbox button, from Super + Space, or with: omalauncher"
if [[ -e $HOME/.config/omarchy/plugins/rami.game-mode ]]; then
  echo "The previous plugin is still installed; remove it with: omarchy plugin remove rami.game-mode"
fi
