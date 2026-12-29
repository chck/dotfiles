#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
HOME=$(mktemp -d)
export HOME
trap 'rm -rf "$HOME"' EXIT

export CLAUDE_CONFIG_DIR="$HOME/.config/claude"
marketplace="$CLAUDE_CONFIG_DIR/plugins/marketplaces/thedotmack"
mkdir -p "$HOME/bin" "$marketplace/plugin/scripts" "$HOME/.gemini/config"
export PATH="$HOME/bin:$PATH"

printf '%s\n' '{"version":"18.1.0"}' > "$marketplace/package.json"
touch "$marketplace/plugin/scripts/worker-service.cjs" \
  "$marketplace/plugin/scripts/hook-service.cjs" \
  "$marketplace/plugin/scripts/mcp-server.cjs"
printf '%s\n' '{"orca-status":{"Stop":[{"type":"command","command":"true"}]}}' > "$HOME/.gemini/config/hooks.json"

cat > "$HOME/bin/bun" <<'STUB'
#!/bin/sh
set -eu
test "${1:-}" = "--no-install" && shift
worker="$1"
test "${2:-}" = "antigravity-cli" && test "${3:-}" = "install"
plugin_root="${worker%/scripts/worker-service.cjs}"
version=$(jq -r '.version' "${plugin_root%/plugin}/package.json")
dest="$HOME/.gemini/config/plugins/claude-mem"
mkdir -p "$dest"
printf '{"name":"claude-mem","version":"%s"}\n' "$version" > "$dest/plugin.json"
cat > "$dest/mcp_config.json" <<EOF
{"mcpServers":{"claude-mem":{"command":"$HOME/bin/bun","args":["$plugin_root/scripts/mcp-server.cjs"],"env":{"CLAUDE_MEM_PLATFORM_SOURCE":"antigravity-cli"}}}}
EOF
cat > "$dest/hooks.json" <<EOF
{"claude-mem":{"SessionStart":[{"type":"command","command":"$HOME/bin/bun $plugin_root/scripts/hook-service.cjs hook antigravity-cli context","timeout":30}],"PreInvocation":[{"type":"command","command":"$HOME/bin/bun $plugin_root/scripts/hook-service.cjs hook antigravity-cli session-init","timeout":30}],"PostToolUse":[{"matcher":"*","hooks":[{"type":"command","command":"$HOME/bin/bun $plugin_root/scripts/hook-service.cjs hook antigravity-cli observation","timeout":30}]}],"PostInvocation":[{"type":"command","command":"$HOME/bin/bun $plugin_root/scripts/hook-service.cjs hook antigravity-cli observation","timeout":30}],"Stop":[{"type":"command","command":"$HOME/bin/bun $plugin_root/scripts/hook-service.cjs hook antigravity-cli summarize","timeout":30}]}}
EOF
echo install >> "$HOME/calls"
STUB
chmod +x "$HOME/bin/bun"

if sh cookbooks/gemini/claude-mem.sh --check; then
  echo "Expected check to fail before installation" >&2
  exit 1
fi

sh cookbooks/gemini/claude-mem.sh
sh cookbooks/gemini/claude-mem.sh --check
test "$(wc -l < "$HOME/calls")" -eq 1
jq -e '.["orca-status"].Stop[0].command == "true"' "$HOME/.gemini/config/hooks.json" >/dev/null
jq -e '.CLAUDE_MEM_SESSION_START_INCLUDE_ALL_SOURCES == "true"' "$HOME/.claude-mem/settings.json" >/dev/null

# Version bump in the marketplace checkout triggers an upgrade on next apply.
printf '%s\n' '{"version":"18.2.0"}' > "$marketplace/package.json"
if sh cookbooks/gemini/claude-mem.sh --check; then
  echo "Expected check to detect marketplace version drift" >&2
  exit 1
fi
sh cookbooks/gemini/claude-mem.sh
sh cookbooks/gemini/claude-mem.sh --check
test "$(wc -l < "$HOME/calls")" -eq 2
