#!/bin/sh
set -eu

# The plugin provides MCP. The native installer also registers user hooks.
export CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"
settings="$HOME/.claude-mem/settings.json"

installed() {
  test -x "$HOME/.local/bin/claude-mem" &&
    codex plugin list --marketplace claude-mem-local |
      jq -Rse 'split("\n") | any(test("^claude-mem@claude-mem-local[[:space:]]+installed, enabled"))' >/dev/null &&
    jq -e 'any(.hooks.SessionStart[]?.hooks[]?; (.command // "") | contains("claude-mem") and endswith(" hook codex context"))' "$CODEX_HOME/hooks.json" >/dev/null
}

if ! installed; then
  test "${1:-}" != --check || exit 1
  CI=1 npx -y claude-mem@17.3.2 install --ide codex-cli --no-auto-start </dev/null
  installed || { echo "Check the claude-mem plugin and $CODEX_HOME/hooks.json" >&2; exit 1; }
fi

if test -f "$settings" && jq -e '.CLAUDE_MEM_SESSION_START_INCLUDE_ALL_SOURCES == "true"' "$settings" >/dev/null; then
  exit 0
fi
test "${1:-}" != --check || exit 1
mkdir -p "$HOME/.claude-mem"
tmp=$(mktemp "$settings.XXXXXX")
trap 'rm -f "$tmp"' EXIT
if test -f "$settings"; then
  cat "$settings"
else
  echo '{}'
fi | jq -e '.CLAUDE_MEM_SESSION_START_INCLUDE_ALL_SOURCES = "true"' > "$tmp"
mv "$tmp" "$settings"
