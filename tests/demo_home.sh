#!/bin/bash

# Fills a home folder with invented games, in the format of Steam's and Heroic's own files.
set -euo pipefail

home="${1:?usage: demo_home.sh <empty folder>}"
source_dir="$(dirname "$(realpath "$0")")"
steam="$home/.local/share/Steam/steamapps"
heroic="$home/.config/heroic"
mkdir -p "$steam/common" "$heroic" "$home/.config/omachine" "$home/heroic-bin"

# Id, state, last played, minutes, size and title. State 2 isn't installed yet.
apps=""
while read -r id state played minutes size title; do
  mkdir -p "$steam/common/$title"
  printf '"AppState"\n{\n\t"appid"\t\t"%s"\n\t"name"\t\t"%s"\n\t"StateFlags"\t\t"%s"\n\t"installdir"\t\t"%s"\n\t"LastPlayed"\t\t"0"\n\t"SizeOnDisk"\t\t"%s"\n}\n' \
    "$id" "$title" "$state" "$title" "$size" >"$steam/appmanifest_$id.acf"
  apps+="\"$id\" { \"LastPlayed\" \"$played\" \"Playtime\" \"$minutes\" }"$'\n'
done <<'APPS'
1001 4 1767700000 610 2147483648 The Paper Fox
1002 4 1767600000 75 1073741824 Ábaco
1003 4 0 0 536870912 7 Lanterns
1004 4 0 0 104857600 Proton Demo
1005 2 0 0 0 Half Downloaded
1006 4 1767000000 30 3221225472 Cloud Bakery
1007 4 1766900000 45 3221225472 Copper Tide
1008 4 1766800000 90 3221225472 Glass Harvest
1009 4 1766700000 12 3221225472 Moth & Moon
1010 4 1766600000 340 3221225472 Quiet Peaks
1011 4 1766500000 5 3221225472 Rook's Garden
1012 4 1766400000 61 3221225472 Salt Railway
1013 4 1766300000 18 3221225472 Tiny Observatory
1014 4 1766200000 27 3221225472 Velvet Circuit
1015 4 1766100000 700 3221225472 Winter Post
APPS
echo '"manifest" { "version" "2" }' >"$steam/common/Proton Demo/toolmanifest.vdf"
mkdir -p "$home/.local/share/Steam/userdata/1/config"
printf '"UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" {\n%s} } } } }\n' "$apps" \
  >"$home/.local/share/Steam/userdata/1/config/localconfig.vdf"

cp -R "$source_dir/heroic/." "$heroic/"
find "$heroic" -name '*.json' -exec sed -i "s|@HOME@|$home|g" {} +
echo '{}' >"$heroic/gog_store/auth.json"
mkdir -p "$home/Games/HarborLights" "$home/Games/Night Orchard" "$home/Games/Tin Soldiers"
# Epic's list says HarborLights.exe.
touch "$home/Games/HarborLights/harborlights.exe"
mkdir -p "$home/Games/Ember Valley/setup" "$home/Games/Iron Lagoon" "$home/Proton"
printf '%s\n' '{ "SchemaVersion": "2", "PostInstall": [{ "Command": "setup\\parts.exe", "Args": ["/q", "/norestart"] }],' \
  '"Main": { "Command": "ember.exe", "Args": [] } }' >"$home/Games/Ember Valley/fuel.json"
touch "$home/Games/Ember Valley/setup/parts.exe"
for tool in heroic-bin/legendary heroic-bin/gogdl heroic-bin/nile Proton/proton; do
  printf '#!/bin/bash\n[[ -z ${STATE:-} ]] || printf "%%s\\n" "%s $*" "DEMO=$DEMO" >>"$STATE/log"\n' "${tool##*/}" >"$home/$tool"
  chmod +x "$home/$tool"
done

echo '{ "downloadArt": false, "sounds": false, "language": "en" }' >"$home/.config/omachine/config.json"

mkdir -p "$home/apps/applications" "$home/themes/dark" "$home/themes/light"
app() { printf '[Desktop Entry]\nType=Application\nName=%s\nGenericName=%s\nCategories=%s;\nExec=true\n' "$2" "$3" "$4" >"$home/apps/applications/$1.desktop"; }
app fern "Fern" "Web Browser" WebBrowser
app parrot "Parrot" "Messages" InstantMessaging
app cancion "Canción" "Music" Music
app ledger "Ledger" "Accounts" Office
printf '%s\n' 'mode = "dark"' 'red = "#f7768e"' 'green = "#9ece6a"' 'yellow = "#e0af68"' 'blue = "#7aa2f7"' >"$home/themes/dark/colors.toml"
printf '%s\n' 'mode = "light"' 'background = "#eff1f5"' 'dark_background = "#dce0e8"' 'lighter_background = "#e6e9ef"' 'selection = "#ccd0da"' \
  'muted = "#9ca0b0"' 'foreground = "#4c4f69"' 'bright_foreground = "#303446"' 'accent = "#1e66f5"' \
  'red = "#d20f39"' 'green = "#40a02b"' 'yellow = "#df8e1d"' 'blue = "#1e66f5"' >"$home/themes/light/colors.toml"
