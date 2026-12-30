#!/bin/bash

# Draws the main screens with invented games: tests/screens.sh <folder>
out="$(realpath -m "${1:?usage: tests/screens.sh <folder>}")"
source "$(dirname "$0")/shell_sandbox.sh"
mkdir -p "$out"
cp "$root/bin/look" "$tmp/bin/"
export LOOK_LANGUAGE=en LOOK_PAD=xbox
failed=0

draw() {
  local theme="$1" size="$2" name="$3" output
  shift 3
  output="$(OMACHINE_THEME="$HOME/themes/$theme" LOOK_SIZE="$size" "$tmp/bin/look" "$@" 2>&1)" || failed=1
  if grep -E '\.qml|no image' <<<"$output"; then
    echo "FAIL $name in $theme at $size"
    failed=1
  fi
}

for style in dark:1366x768 dark:1920x1080 dark:3440x1440 light:1920x1080; do
  theme="${style%:*}" size="${style#*:}"
  image() { echo "$out/$1-$theme-$size.png"; }
  draw "$theme" "$size" home "$(image home)"
  draw "$theme" "$size" library "$(image library)" nextTab right down
  draw "$theme" "$size" menu "$(image menu)" menu
  draw "$theme" "$size" options "$(image options)" options
  draw "$theme" "$size" tools --tools "$(image tools)" search
done

((failed)) || echo "all good"
exit "$failed"
