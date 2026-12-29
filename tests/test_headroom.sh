#!/bin/sh
set -eu

cd "$(dirname "$0")/../cookbooks/headroom"
HOME=$(mktemp -d)
export HOME
trap 'rm -rf "$HOME"' EXIT
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Caches"
plist="$HOME/Library/LaunchAgents/local.headroom.proxy.plist"
cp ../../config/headroom/local.headroom.proxy.plist "$plist"
cat > "$HOME/launchctl" <<'MOCK'
#!/bin/sh
case "$1" in
  print) test -f "$HOME/running" ;;
  bootout) rm "$HOME/running" ;;
  bootstrap) touch "$HOME/running" ;;
  *) exit 1 ;;
esac
MOCK
chmod +x "$HOME/launchctl"
if [ "$(uname)" != Darwin ]; then
  ln -s /bin/true "$HOME/plutil"
fi
export PATH="$HOME:$PATH"
test "$(command -v launchctl)" = "$HOME/launchctl"

check_reload() {
  if sh sync-agent.sh --check; then
    echo "Expected Headroom to need a reload" >&2
    exit 1
  fi
  sh sync-agent.sh
  sh sync-agent.sh --check
}

check_reload
for change in 's/8787/8888/' 's/--no-telemetry/--verbose/' 's/11434/11435/'; do
  sed "$change" "$plist" > "$plist.new"
  mv "$plist.new" "$plist"
  check_reload
done
rm "$HOME/running"
check_reload
