#!/bin/sh
set -eu

# Native Antigravity plugin from the Claude Code claude-mem marketplace checkout:
# bundles hooks.json, mcp_config.json (CLAUDE_MEM_PLATFORM_SOURCE=antigravity-cli),
# rules/AGENTS.md and skills/mem-search/SKILL.md under ~/.gemini/config/plugins/claude-mem.
claude_dir="${CLAUDE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/claude}"
marketplace="$claude_dir/plugins/marketplaces/thedotmack"
worker="$marketplace/plugin/scripts/worker-service.cjs"
plugin_dir="$HOME/.gemini/config/plugins/claude-mem"
settings="$HOME/.claude-mem/settings.json"

installed() {
  test -f "$marketplace/package.json" || return 1
  expected_version=$(jq -r '.version // empty' "$marketplace/package.json")
  test -n "$expected_version" || return 1

  test -f "$plugin_dir/plugin.json" &&
    jq -e --arg v "$expected_version" '.name == "claude-mem" and .version == $v' "$plugin_dir/plugin.json" >/dev/null ||
    return 1

  test -f "$plugin_dir/mcp_config.json" || return 1
  mcp_cmd=$(jq -r '.mcpServers["claude-mem"].command // empty' "$plugin_dir/mcp_config.json")
  mcp_script=$(jq -r '.mcpServers["claude-mem"].args[0] // empty' "$plugin_dir/mcp_config.json")
  test -n "$mcp_cmd" && test -x "$mcp_cmd" && test -n "$mcp_script" && test -f "$mcp_script" || return 1
  jq -e '.mcpServers["claude-mem"].env.CLAUDE_MEM_PLATFORM_SOURCE == "antigravity-cli"' "$plugin_dir/mcp_config.json" >/dev/null ||
    return 1

  test -f "$plugin_dir/hooks.json" &&
    jq -e '.["claude-mem"] | (has("SessionStart") and has("PreInvocation") and has("PostToolUse") and has("PostInvocation") and has("Stop"))' "$plugin_dir/hooks.json" >/dev/null ||
    return 1
  hook_cmd=$(jq -r '.["claude-mem"].SessionStart[0].command // empty' "$plugin_dir/hooks.json")
  hook_bin=${hook_cmd%% *}
  hook_rest=${hook_cmd#* }
  hook_script=${hook_rest%% *}
  test -n "$hook_bin" && test -x "$hook_bin" && test -n "$hook_script" && test -f "$hook_script"
}

if ! installed; then
  test "${1:-}" != --check || exit 1
  test -f "$worker" || { echo "Missing claude-mem worker at $worker; run cookbooks/claude first" >&2; exit 1; }
  CLAUDE_CONFIG_DIR="$claude_dir" bun --no-install "$worker" antigravity-cli install </dev/null
  installed || { echo "Check the claude-mem Antigravity plugin in $plugin_dir" >&2; exit 1; }
fi

if test -f "$settings" && jq -e '.CLAUDE_MEM_SESSION_START_INCLUDE_ALL_SOURCES == "true"' "$settings" >/dev/null; then
  exit 0
fi
test "${1:-}" != --check || exit 1
umask 077
mkdir -p "$HOME/.claude-mem"
tmp=$(mktemp "$settings.XXXXXX")
trap 'rm -f "$tmp"' EXIT
if test -f "$settings"; then
  cat "$settings"
else
  echo '{}'
fi | jq -e '.CLAUDE_MEM_SESSION_START_INCLUDE_ALL_SOURCES = "true"' > "$tmp"
mv "$tmp" "$settings"
