#!/bin/bash

# Publishes the version in manifest.json, once its commit is in main and tested. The notes
# are the description of the pull request that brought it, without what users don't need.
set -euo pipefail

: "${GITHUB_REPOSITORY:?}" "${GITHUB_SHA:?}"
version="$(jq -er .version manifest.json)"
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "::error file=manifest.json::\"$version\" isn't a version"; exit 1; }

# Only "not found" means that it is new: any other problem has to stop here.
if answer="$(gh api "repos/$GITHUB_REPOSITORY/git/ref/tags/v$version" 2>&1)"; then
  echo "::warning file=manifest.json::Version $version was already published, so there is no new release"
  exit 0
elif [[ $answer != *"HTTP 404"* ]]; then
  echo "::error::GitHub didn't say whether v$version exists: $answer"
  exit 1
fi

notes="$(mktemp)"
trap 'rm -f "$notes"' EXIT
gh api "repos/$GITHUB_REPOSITORY/commits/$GITHUB_SHA/pulls" \
  --jq '[.[] | select(.base.ref == "main" and .merged_at != null)][0].body // ""' | tr -d '\r' | awk '
  /^## / { skip = tolower($0) ~ /^## (test|tested|testing|tests|other changes) *$/ }
  !skip && !/Generated with \[Claude Code\]/
' >"$notes"
if ! grep -q '[^[:space:]]' "$notes"; then
  echo "::error::The pull request has no description to use as notes. Publish v$version by hand"
  exit 1
fi

gh release create "v$version" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --title "Omachine $version" --notes-file "$notes"
