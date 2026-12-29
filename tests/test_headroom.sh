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

# Ordinary launches must remain independent of the proxy.
for file in config/.claude/settings.json config/codex/config.toml config/opencode/opencode.json; do
  if grep -q '127.0.0.1:8787' "../../$file"; then
    echo "Unexpected global proxy in $file" >&2
    exit 1
  fi
done
cat > "$HOME/ax" <<'MOCK'
#!/bin/sh
echo "{\"service\":\"headroom-proxy\",\"ready\":$READY}"
MOCK
chmod +x "$HOME/ax"
for client in claude codex opencode; do
  cat > "$HOME/$client" <<'MOCK'
#!/bin/sh
echo called >> "$HOME/calls"
case "${0##*/}" in
  claude) test "$ANTHROPIC_BASE_URL" = http://127.0.0.1:8787 || exit 1 ;;
  codex) test "$1" = -c && test "$2" = 'openai_base_url="http://127.0.0.1:8787/v1"' || exit 1; shift 2 ;;
  opencode) test "$1" = --standalone || exit 1; shift
    echo "$OPENCODE_CONFIG_CONTENT" | jq -e '.providers.ollama | .settings.baseURL == "http://127.0.0.1:8787/v1" and .headers["x-headroom-base-url"] == "http://127.0.0.1:11434/v1"' >/dev/null || exit 1 ;;
esac
test "$#" = 3 && test "$1" = '--model' && test "$2" = 'test-model' && test "$3" = 'two words'
MOCK
  chmod +x "$HOME/$client"
  READY=true ../../config/bin/with-headroom "$client" --model test-model 'two words'
done
if READY=false ../../config/bin/with-headroom claude 'two words'; then exit 1; fi
test "$(wc -l < "$HOME/calls")" -eq 3
