#!/bin/bash

# Sourced by the tests of install.sh: a plugin repository and a home of their own.
set -uo pipefail
source_dir="$(realpath "$(dirname "$0")/..")"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
export HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" STATE="$tmp/state" PATH="$tmp/bin:$PATH"
mkdir -p "$HOME" "$tmp/bin" "$STATE" "$tmp/plugin/share" "$tmp/plugin/bin"
app="$HOME/.local/share/omachine"
failed=0

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stub systemctl 'echo "systemctl $*" >>"$STATE/log"
case $* in
*restart*) [[ ! -e $STATE/refused ]] ;;
*ActiveState*)
  [[ ! -e $STATE/unreachable ]] || exit 1
  if [[ -e $STATE/crashing ]]; then echo activating; elif [[ -e $STATE/inactive ]]; then echo inactive
  elif [[ -e $STATE/unknown ]]; then echo; else echo active; fi ;;
*NRestarts*) if [[ -e $STATE/looping ]]; then echo 3; else echo 0; fi ;;
esac'
stub sleep :
stub omarchy-notification-send 'echo "notify $*" >>"$STATE/log"'
stub cmake 'echo cmake >>"$STATE/log"; [[ ! -e $STATE/broken ]]'

check() { if ! eval "$2"; then echo "FAIL $1"; cat "$STATE/log"; failed=1; fi; }
git_in() { git -C "$tmp/plugin" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false "$@" >/dev/null 2>&1; }

cp "$source_dir/install.sh" "$source_dir/manifest.json" "$tmp/plugin/"
cp "$source_dir"/share/* "$tmp/plugin/share/"
cp "$source_dir/bin/omachine" "$tmp/plugin/bin/"
git_in init; git_in add -A; git_in commit -m one
run() { : >"$STATE/log"; "$tmp/plugin/install.sh" "$@" >/dev/null 2>&1; }

version() { cat "$app/.installed" 2>/dev/null; }
head_version() { git -C "$tmp/plugin" rev-parse HEAD; }
unit="$HOME/.config/systemd/user/omachine-pad.service"
paths=("$HOME/.local/bin/omachine" "$HOME/.local/bin/omachine-pad" "$HOME/.local/share/applications/omachine.desktop"
  "$HOME/.local/share/icons/hicolor/scalable/apps/omachine.svg" "$unit")
none_left() { local path; for path in "${paths[@]}" "$app" "$app.next" "$app.previous"; do [[ ! -e $path && ! -L $path ]] || return 1; done; }
