#!/bin/bash

source "$(dirname "$0")/install_setup.sh"

log="$XDG_CACHE_HOME/omachine/install.log"
mkdir -p "$(dirname "$log")"
for name in "$log" "$log.lock"; do
  for action in --plugin --remove; do
    echo mine >"$tmp/mine"; ln -sfT "$tmp/mine" "$name"
    run "$action"
    check "$action writes nothing through a link: $name" '[[ $(cat "$tmp/mine") == mine ]]'
    rm -f "$name"
  done
done

run --plugin
check "writes a plain log" '[[ -f $log && ! -L $log ]]'
check "leaves no other file next to it" '[[ $(ls -A "$(dirname "$log")") == install.log ]]'

exec 8<"$(dirname "$log")"; flock 8
timeout 1 "$tmp/plugin/install.sh" --remove >/dev/null 2>&1 8<&-
check "waits for another installation to finish" '[[ -e $app ]]'
exec 8<&-
run --remove
check "and goes on afterwards" none_left

((failed)) || echo "all good"
exit "$failed"
