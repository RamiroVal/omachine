#!/bin/bash

# omachine --log, with an invented journal that has everything it must hide.
set -uo pipefail
root="$(realpath "$(dirname "$0")/..")"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
export HOME="$tmp/home/ana.b" USER=ana.b HOSTNAME=anas-tower XDG_CACHE_HOME="$tmp/home/ana.b/.cache" PATH="$tmp/bin:$PATH"
mkdir -p "$tmp/bin" "$HOME/.cache/omachine"
failed=0
fail() { echo "FAIL $1"; failed=1; }
stub() { printf '#!/bin/bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
for command in hyprctl systemctl coredumpctl pgrep omarchy-version; do stub "$command" true; done
stub journalctl 'cat "$HOME/journal"'

private() {
  cat <<TEXT
Proton: $HOME/Games/Demo/demo.exe -AUTH_LOGIN=unused -AUTH_PASSWORD=k3yk3yk3y -epicuserid=0a1b2c3d4e -epicovt=/x/ovt
launch '-epicusername=Ana Bee' "-epicusername=Ana Bee" -epiclocale=en
AMAZON_GAMES_FUEL_DISPLAY_NAME=AnaBee
{"access_token": "s3cr3ts3cr3t", "refresh-token":"s3cr3ts3cr3t"} https://x.test/?token=s3cr3ts3cr3t&a=1
Authorization: Bearer s3cr3ts3cr3t eyJhbGciOiJ9.eyJzdWIiOiJ9.s3cr3t
mounted /run/media/ana.b/Bee Family Disk/Games and /mnt/beedisk/Games
ana.b ana.b,ana.b user_ana.b C:\\users\\ana.b\\Temp ANA.B on anas-tower
write to ana.bee@mail.example.com from 192.168.1.77 and 0a:1b:2c:3d:4e:5f
to 2001:0db8:0:0:0:0:cafe:1
76561190000000001 $HOME/.local/share/Steam/userdata/99887766/config
TEXT
}
kept() {
  cat <<'TEXT'
opening epic-Sunflower
Proton: Upgrading prefix from None to 11.0-100
user@1000.service: exited, status=1/FAILURE
Qt 6.12.1, wine-11.0, d3d11.dll at 0x7f5206bd5c40
anabel ana banana.b2
TEXT
}
{ private; kept; } >"$HOME/journal"
cp "$HOME/journal" "$HOME/.cache/omachine/launch.log"

for kind in "" game; do
  # shellcheck disable=SC2086
  got="$("$root/bin/omachine" --log $kind)"
  # The commit's letters may spell one of these words.
  leaks="$(grep -niE 'ana\.b\b|ana.?bee|bee|tower|k3y|s3cr3t|0a1b2c|eyJ|192\.168|0a:1b|cafe|7656119|99887766' <<<"$(sed '1s/^\(Omachine [0-9.]*\) [0-9a-f]*/\1/' <<<"$got")")"
  [[ -z $leaks ]] || fail "'$kind' shows private details: $leaks"
  while read -r line; do grep -qF -- "$line" <<<"$got" || fail "'$kind' loses: $line"; done < <(kept)
  grep -qF 'Proton: ~/Games/Demo/demo.exe' <<<"$got" || fail "'$kind' loses the game's path"
  grep -qF -- '-epiclocale=en' <<<"$got" || fail "'$kind' loses harmless arguments"
  grep -q '^Omachine [0-9]' <<<"$got" || fail "'$kind' has no version"
done

for name in omarchy ""; do
  HOSTNAME="$name" "$root/bin/omachine" --log >"$tmp/named"
  grep -q '^Omarchy' "$tmp/named" || fail "the computer's name '$name' breaks the report"
done
: >"$HOME/.cache/omachine/launch.log"
"$root/bin/omachine" --log game >/dev/null 2>&1 && fail "an empty log isn't an answer"
"$root/bin/omachine" --log other >/dev/null 2>&1 && fail "it accepts any word"

((failed)) || echo "all good"
exit "$failed"
