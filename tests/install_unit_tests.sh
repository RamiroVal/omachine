#!/bin/bash

source "$(dirname "$0")/install_setup.sh"

# The program is missing here, and systemd would say so.
sed 's|^ExecStart=.*|ExecStart=/usr/bin/true|' "$source_dir/share/omachine-pad.service" >"$tmp/omachine-pad.service"
check "systemd understands the unit" '[[ -z $(systemd-analyze --user verify "$tmp/omachine-pad.service" 2>&1) ]]'
check "the unit is listed as published" 'grep -qF "$(sha256sum <"$source_dir/share/omachine-pad.service" | cut -d" " -f1)" "$source_dir/install.sh"'

run --plugin; old="$(version)"
echo "Environment=MINE=1" >>"$unit"; cp "$unit" "$tmp/edited"; git_in commit --allow-empty -m edited
run --plugin
check "an update keeps an edited unit" 'cmp -s "$unit" "$tmp/edited" && [[ $(version) == "$old" ]] && grep -q critical "$STATE/log" && ! grep -q systemctl "$STATE/log"'
run --remove
check "uninstalling keeps an edited unit" 'cmp -s "$unit" "$tmp/edited" && ! grep -q disable "$STATE/log" && [[ ! -e $app ]]'
rm "$unit"
check "and removes the rest" none_left

mkdir -p "$(dirname "$unit")"
cp "$source_dir/share/omachine-pad.service" "$unit"
echo "# newer" >>"$tmp/plugin/share/omachine-pad.service"; git_in commit -am newer
run --plugin
check "updates the unit of a published version" 'grep -q "# newer" "$unit" && [[ $(version) == "$(head_version)" ]]'
run --remove
check "leaves nothing at the end" none_left

((failed)) || echo "all good"
exit "$failed"
