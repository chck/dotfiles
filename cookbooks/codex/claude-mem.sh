#!/bin/sh
set -eu

# The plugin provides MCP. The native installer also registers user hooks.
export CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"
settings="$HOME/.claude-mem/settings.json"

installed() {
  version=$(codex plugin list --marketplace claude-mem-local |
    awk '$1 == "claude-mem@claude-mem-local" && $2 == "installed," && $3 == "enabled" {print $4}')
  test -n "$version" && test -x "$HOME/.local/bin/claude-mem" &&
    jq -e 'any(.hooks.SessionStart[]?.hooks[]?; (.command // "") | contains("claude-mem") and endswith(" hook codex context"))' "$CODEX_HOME/hooks.json" >/dev/null
}

if ! installed; then
  test "${1:-}" != --check || exit 1
  CI=1 npx -y claude-mem@latest install --ide codex-cli --no-auto-start </dev/null
  installed || { echo "Check the claude-mem plugin and $CODEX_HOME/hooks.json" >&2; exit 1; }
fi

# Codex caches each version separately. The MCP server runs the CLI and
# compiles grammars from source, even when the memory hooks already work.
plugin="$CODEX_HOME/plugins/cache/claude-mem-local/claude-mem/$version"
if ! test -f "$plugin/bun.lock" || ! test -f "$plugin/package.json"; then
  echo "Missing claude-mem cache or lockfile in $plugin. Reinstall the Codex plugin." >&2
  exit 1
fi
smart_ready() (
  cd "$plugin" || exit 1
  node_modules/tree-sitter-cli/tree-sitter --version >/dev/null || exit 1
  grammars=$(jq -r '.dependencies | keys[] | select(contains("tree-sitter-") and . != "tree-sitter-cli")' package.json) || exit 1
  for grammar in $grammars; do
    case "$grammar" in
      tree-sitter-typescript) dirs="typescript tsx" ;;
      tree-sitter-php) dirs="php" ;;
      @tree-sitter-grammars/tree-sitter-markdown) dirs="tree-sitter-markdown" ;;
      *) dirs="." ;;
    esac
    for dir in $dirs; do
      test -s "node_modules/$grammar/$dir/src/parser.c" || exit 1
    done
  done
)

if ! smart_ready 2>/dev/null; then
  test "${1:-}" != --check || exit 1
  # A normal install skips the CLI download if only its executable is missing.
  (cd "$plugin" && bun install --frozen-lockfile --force)
  smart_ready || { echo "Check smart-explore dependencies in $plugin" >&2; exit 1; }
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
