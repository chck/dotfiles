#!/bin/sh
set -eu

# Orca chat runs Claude outside the interactive shell. The system Python
# cannot load token-saver's PreToolUse hook. Never edit the plugin cache.
profiles="$HOME/Library/Application Support/orca/claude-profiles"
brew_prefix=$(brew --prefix)
python_bin="$brew_prefix/opt/python/bin"
if [ ! -x "$python_bin/python3" ]; then
  python_root=$(mise where python)
  python_bin="$python_root/bin"
fi

# Do not persist a provisioning shell's virtualenv, temporary shims or rm-guard.
# Orca injects its own guard when each new session starts.
base="/Applications/Orca.app/Contents/Resources/bin:$HOME/bin:$brew_prefix/bin:$HOME/.local/bin:$HOME/.local/share/mise/shims:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

for file in "$profiles"/*/home/settings.json; do
  [ -f "$file" ] || continue
  [ ! -L "$file" ] || continue
  enabled=$(jq -r '.enabledPlugins["token-saver@claude-community"] == true' "$file")
  [ "$enabled" = true ] || continue
  current=$(jq -r '.env.PATH // ""' "$file")
  case "$current" in
    "$python_bin"|"$python_bin":*) continue ;;
  esac
  [ "${1:-}" != --check ] || exit 1
  "$python_bin/python3" -I -c 'import sys; sys.exit(0 if sys.version_info >= (3, 10) else "Update Python for token-saver")'
  tmp=$(mktemp "$file.XXXXXXXX")
  trap 'rm -f "$tmp"' EXIT
  jq --arg path "$python_bin:${current:-$base}" '.env.PATH = $path' "$file" > "$tmp"
  mv "$tmp" "$file"
  trap - EXIT
done
