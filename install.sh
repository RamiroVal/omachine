#!/bin/bash

set -euo pipefail

project="$(cd "$(dirname "$(realpath "$0")")" && pwd)"
app="${HOME:?}/.local/share/omachine"
next="$app.next"
previous="$app.previous"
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

entries=(
  "$command:bin/omachine"
  "$entry:share/omachine.desktop"
  "$icon:share/omachine.svg"
  "$service:shell/bin/omachine-pad"
)

# Every version of share/omachine-pad.service ever published, by its SHA-256.
published_units=(
  6b4485eb10105e960166cafdfe843a9721b6df1f667f36ae8339e29151be09b0
)

# The unit is a copy, since systemd treats a linked one differently. It only counts as
# Omachine's while it is exactly as it was installed: an edited one is the user's.
owns_unit() {
  local root sum
  [[ -f $unit && ! -L $unit ]] || return 1
  for root in "$project" "$app" "$previous"; do
    if cmp -s "$unit" "$root/share/omachine-pad.service"; then return 0; fi
  done
  sum="$(sha256sum <"$unit")" || return 1
  [[ " ${published_units[*]} " == *" ${sum%% *} "* ]]
}

owns_link() {
  local target root
  [[ -L $1 ]] || return 1
  target="$(readlink "$1")"
  root="${target%"/$2"}"
  [[ $root != "$target" ]] || return 1
  [[ $root == "$app" ]] || grep -qsF '"id": "ramiroval.omachine"' "$root/manifest.json"
}

exists() { [[ -e $1 || -L $1 ]]; }

foreign() {
  local item path
  for item in "${entries[@]}"; do
    path="${item%:*}"
    if exists "$path" && ! owns_link "$path" "${item##*:}"; then echo "$path"; fi
  done
  if exists "$unit" && ! owns_unit; then echo "$unit"; fi
  for path in "$app" "$next" "$previous"; do
    if exists "$path" && [[ -L $path || ! -f $path/.installed ]]; then echo "$path"; fi
  done
}

check_foreign() {
  local found
  found="$(foreign)"
  [[ -n $found ]] || return 0
  printf "These files don't belong to Omachine, or were edited. Move them away and try again:\n%s\n" "$found" >&2
  return 1
}

link() {
  local item path
  check_foreign || return 1
  mkdir -p "$(dirname "$command")" "$(dirname "$entry")" "$(dirname "$unit")" "$(dirname "$icon")" || return 1
  for item in "${entries[@]}"; do
    path="${item%:*}"
    ln -sfT "$1/${item##*:}" "$path" || return 1
  done
  install -m 644 "$1/share/omachine-pad.service" "$unit" || return 1
  systemctl --user daemon-reload || return 1
  systemctl --user enable omachine-pad.service || return 1
  systemctl --user restart omachine-pad.service || return 1
  # Starting succeeds even when a condition isn't met or the program fails right after.
  sleep 1
  is_running
}

# Anything but a clear yes is a no.
is_running() {
  local state restarts
  state="$(systemctl --user show --property=ActiveState --value omachine-pad.service)" || state=unknown
  restarts="$(systemctl --user show --property=NRestarts --value omachine-pad.service)" || restarts=unknown
  [[ $state == active && $restarts == 0 ]] && return 0
  echo "omachine-pad.service isn't running (state: ${state:-unknown}, restarts: ${restarts:-unknown})" >&2
  return 1
}

unlink_entries() {
  local item path
  if owns_unit; then
    systemctl --user disable --now omachine-pad.service 2>/dev/null || true
    rm -f "$unit"
  fi
  for item in "${entries[@]}"; do
    path="${item%:*}"
    if owns_link "$path" "${item##*:}"; then rm -f "$path"; fi
  done
  systemctl --user daemon-reload || true
}

remove() {
  local path kept
  unlink_entries
  for path in "$app" "$next" "$previous"; do
    if [[ ! -L $path && -f $path/.installed ]]; then rm -rf "${path:?}"; fi
  done
  kept="$(foreign)"
  [[ -z $kept ]] || printf "Kept, since they don't belong to Omachine or were edited:\n%s\n" "$kept"
  echo "Omachine uninstalled."
}

# Omarchy reloads its plugins whenever a file changes in their folders, so the
# plugin is built from a copy kept outside. Its .installed file marks the folder as
# Omachine's, and holds the version only once everything works.
install_copy() {
  mkdir -p "$next"
  echo incomplete >"$next/.installed"
  git -C "$project" archive HEAD | tar -x -C "$next"
  build "$next"
  rm -rf "${next:?}/build"
  [[ ! -e $app ]] || mv "$app" "$previous"
  mv "$next" "$app"
  link "$app"
  echo "$1" >"$app/.installed"
  rm -rf "${previous:?}"
}

# Leaves the last version that worked, or nothing if there was none.
roll_back() {
  rm -rf "${next:?}"
  if [[ -e $previous ]]; then
    rm -rf "${app:?}"
    mv "$previous" "$app"
    link "$app" || true
  elif [[ -e $app && $(cat "$app/.installed") == incomplete ]]; then
    unlink_entries
    rm -rf "${app:?}"
  fi
}

# A new file every time, so that whatever is at that path is replaced and never written to.
start_log() {
  local new
  new="$(mktemp "$log.XXXXXX")" || return 1
  mv -fT "$new" "$log" || { rm -f "$new"; return 1; }
}

from_plugin() {
  local version status
  version="$(git -C "$project" rev-parse HEAD)"
  [[ $version != "$(cat "$app/.installed" 2>/dev/null)" ]] || return 0
  start_log
  if owns_link "$command" bin/omachine && [[ $(readlink "$command") != "$app/"* ]]; then
    echo "Omachine is already installed from $(readlink "$command")" >>"$log"
    return 0
  fi
  if ! check_foreign 2>>"$log"; then
    omarchy-notification-send -u critical "Omachine wasn't installed" "Some files are in the way. See $log" || true
    return 1
  fi

  omarchy-notification-send "Installing Omachine" "This takes a moment" || true
  # A subshell of its own: "set -e" is ignored in a function tested by "if".
  set +e
  (set -e; roll_back; install_copy "$version") >>"$log" 2>&1 9>&-
  status=$?
  ((status == 0)) || roll_back >>"$log" 2>&1 9>&-
  set -e
  if ((status == 0)); then
    omarchy-notification-send "Omachine is ready" "Open it with the Xbox button or from Super + Space" || true
  else
    omarchy-notification-send -u critical "Omachine wasn't installed" "See $log" || true
    return 1
  fi
}

main() {
  local folder
  folder="$(dirname "$log")"
  mkdir -p "$folder"
  # The folder itself is the lock, so there is no file to create or overwrite.
  exec 9<"$folder"
  flock 9
  case "${1:-}" in
  "")
    check_foreign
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
