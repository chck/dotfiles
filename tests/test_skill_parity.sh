#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
export HOME="$fixture" CLAUDE_CONFIG_DIR="$fixture/claude" PATH="$fixture/bin:$PATH"
personal="$HOME/.agents/plugins/personal-skills/skills"
shared="$HOME/.agents/skills"
mkdir -p "$HOME/bin" "$personal" "$CLAUDE_CONFIG_DIR/skills"
cat > "$HOME/bin/codex" <<'STUB'
#!/bin/sh
printf '%s\n' '{"installed":[{"pluginId":"diagram-design@diagram-design","enabled":true},{"pluginId":"caveman@caveman","enabled":true},{"pluginId":"slack@claude-plugins-official","enabled":true}]}'
STUB
chmod +x "$HOME/bin/codex"
expect_failure() {
  if bin/check-skill-parity > "$fixture/log" 2>&1; then
    echo "Parity check accepted $1" >&2
    exit 1
  fi
  grep -Fq "$2" "$fixture/log" || { cat "$fixture/log" >&2; exit 1; }
}
expect_failure 'missing shared directory' "Missing $shared"
mkdir -p "$shared"
expect_failure 'empty shared directory' "No skills in $shared"
mkdir -p "$shared/grilling" "$CLAUDE_CONFIG_DIR/skills/grilling"
echo sample > "$shared/grilling/SKILL.md"
cp "$shared/grilling/SKILL.md" "$CLAUDE_CONFIG_DIR/skills/grilling/"
expect_failure 'empty personal directory' "No skills in $personal"
mkdir -p "$personal/clean_gone" "$shared/clean-gone"
echo sample > "$personal/clean_gone/SKILL.md"
cp "$personal/clean_gone/SKILL.md" "$shared/clean-gone/"
bin/check-skill-parity
echo changed > "$shared/clean-gone/SKILL.md"
expect_failure 'different skill content' 'clean-gone missing or different'
