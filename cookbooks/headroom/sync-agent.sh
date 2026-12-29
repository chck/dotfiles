#!/bin/sh
set -eu

domain="gui/$(id -u)"
service="$domain/local.headroom.proxy"
plist="$HOME/Library/LaunchAgents/local.headroom.proxy.plist"
# launchd retains the loaded configuration even when a symlink target changes.
snapshot="$HOME/Library/Caches/local.headroom.proxy.loaded.plist"

loaded() {
  launchctl print "$service" >/dev/null 2>&1
}

if [ "${1:-}" = --check ]; then
  loaded && cmp -s "$plist" "$snapshot"
  exit $?
fi

plutil -lint "$plist"
if loaded; then
  launchctl bootout "$service"
  for attempt in $(seq 1 30); do
    loaded || break
    sleep 1
  done
  if loaded; then
    echo "Headroom is still stopping. Check launchctl print $service before retrying." >&2
    exit 1
  fi
fi
launchctl bootstrap "$domain" "$plist"
cp "$plist" "$snapshot"
