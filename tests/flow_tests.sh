#!/bin/bash

# From the files of each store to the command that opens the game.
set -uo pipefail
root="$(realpath "$(dirname "$0")/..")"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
export HOME="$tmp/home" STATE="$tmp/state" XDG_RUNTIME_DIR="$tmp/run" XDG_CACHE_HOME="$tmp/cache" OMACHINE_PROCS=/dev/null
export OMACHINE_HEROIC_BIN="$HOME/heroic-bin" PATH="$tmp/bin:$PATH"
mkdir -p "$tmp/bin" "$STATE" "$XDG_RUNTIME_DIR" "$HOME"
failed=0
fail() { echo "FAIL $1"; failed=1; }

library() { "$root/shell/bin/omachine-library"; }
[[ $(library | jq -c '.games') == "[]" ]] || fail "a home without stores"
mkdir -p "$HOME/.config/heroic"
[[ $(library | jq -c '.games') == "[]" ]] || fail "a Heroic without games"

"$root/tests/demo_home.sh" "$HOME" || exit 1
games="$(library)"
got="$(jq -r '.games[].title' <<<"$games" | sort | paste -sd'|')"
want="$(printf '%s\n' "The Paper Fox" "Ábaco" "7 Lanterns" "Cloud Bakery" "Copper Tide" "Glass Harvest" "Moth & Moon" "Quiet Peaks" \
  "Rook's Garden" "Salt Railway" "Tiny Observatory" "Velvet Circuit" "Winter Post" "Harbor Lights" "Night Orchard" "Tin Soldiers" \
  "Ember Valley" "Iron Lagoon" | sort | paste -sd'|')"
[[ $got == "$want" ]] || fail "the games found: $got"

mkdir -p "$tmp/other"
[[ $(HOME="$tmp/other" library | jq -c '.games') == "[]" ]] || fail "another home"
mv "$HOME/.local/share/Steam" "$tmp/steam"
[[ $(library | jq -r '[.games[].source] | unique | join(" ")') == "amazon epic gog" ]] || fail "without Steam"
mv "$tmp/steam" "$HOME/.local/share/Steam"
mv "$HOME/.config/heroic" "$tmp/heroic"
[[ $(library | jq -r '[.games[].source] | unique | join(" ")') == steam ]] || fail "without Heroic"
mv "$tmp/heroic" "$HOME/.config/heroic"

# With an old build this would be the real Heroic's.
outside="$(jq -r --arg home "$HOME/" '.games[].launch[0] | select(startswith("/") and (startswith($home) | not))' <<<"$games")"
[[ -z $outside ]] || { echo "FAIL build Omachine first, this isn't the test's program: $outside"; exit 1; }

stub() { printf '#!/bin/bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
logs="$HOME/.local/share/Steam/logs"
mkdir -p "$logs"
stub pgrep '[[ $* == *SteamLaunch* && -e $STATE/playing ]] && { rm "$STATE/playing"; echo 999999; }'
stub uwsm-app "shift; echo \"\$*\" >>\"\$STATE/log\"
[[ \$1 == steam ]] || exit 0
touch \"\$STATE/playing\"
echo \"[x] GameAction [AppID \${*: -1}, ActionID 1] : LaunchApp changed task to Completed with\" >>'$logs/console_log.txt'"
for command in sleep waitpid logger hyprctl quickshell omarchy-notification-send steam; do stub "$command" true; done
: >"$logs/console_log.txt"

play() {
  local game
  : >"$STATE/log"
  game="$(jq -c --arg id "$1" '.games[] | select(.id == $id) | . + { section: "1", closeStores: false }' <<<"$games")"
  [[ -n $game ]] || { fail "$1 isn't in the library"; return; }
  OMACHINE_GAME="$game" timeout 20 "$root/bin/omachine-run" >/dev/null 2>&1
}
logged() { grep -qxF -- "$2" "$STATE/log" || fail "$1: $(cat "$STATE/log")"; }

for id in 1001 1002 1003; do
  play "steam-$id"
  logged "Steam opens $id" "steam -silent -applaunch $id"
done

play epic-Sunflower
logged "Epic opens its game with Proton" "legendary launch Sunflower --skip-version-check --override-exe $HOME/Games/HarborLights/harborlights.exe --no-wine --wrapper '$HOME/Proton/proton' 'waitforexitandrun'"
logged "Epic keeps the game's variables" "DEMO=two words"
grep -q -- "--return 1:epic-Sunflower" "$STATE/log" || fail "Epic comes back to its game: $(cat "$STATE/log")"

play gog-2000000001
logged "GOG opens its game with Wine" "gogdl --auth-config-path $HOME/.config/heroic/gog_store/auth.json launch --platform windows --wine $HOME/Wine/bin/wine --wine-prefix $HOME/Prefixes/2000000001 $HOME/Games/Night Orchard 2000000001"
play gog-2000000002
logged "GOG opens a native game" "gogdl --auth-config-path $HOME/.config/heroic/gog_store/auth.json launch --platform linux $HOME/Games/Tin Soldiers 2000000002"

amazon=amzn1.adg.product.00000000-0000-4000-8000-000000000001
play "amazon-$amazon"
logged "Amazon installs the game's components first" "proton waitforexitandrun $HOME/Games/Ember Valley/setup/parts.exe /q /norestart"
logged "Amazon opens its game with Proton" "nile launch --no-wine --wrapper '$HOME/Proton/proton' 'waitforexitandrun' $amazon"
play "amazon-$amazon"
grep -q parts.exe "$STATE/log" && fail "Amazon installs the components again"

((failed)) || echo "all good"
exit "$failed"
