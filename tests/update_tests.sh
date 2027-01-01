#!/bin/bash

# The notice of a new version, with an invented GitHub.
set -uo pipefail
root="$(realpath "$(dirname "$0")/..")"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
export STATE="$tmp" HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" PATH="$tmp/stubs:$PATH"
mkdir -p "$tmp/stubs" "$tmp/app/bin" "$HOME"
cp "$root/bin/omachine-update" "$tmp/app/bin/"
known="$XDG_CACHE_HOME/omachine/latest-version.json"
failed=0

cat >"$tmp/stubs/curl" <<'STUB'
#!/bin/bash
echo "$*" >>"$STATE/asked"
[[ -e $STATE/answer ]] && cat "$STATE/answer"
STUB
chmod +x "$tmp/stubs/curl"
publish() { jq -n --arg tag "v$1" --arg body "${2:-}" '{ tag_name: $tag, body: $body }' >"$STATE/answer"; }
installed() { echo "{ \"version\": \"$1\" }" >"$tmp/app/manifest.json"; }
asked() { wc -l <"$STATE/asked" 2>/dev/null || echo 0; }
check() {
  local got
  got="$("$tmp/app/bin/omachine-update" 2>&1)"
  got="$(jq -r 'if .installable then .version + " plugin" else .version end' <<<"$got")"
  [[ $got == "$2" && $(asked) == "$3" ]] || { echo "FAIL $1: $got, asked $(asked) times"; failed=1; }
}

installed 1.9.0
check "says nothing without a connection" "" 1
[[ ! -e $known ]] || { echo "FAIL it remembers no answer"; failed=1; }
echo '<html>Sign in</html>' >"$STATE/answer"
check "nor with an answer it doesn't know" "" 2
publish "2.0.0; ls"
check "nor with anything but a version" "" 3
publish 1.10.0
check "a newer version" "1.10.0" 4
check "asks once a day" "1.10.0" 4
installed 1.10.0
check "the same version" "" 4
installed 1.11.0
check "an older version" "" 4
touch -d '2 days ago' "$known"
rm "$STATE/answer"
installed 1.9.0
check "without a connection it keeps what it knew" "1.10.0" 5
publish 1.12.0
check "asks again the next day" "1.12.0" 6
mkdir -p "$HOME/.config/omarchy/plugins/ramiroval.omachine/.git"
check "a copy of the code isn't updated by Omarchy" "1.12.0" 6
touch "$tmp/app/.installed"
check "the installed one is" "1.12.0 plugin" 6

rm "$known"
publish 1.13.0 $'## Fixes\n- "One" & $(two).'
"$tmp/app/bin/omachine-update" | jq -e '.current == "1.9.0" and .notes == "## Fixes\n- \"One\" & $(two)."' >/dev/null || { echo "FAIL it brings the notes"; failed=1; }
echo damaged >"$known"
check "nor with a damaged answer" "" 7

((failed)) || echo "all good"
exit "$failed"
