case node[:platform]
when 'darwin'
  include_cookbook 'mise'
  # Reuses the plugin marketplace checkouts created by cookbooks/claude.
  include_cookbook 'claude'
  include_cookbook 'jq'
  execute 'brew install --cask antigravity' do
    not_if 'test -d /Applications/Antigravity.app/'
  end
  execute 'brew install --cask google-gemini' do
    not_if 'test -d /Applications/Gemini.app/'
  end
  # The CLI is declared as agy in config/mise/config.toml (Antigravity CLI,
  # via mise's aqua backend). Gemini CLI is retired upstream and brew's
  # gemini-cli formula is deprecated, so neither is installed.
  dotfile "AGENTS.md" do
    destination "#{ENV['HOME']}/.gemini"
  end
  # Language-specific rules, read on demand from the main AGENTS.md
  dotfile "python/AGENTS.md" do
    destination "#{ENV['HOME']}/.gemini"
  end
  dotfile "rust/AGENTS.md" do
    destination "#{ENV['HOME']}/.gemini"
  end

  # MCP servers in ~/.gemini/config/mcp_config.json:
  # - context7 is declared once in config/apm/apm.yml and written by
  #   cookbooks/codex (`apm install -g --only mcp --target claude,agy,codex`),
  #   which preserves unmanaged entries in mcp_config.json.
  # - headroom is not in the apm MCP registry, and notion resolves there to an
  #   unrelated token-file stdio package that blocks non-interactive runs, so
  #   both are registered with `agy mcp add`.
  # - habitify is deliberately omitted here: `mcp.habitify.me` delegates OAuth
  #   to `account.habitify.me` and returns 404 for both path-scoped
  #   `/.well-known/oauth-protected-resource/mcp` and
  #   `/.well-known/oauth-authorization-server`, so Antigravity's built-in HTTP
  #   MCP client fails `initialize` with `Unauthorized`. Claude and Codex cover it.
  # - Notion is added here for Antigravity only: Claude Code already connects
  #   through the claude.ai Notion account connector, and Codex exposes Notion
  #   through ChatGPT's codex_apps connector (`apps = true`), so adding a
  #   second MCP registration there would duplicate the server.
  # - OAuth runs per client: sign in once with `/mcp` in Antigravity for
  #   notion; no token is stored in this repository.
  agy_mcp_config = "$HOME/.gemini/config/mcp_config.json"

  execute %q(mise exec -- agy mcp add headroom -- uvx --from 'headroom-ai[all]' headroom mcp serve) do
    not_if %(jq -e '.mcpServers.headroom.command == "uvx" and .mcpServers.headroom.args == ["--from", "headroom-ai[all]", "headroom", "mcp", "serve"]' "#{agy_mcp_config}" >/dev/null 2>&1)
  end

  execute 'mise exec -- agy mcp add notion https://mcp.notion.com/mcp' do
    not_if %(jq -e '(.mcpServers.notion.url // .mcpServers.notion.serverUrl) == "https://mcp.notion.com/mcp"' "#{agy_mcp_config}" >/dev/null 2>&1)
  end

  # Plugins in ~/.gemini/config/plugins/, aligned with Claude Code and Codex.
  # `agy plugin install <dir>` works offline without a prior `agy login`, and
  # `agy plugin list --json` includes disabled plugins so user toggles survive.
  #
  # Deliberately absent:
  # - pyright-lsp, typescript-lsp, rust-analyzer-lsp: configure Claude Code's
  #   built-in LSP client (`lspServers`), which Antigravity does not use.
  # - claude-code-wakatime / codex-cli-wakatime: hook-only plugins coupled to
  #   Claude Code and Codex hook stdin/transcript schemas; WakaTime publishes
  #   no Antigravity plugin.
  # - token-saver: its PreToolUse hook exits unless `tool_name == "Bash"`
  #   (Antigravity sends `toolCall.name == "run_command"` with `CommandLine`),
  #   its SessionStart hook emits a flat `systemMessage` string rejected by
  #   Antigravity's strict `injectSteps` protojson parser, and its bundled
  #   `antigravity/` directory targets retired Gemini CLI (`AfterTool`).
  # - commit-commands: APM already deploys `commit`, `commit-push-pr` and
  #   `clean_gone` from `personal-skills` into `~/.agents/skills/`, which
  #   Antigravity discovers globally without Claude-only `!` inline commands.
  claude_config = "#{ENV['HOME']}/.config/claude"
  claude_marketplaces = File.join(claude_config, 'plugins/marketplaces')

  plugin_installed = lambda do |name|
    %(mise exec -- agy plugin list --json | jq -e 'any(.[]; .name == "#{name}")' >/dev/null)
  end

  # claude-mem's native Antigravity installer stages `~/.gemini/config/plugins/claude-mem`
  # with lifecycle hooks, `mem-search` skill, and its MCP server (`claude-mem`,
  # equivalent to `mcp-search` in Claude/Codex, tagged with
  # CLAUDE_MEM_PLATFORM_SOURCE=antigravity-cli) sharing ~/.claude-mem/claude-mem.db.
  memory_sync = %(CLAUDE_CONFIG_DIR="#{claude_config}" mise exec -- sh "#{dotfiles_root}/cookbooks/gemini/claude-mem.sh")
  execute 'share Claude Code and Antigravity memory' do
    command memory_sync
    not_if "#{memory_sync} --check"
  end

  # Caveman's own `--only antigravity-cli` target builds a clean Antigravity
  # plugin (`rules/AGENTS.md` + supported skills); passing the raw repository
  # root to `agy plugin install` fails validation on Claude-only `haiku` agents.
  execute %(mise exec -- node "#{claude_marketplaces}/caveman/installer/install.js" --only antigravity-cli --non-interactive --no-color) do
    not_if plugin_installed.call('caveman')
  end

  # Local plugin directories already cloned by cookbooks/claude. Unlike Codex,
  # Antigravity does not bundle skill-creator built-in, so it is installed here.
  {
    'diagram-design' => File.join(claude_marketplaces, 'diagram-design'),
    'skill-creator' => File.join(claude_marketplaces, 'claude-plugins-official/plugins/skill-creator'),
    'terraform' => File.join(claude_marketplaces, 'claude-plugins-official/external_plugins/terraform'),
  }.each do |name, source_dir|
    execute %(mise exec -- agy plugin install "#{source_dir}") do
      not_if plugin_installed.call(name)
    end
  end

  # External plugins referenced by URL in claude-plugins-official (not checked
  # into that marketplace repository itself). Both ship `.antigravity-plugin/plugin.json`;
  # slack also ships `scripts/antigravity.py` to stage only its Antigravity files.
  {
    'superpowers' => 'https://github.com/obra/superpowers.git',
    'slack' => 'https://github.com/slackapi/slack-mcp-plugin.git',
  }.each do |name, repo_url|
    execute "install #{name} Antigravity plugin" do
      command %(tmp=$(mktemp -d) && trap 'rm -rf "$tmp"' EXIT && GIT_TERMINAL_PROMPT=0 git clone --depth 1 --quiet #{repo_url} "$tmp/#{name}" && if [ -f "$tmp/#{name}/scripts/antigravity.py" ]; then (cd "$tmp/#{name}" && mise exec -- python3 scripts/antigravity.py install); else mise exec -- agy plugin install "$tmp/#{name}"; fi)
      not_if plugin_installed.call(name)
    end
  end
else
  raise NotImplementedError
end
