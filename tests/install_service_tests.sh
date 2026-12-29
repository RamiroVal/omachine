#!/bin/bash

source "$(dirname "$0")/install_setup.sh"

for problem in refused crashing inactive unknown unreachable looping; do
  touch "$STATE/$problem"; run --plugin
  check "a first installation whose service is $problem leaves nothing" 'none_left && grep -q critical "$STATE/log"'
  rm "$STATE/$problem"; run --plugin
  check "and is tried again" '[[ $(version) == "$(head_version)" ]]'

  old="$(version)"; echo "# $problem" >>"$tmp/plugin/share/omachine-pad.service"; git_in commit -am "$problem"
  touch "$STATE/$problem"; run --plugin
  check "an update whose service is $problem is undone" '[[ $(version) == "$old" && ! -e $app.previous && ! -e $app.next ]] && cmp -s "$unit" "$app/share/omachine-pad.service" && ! grep -q "# $problem" "$unit" && grep -q critical "$STATE/log"'
  rm "$STATE/$problem"; run --plugin
  check "and is tried again" '[[ $(version) == "$(head_version)" ]] && grep -q "# $problem" "$unit"'
  run --remove
done

((failed)) || echo "all good"
exit "$failed"
