#!/bin/bash

# The release that GitHub publishes, with an invented GitHub.
set -uo pipefail
release="$(realpath "$(dirname "$0")/../.github/release.sh")"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
export STATE="$tmp" PATH="$tmp/bin:$PATH" GITHUB_REPOSITORY=someone/omachine GITHUB_SHA=abc123
mkdir "$tmp/bin"
cd "$tmp" || exit 1
failed=0
fail() { echo "FAIL $1"; failed=1; }

cat >"$tmp/bin/gh" <<'STUB'
#!/bin/bash
case "$*" in
"api repos/someone/omachine/git/ref/tags/"*) cat "$STATE/tag"; grep -q '"ref"' "$STATE/tag" ;;
"api repos/someone/omachine/commits/abc123/pulls --jq "*) jq -r "$4" "$STATE/pulls" ;;
"release create "*) echo "$*" | sed 's/ --notes-file.*//' >"$STATE/created"; cp "${@: -1}" "$STATE/notes" ;;
*) echo "unexpected: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$tmp/bin/gh"

attempt() { rm -f "$STATE/created" "$STATE/notes"; "$release" >"$STATE/output" 2>&1; }
pull() { jq -n --arg body "$1" '[{base: {ref: "dev"}, merged_at: "x", body: "Not this one"}, {base: {ref: "main"}, merged_at: "x", body: $body}]' >"$STATE/pulls"; }
new='gh: Not Found (HTTP 404)'

echo '{ "version": "1.2.3" }' >manifest.json
echo "$new" >tag
pull "$(printf '%s\r\n' "## What's new" '- A `thing` with $(touch hacked) "quotes".' '' '## Other changes' '- Inner work.' '' '## Fixes' '- One.' '' \
  '## Testing' '- All pass.' '' '## Known limitation' 'Something.' '' '🤖 Generated with [Claude Code](https://claude.com/claude-code)')"
attempt || fail "it doesn't publish: $(cat output)"
[[ $(cat created) == "release create v1.2.3 --repo someone/omachine --target abc123 --title Omachine 1.2.3" ]] || fail "what it publishes: $(cat created)"
want="## What's new
- A \`thing\` with \$(touch hacked) \"quotes\".

## Fixes
- One.

## Known limitation
Something."
[[ $(cat notes) == "$want" ]] || fail "the notes: $(cat notes)"
[[ ! -e hacked ]] || fail "the notes run as code"

echo '{ "ref": "refs/tags/v1.2.3" }' >tag
attempt && [[ ! -e created ]] || fail "it touches a published version"
echo 'gh: Server Error (HTTP 502)' >tag
attempt || [[ -e created ]] && fail "it publishes without knowing if the version is new"
echo "$new" >tag
pull ""
attempt || [[ -e created ]] && fail "it publishes without notes"
echo '[]' >pulls
attempt || [[ -e created ]] && fail "it publishes without a pull request"
pull "## Fixes"
echo '{ "version": "1.2.3; ls" }' >manifest.json
attempt || [[ -e created ]] && fail "it accepts any version"

((failed)) || echo "all good"
exit "$failed"
