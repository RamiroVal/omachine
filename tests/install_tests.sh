#!/bin/bash

set -uo pipefail
source_dir="$(realpath "$(dirname "$0")/..")"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
export HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" STATE="$tmp/state" PATH="$tmp/bin:$PATH"
mkdir -p "$HOME" "$tmp/bin" "$STATE" "$tmp/plugin/share" "$tmp/plugin/bin"
app="$HOME/.local/share/omalauncher"
failed=0

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stub systemctl 'echo "systemctl $*" >>"$STATE/log"'
stub omarchy-notification-send 'echo "notify $*" >>"$STATE/log"'
stub cmake 'echo cmake >>"$STATE/log"; [[ ! -e $STATE/broken ]]'

check() { if ! eval "$2"; then echo "FAIL $1"; cat "$STATE/log"; failed=1; fi; }
git_in() { git -C "$tmp/plugin" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false "$@" >/dev/null 2>&1; }

cp "$source_dir/install.sh" "$tmp/plugin/"
cp "$source_dir"/share/* "$tmp/plugin/share/"
cp "$source_dir/bin/omalauncher" "$tmp/plugin/bin/"
git_in init; git_in add -A; git_in commit -m one
run() { : >"$STATE/log"; "$tmp/plugin/install.sh" "$@" >/dev/null 2>&1; }

touch "$STATE/broken"
run --plugin
check "a failed build is reported" 'grep -q "critical" "$STATE/log"'
check "a failed build installs nothing" '[[ ! -e $app && ! -L $HOME/.local/bin/omalauncher ]]'
rm "$STATE/broken"

run --plugin
check "installs" '[[ $(realpath "$HOME/.local/bin/omalauncher") == "$app/bin/omalauncher" ]] && grep -q "enable omalauncher-pad" "$STATE/log"'
check "writes nothing in the plugin" '[[ -z $(git -C "$tmp/plugin" status --porcelain --ignored) ]]'
run --plugin
check "does nothing when up to date" '[[ ! -s $STATE/log ]]'

git_in commit --allow-empty -m two
touch "$STATE/broken"; run --plugin; rm "$STATE/broken"
check "a failed update keeps the previous version" '[[ -x $app/bin/omalauncher ]] && grep -q critical "$STATE/log"'
run --plugin
check "updates" 'grep -q ready "$STATE/log" && [[ $(cat "$app/.installed") == $(git -C "$tmp/plugin" rev-parse HEAD) ]]'

: >"$STATE/log"; "$app/install.sh" --remove >/dev/null
check "uninstalls from its own copy" '[[ ! -e $app && ! -L $HOME/.local/bin/omalauncher && ! -e $HOME/.config/systemd/user/omalauncher-pad.service ]]'

run
check "installs from a checkout" '[[ $(readlink "$HOME/.local/bin/omalauncher") == "$tmp/plugin/bin/omalauncher" ]]'
run --plugin
check "leaves a checkout installation alone" '[[ ! -s $STATE/log && ! -e $app ]]'

((failed)) || echo "all good"
exit "$failed"
