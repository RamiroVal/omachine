#!/bin/bash

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
failed=0
fail() { echo "FAIL $1"; failed=1; }

english=shell/i18n/en.json
known="$(jq -r 'keys[]' "$english" | sort)"

prefixes="$(sed 's/\..*//' <<<"$known" | sort -u | paste -sd'|')"
used="$(grep -rhoE "\"($prefixes)\.[A-Za-z]+\"" shell/*.qml | tr -d '"'; grep -hoE 'status\.[A-Za-z]+' bin/omalauncher-run)"
# omalauncher-run appends "At" when it knows the percentage.
used="$(printf '%s\nstatus.shadersAt\nlanguage.name\n' "$used" | sort -u)"
missing="$(comm -13 <(echo "$known") <(echo "$used"))"
unused="$(comm -23 <(echo "$known") <(echo "$used"))"
[[ -z $missing ]] || fail "not in en.json: $missing"
[[ -z $unused ]] || fail "never used: $unused"

shape='map_values(if type == "object" then map_values([scan("%[0-9]")]) else [scan("%[0-9]")] end)'
for catalog in shell/i18n/*.json; do
  jq -e . "$catalog" >/dev/null || { fail "$catalog is not valid JSON"; continue; }
  jq -e '."language.name" | type == "string"' "$catalog" >/dev/null || fail "$catalog has no language.name"
  difference="$(jq -rn --slurpfile en "$english" --slurpfile other "$catalog" "
    (\$en[0] | $shape) as \$a | (\$other[0] | $shape) as \$b
    | \$b | keys[] | select(\$a[.] != \$b[.])")"
  [[ -z $difference ]] || fail "$catalog: unknown keys or different placeholders: $difference"
done
absent="$(jq -rn --slurpfile en "$english" --slurpfile es shell/i18n/es.json '($en[0] | keys) - ($es[0] | keys) | .[]')"
[[ -z $absent ]] || fail "es.json lacks: $absent"

spanish="$(grep -nE '"[^"]*[áéíóúñ¿¡][^"]*"' shell/*.qml bin/omalauncher* src/*)"
[[ -z $spanish ]] || fail "texts outside the catalogs: $spanish"

((failed)) || echo "all good"
exit "$failed"
