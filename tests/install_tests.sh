#!/bin/bash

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
*is-active*) if [[ -e $STATE/crashing ]]; then echo activating; exit 3; else echo active; fi ;;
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

touch "$STATE/broken"
run --plugin
check "a failed build is reported" 'grep -q "critical" "$STATE/log"'
check "a failed build installs nothing" '[[ ! -e $app && ! -L $HOME/.local/bin/omachine ]]'
rm "$STATE/broken"

run --plugin
check "installs" '[[ $(realpath "$HOME/.local/bin/omachine") == "$app/bin/omachine" ]] && grep -q "enable omachine-pad" "$STATE/log"'
check "writes nothing in the plugin" '[[ -z $(git -C "$tmp/plugin" status --porcelain --ignored) ]]'
run --plugin
check "does nothing when up to date" '[[ ! -s $STATE/log ]]'

git_in commit --allow-empty -m two
touch "$STATE/broken"; run --plugin; rm "$STATE/broken"
check "a failed update keeps the previous version" '[[ -x $app/bin/omachine ]] && grep -q critical "$STATE/log"'
run --plugin
check "updates" 'grep -q ready "$STATE/log" && [[ $(cat "$app/.installed") == $(git -C "$tmp/plugin" rev-parse HEAD) ]]'

: >"$STATE/log"; "$app/install.sh" --remove >/dev/null
check "uninstalls from its own copy" '[[ ! -e $app && ! -L $HOME/.local/bin/omachine && ! -e $HOME/.config/systemd/user/omachine-pad.service ]]'

run
check "installs from a checkout" '[[ $(readlink "$HOME/.local/bin/omachine") == "$tmp/plugin/bin/omachine" ]]'
run --plugin
check "leaves a checkout installation alone" '[[ ! -s $STATE/log && ! -e $app ]]'

"$tmp/plugin/install.sh" --remove >/dev/null

version() { cat "$app/.installed" 2>/dev/null; }
head_version() { git -C "$tmp/plugin" rev-parse HEAD; }
unit="$HOME/.config/systemd/user/omachine-pad.service"
paths=("$HOME/.local/bin/omachine" "$HOME/.local/bin/omachine-pad" "$HOME/.local/share/applications/omachine.desktop"
  "$HOME/.local/share/icons/hicolor/scalable/apps/omachine.svg" "$unit")
none_left() { local path; for path in "${paths[@]}" "$app" "$app.next" "$app.previous"; do [[ ! -e $path && ! -L $path ]] || return 1; done; }
check "uninstalls a checkout" none_left

for path in "${paths[@]}" "$app" "$app.next" "$app.previous"; do
  for kind in file link; do
    mkdir -p "$(dirname "$path")"
    if [[ $kind == file ]]; then echo mine >"$path"; else echo mine >"$tmp/mine"; ln -s "$tmp/mine" "$path"; fi
    run --plugin
    check "refuses to replace a foreign $kind: $path" '[[ $(cat "$path") == mine ]] && grep -q critical "$STATE/log" && ! grep -qE "cmake|systemctl" "$STATE/log"'
    check "names the foreign $kind: $path" 'grep -qxF "$path" "$XDG_CACHE_HOME/omachine/install.log"'
    run
    check "a checkout refuses too: $path" '[[ $(cat "$path") == mine ]] && ! grep -qE "cmake|systemctl" "$STATE/log"'
    run --remove
    check "uninstalling keeps a foreign $kind: $path" '[[ $(cat "$path") == mine ]] && ! grep -q "disable" "$STATE/log"'
    rm "$path"
    check "nothing else was left: $path" none_left
  done
done

run --plugin
rm "${paths[2]}"; echo mine >"${paths[2]}"
run --remove
check "uninstalls around a replaced file" '[[ $(cat "${paths[2]}") == mine ]] && rm "${paths[2]}" && none_left'

for problem in refused crashing; do
  touch "$STATE/$problem"; run --plugin
  check "a first installation whose service is $problem leaves nothing" 'none_left && grep -q critical "$STATE/log"'
  rm "$STATE/$problem"; run --plugin
  check "and is tried again" '[[ $(version) == "$(head_version)" ]]'

  old="$(version)"; echo "# $problem" >>"$tmp/plugin/share/omachine-pad.service"; git_in commit -am "$problem"
  touch "$STATE/$problem"; run --plugin
  check "an update whose service is $problem is undone" '[[ $(version) == "$old" && ! -e $app.previous && ! -e $app.next ]] && cmp -s "$unit" "$app/share/omachine-pad.service" && ! grep -q "# $problem" "$unit" && grep -q critical "$STATE/log"'
  rm "$STATE/$problem"; run --plugin
  check "and is tried again" '[[ $(version) == "$(head_version)" ]] && grep -q "# $problem" "$unit"'
  run --remove
done

run --plugin; old="$(version)"; git_in commit --allow-empty -m interrupted
mv "$app" "$app.previous"; mkdir "$app"; echo incomplete >"$app/.installed"
touch "$STATE/broken"; run --plugin; rm "$STATE/broken"
check "an interrupted update goes back to the version that worked" '[[ $(version) == "$old" && -x $app/bin/omachine && ! -e $app.previous ]]'
run --plugin
check "and is finished later" '[[ $(version) == "$(head_version)" ]]'
run --remove
check "leaves nothing at the end" none_left

((failed)) || echo "all good"
exit "$failed"
