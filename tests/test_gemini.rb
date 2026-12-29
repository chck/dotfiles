# Exercise cookbooks/gemini MCP and plugin guards in an isolated HOME.
require 'json'
require 'tmpdir'

def node
  { platform: 'darwin' }
end

def dotfiles_root
  File.expand_path('..', __dir__)
end

def dotfile(_name); end

def include_cookbook(name)
  @includes << name
end

def execute(title, &block)
  @current = { title: title, command: title, not_if: nil }
  instance_eval(&block) if block
  @resources << @current
end

def command(value)
  @current[:command] = value
end

def not_if(value)
  @current[:not_if] = value
end

Dir.mktmpdir do |home|
  ENV['HOME'] = home
  bin = File.join(home, 'bin')
  Dir.mkdir(bin)
  ENV['PATH'] = "#{bin}:#{ENV.fetch('PATH', '')}"

  @includes = []
  @resources = []
  load File.join(dotfiles_root, 'cookbooks/gemini/default.rb')

  expected_includes = %w[mise claude jq]
  raise "Unexpected includes: #{@includes.inspect}" unless @includes == expected_includes

  # Stub mise, agy, node, python3, git and bun so no external install or network runs.
  File.write(File.join(bin, 'mise'), <<~'SH')
    #!/bin/sh
    set -eu
    test "$1" = "exec" && test "$2" = "--"
    shift 2
    exec "$@"
  SH

  File.write(File.join(bin, 'agy'), <<~'SH')
    #!/bin/sh
    set -eu
    config_dir="$HOME/.gemini/config"
    mcp_file="$config_dir/mcp_config.json"
    plugins_dir="$config_dir/plugins"
    mkdir -p "$config_dir" "$plugins_dir"
    case "$1 $2" in
      "mcp add")
        shift 2
        name="$1"
        shift
        if [ "${1:-}" = "--" ]; then shift; fi
        [ -f "$mcp_file" ] || echo '{"mcpServers":{}}' > "$mcp_file"
        tmp="$mcp_file.tmp"
        case "$1" in
          http://*|https://*)
            jq --arg n "$name" --arg u "$1" '.mcpServers[$n] = {disabled: false, serverUrl: $u}' "$mcp_file" > "$tmp"
            ;;
          *)
            cmd="$1"
            shift
            args=$(printf '%s\n' "$@" | jq -R . | jq -s .)
            jq --arg n "$name" --arg c "$cmd" --argjson a "$args" '.mcpServers[$n] = {command: $c, args: $a, disabled: false}' "$mcp_file" > "$tmp"
            ;;
        esac
        mv "$tmp" "$mcp_file"
        ;;
      "plugin list")
        for dir in "$plugins_dir"/*; do
          [ -d "$dir" ] || continue
          basename "$dir"
        done | jq -R '{name: ., enabled: true}' | jq -s .
        ;;
      "plugin install")
        target="$3"
        name=$(basename "$target")
        mkdir -p "$plugins_dir/$name"
        printf '{"name":"%s"}\n' "$name" > "$plugins_dir/$name/plugin.json"
        ;;
      *)
        exit 1
        ;;
    esac
  SH

  File.write(File.join(bin, 'node'), <<~'SH')
    #!/bin/sh
    set -eu
    case "$1" in
      */caveman/installer/install.js)
        agy plugin install "$HOME/.config/claude/plugins/marketplaces/caveman"
        ;;
      *) exit 1 ;;
    esac
  SH

  File.write(File.join(bin, 'python3'), <<~'SH')
    #!/bin/sh
    set -eu
    test "$1" = "scripts/antigravity.py" && test "$2" = "install"
    agy plugin install "$(pwd)"
  SH

  File.write(File.join(bin, 'git'), <<~'SH')
    #!/bin/sh
    set -eu
    test "$1" = "clone"
    dest=""
    for arg in "$@"; do dest="$arg"; done
    mkdir -p "$dest/scripts"
    case "$dest" in
      */slack) touch "$dest/scripts/antigravity.py" ;;
    esac
  SH

  File.write(File.join(bin, 'bun'), <<~'SH')
    #!/bin/sh
    set -eu
    test "${1:-}" = "--no-install" && shift
    worker="$1"
    plugin_root="${worker%/scripts/worker-service.cjs}"
    dest="$HOME/.gemini/config/plugins/claude-mem"
    mkdir -p "$dest"
    echo '{"name":"claude-mem","version":"18.1.0"}' > "$dest/plugin.json"
    printf '{"mcpServers":{"claude-mem":{"command":"%s/bun","args":["%s/scripts/mcp-server.cjs"],"env":{"CLAUDE_MEM_PLATFORM_SOURCE":"antigravity-cli"}}}}\n' "$HOME/bin" "$plugin_root" > "$dest/mcp_config.json"
    printf '{"claude-mem":{"SessionStart":[{"type":"command","command":"%s/bun %s/scripts/hook-service.cjs hook antigravity-cli context"}],"PreInvocation":[],"PostToolUse":[],"PostInvocation":[],"Stop":[]}}\n' "$HOME/bin" "$plugin_root" > "$dest/hooks.json"
  SH

  %w[mise agy node python3 git bun].each { |tool| File.chmod(0o755, File.join(bin, tool)) }

  # Seed context7 (as apm would) and minimal marketplace fixtures.
  system('mkdir -p "$HOME/.gemini/config" "$HOME/.config/claude/plugins/marketplaces/thedotmack/plugin/scripts" "$HOME/.config/claude/plugins/marketplaces/caveman/installer" "$HOME/.config/claude/plugins/marketplaces/diagram-design" "$HOME/.config/claude/plugins/marketplaces/claude-plugins-official/plugins/skill-creator" "$HOME/.config/claude/plugins/marketplaces/claude-plugins-official/external_plugins/terraform"') || raise('fixture mkdir failed')
  File.write("#{home}/.gemini/config/mcp_config.json", JSON.generate('mcpServers' => { 'context7' => { 'url' => 'https://mcp.context7.com/mcp' } }))
  File.write("#{home}/.config/claude/plugins/marketplaces/thedotmack/package.json", '{"version":"18.1.0"}')
  %w[worker-service.cjs hook-service.cjs mcp-server.cjs].each do |script|
    File.write("#{home}/.config/claude/plugins/marketplaces/thedotmack/plugin/scripts/#{script}", '')
  end

  managed = @resources.reject { |r| r[:title].start_with?('brew install --cask ') }
  raise 'Expected MCP and plugin resources' if managed.empty?

  # First pass: every guard allows execution, and every command succeeds.
  managed.each do |res|
    raise "Guard unexpectedly skipped #{res[:title]}" if system(res[:not_if])
    raise "Command failed for #{res[:title]}" unless system(res[:command])
  end

  mcp = JSON.parse(File.read("#{home}/.gemini/config/mcp_config.json")).fetch('mcpServers')
  raise "Missing MCP servers: #{mcp.keys.sort.inspect}" unless mcp.keys.sort == %w[context7 headroom notion]

  plugins = Dir.children("#{home}/.gemini/config/plugins").sort
  expected_plugins = %w[caveman claude-mem diagram-design skill-creator slack superpowers terraform]
  raise "Unexpected plugins: #{plugins.inspect}" unless plugins == expected_plugins

  # Second pass: every guard skips idempotently, even when a server is disabled
  # or uses `url` instead of `serverUrl`.
  mcp['notion'] = { 'disabled' => true, 'url' => 'https://mcp.notion.com/mcp' }
  File.write("#{home}/.gemini/config/mcp_config.json", JSON.generate('mcpServers' => mcp))

  managed.each do |res|
    raise "Second run did not skip #{res[:title]}" unless system(res[:not_if])
  end
end
