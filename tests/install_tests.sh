#!/bin/bash

source "$(dirname "$0")/install_setup.sh"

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
