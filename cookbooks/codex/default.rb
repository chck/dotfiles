case node[:platform]
when 'darwin'
  include_cookbook 'mise'
  # The ~/.apm/apm.yml symlink the MCP step below reads is created by
  # cookbooks/claude, so this recipe pulls it in rather than relying on the
  # order of the darwin role.
  include_cookbook 'claude'
  include_cookbook 'jq'
  execute 'brew install --cask chatgpt' do
    not_if 'test -d /Applications/ChatGPT.app/'
  end
  # The CLI is declared as npm:@openai/codex in config/mise/config.toml. The
  # backend is spelled out there because a bare `codex` entry resolves through
  # mise's aqua backend, which tracks a separate alpha release stream.

  # Codex reads its user-wide files from ~/.codex (or $CODEX_HOME), and its
  # global instructions file is AGENTS.md there — the same file every other
  # agent here gets.
  codex_config = "#{ENV['HOME']}/.codex"
  # Keep Codex-owned state local; merge only keys declared in the tracked file.
  directory codex_config do
    user node[:user]
    mode '755'
  end

  codex_config_file = File.join(codex_config, 'config.toml')
  tracked_config_file = File.join(dotfiles_root, 'config/codex/config.toml')
  removal_file = File.join(dotfiles_root, 'config/codex/remove-keys.toml')
  sync_project = File.join(dotfiles_root, 'cookbooks/codex/config-sync')
  sync_command = %(mise exec -- uv run --locked --no-dev --project "#{sync_project}" python "#{sync_project}/src/sync_config.py" "#{tracked_config_file}" "#{removal_file}" "#{codex_config_file}")

  # The check reports key names only, never local values. The writer preserves
  # unknown keys/comments and converts legacy symlinks without touching their source.
  execute 'sync managed Codex settings' do
    command sync_command
    not_if "#{sync_command} --check"
  end

  # `codex -p yolo` layers this file over config.toml: no sandbox, no approvals.
  # Codex writes trust levels (with absolute paths) and hook hashes into the
  # profile file it loads, so it is merged like config.toml rather than linked:
  # local state stays in ~/.codex/yolo.config.toml and never reaches the repo.
  # The shared removal list applies to both files.
  codex_yolo_file = File.join(codex_config, 'yolo.config.toml')
  tracked_yolo_file = File.join(dotfiles_root, 'config/codex/yolo.config.toml')
  yolo_sync_command = %(mise exec -- uv run --locked --no-dev --project "#{sync_project}" python "#{sync_project}/src/sync_config.py" "#{tracked_yolo_file}" "#{removal_file}" "#{codex_yolo_file}")

  execute 'sync managed Codex yolo profile' do
    command yolo_sync_command
    not_if "#{yolo_sync_command} --check"
  end

  dotfile 'AGENTS.md' do
    destination codex_config
  end
  # Language-specific rules, read on demand from the main AGENTS.md. Codex has
  # no import directive: discovery is positional (the global file, then one per
  # directory from project root down to cwd), so these are reached only because
  # AGENTS.md tells the agent to open them.
  dotfile 'python/AGENTS.md' do
    destination codex_config
  end
  dotfile 'rust/AGENTS.md' do
    destination codex_config
  end
  dotfile 'javascript/AGENTS.md' do
    destination codex_config
  end

  # Every Codex command below pins CODEX_HOME for the same reason the MCP
  # deploy does: a launcher that exports its own (Orca does) otherwise takes
  # both the install and the `not_if` that guards it, so ~/.codex stays empty
  # while the guard reports the plugin as present.
  codex_cli = %(CODEX_HOME="#{codex_config}" mise exec -- codex)

  # The personal skill source is also a Claude Code marketplace plugin. Codex
  # can consume the same package from a local marketplace, so the skill
  # definitions stay in one place instead of being copied into a Codex-only
  # tree. The apm deployment remains for other agents that use ~/.agents/skills.
  codex_marketplace = File.join(dotfiles_root, 'config/.claude/plugins/chck')
  execute "#{codex_cli} plugin marketplace add #{codex_marketplace}" do
    not_if {
      `#{codex_cli} plugin marketplace list --json 2>/dev/null`.include?(codex_marketplace)
    }
  end

  # Query only the target marketplace: listing all plugins can wait on unrelated
  # remote catalogs, blocking every install guard and the rest of provisioning.
  execute "#{codex_cli} plugin add personal-skills@chck" do
    not_if {
      `#{codex_cli} plugin list --marketplace chck 2>/dev/null`.include?('personal-skills@chck')
    }
  end

  # WakaTime's official Codex plugin records prompts and file-edit events while
  # reusing the standard ~/.wakatime.cfg configuration.
  execute "#{codex_cli} plugin marketplace add wakatime/codex-cli-wakatime" do
    not_if {
      `#{codex_cli} plugin marketplace list --json 2>/dev/null`.include?('https://github.com/wakatime/codex-cli-wakatime.git')
    }
  end

  execute "#{codex_cli} plugin add codex-cli-wakatime@wakatime" do
    not_if {
      `#{codex_cli} plugin list --marketplace wakatime 2>/dev/null`.include?('codex-cli-wakatime@wakatime')
    }
  end

  # Diagram Design publishes a native Codex plugin with the same diagram
  # skills and commands as its Claude Code plugin.
  execute "#{codex_cli} plugin marketplace add cathrynlavery/diagram-design" do
    not_if {
      `#{codex_cli} plugin marketplace list --json 2>/dev/null`.include?('https://github.com/cathrynlavery/diagram-design.git')
    }
  end

  execute "#{codex_cli} plugin add diagram-design@diagram-design" do
    not_if {
      `#{codex_cli} plugin list --marketplace diagram-design 2>/dev/null`.include?('diagram-design@diagram-design')
    }
  end

  # Plugins Claude Code also runs, registered here so the same task finds the
  # same commands and skills whichever agent starts it. Codex reads a
  # `.claude-plugin` marketplace directly, so a plugin needs no Codex-specific
  # manifest to be shared — `.codex-plugin` only changes which files it picks.
  #
  # Deliberately absent: the language-server plugins (pyright, typescript,
  # rust-analyzer), which configure Claude Code's own LSP client and have no
  # Codex counterpart, and context7, whose MCP server reaches Codex through
  # config/apm/apm.yml instead.
  #
  # claude-mem's marketplace names itself `claude-mem-local`, so its plugin is
  # addressed that way rather than by the repository owner.
  #
  # token-saver is registered for parity, but does nothing here yet: its
  # PreToolUse hook returns early unless `tool_name` is `Bash`, and Codex names
  # its shell tool `shell` and passes the command as an array rather than a
  # string. It compresses output on the Claude Code side only until upstream
  # handles that shape.
  {
    'anthropics/claude-plugins-official' => 'https://github.com/anthropics/claude-plugins-official.git',
    'JuliusBrussee/caveman' => 'https://github.com/JuliusBrussee/caveman.git',
    'thedotmack/claude-mem' => 'https://github.com/thedotmack/claude-mem.git',
    'anthropics/claude-plugins-community' => 'https://github.com/anthropics/claude-plugins-community.git',
  }.each do |source, url|
    execute "#{codex_cli} plugin marketplace add #{source}" do
      not_if {
        `#{codex_cli} plugin marketplace list --json 2>/dev/null`.include?(url)
      }
    end
  end

  %w[
    superpowers@claude-plugins-official
    commit-commands@claude-plugins-official
    skill-creator@claude-plugins-official
    slack@claude-plugins-official
    terraform@claude-plugins-official
    caveman@caveman
    claude-mem@claude-mem-local
    token-saver@claude-community
  ].each do |plugin|
    execute "#{codex_cli} plugin add #{plugin}" do
      not_if {
        `#{codex_cli} plugin list --marketplace #{plugin.split('@').last} 2>/dev/null`.include?(plugin)
      }
    end
  end

  # Shared MCP servers are declared once in config/apm/apm.yml and written to
  # every agent's native config by this single run.
  #
  # Run after managed settings have been merged into ~/.codex/config.toml.
  # The sync preserves the MCP tables owned by apm.
  #
  # Every target goes in one run. apm treats `--target` as the authoritative
  # runtime set and prunes the servers of every runtime outside it, so two runs
  # delete each other's work — claude is named for that reason, even though
  # config/apm/apm.yml already targets it. `--target a --target b` keeps only
  # the last flag, so the list has to be comma-separated.
  #
  # CODEX_HOME is pinned because Codex resolves its home from that variable, and
  # a launcher that exports its own (Orca does) otherwise takes the block while
  # ~/.codex/config.toml stays empty and apm still reports success.
  execute 'CODEX_HOME="$HOME/.codex" mise exec -- apm install -g --only mcp --target claude,agy,codex'

  # apm can write registry metadata that Codex rejects (context7.id). Apply
  # the removal policy again after deployment so it cannot restore that key.
  execute 'remove unsupported Codex settings after MCP deployment' do
    command sync_command
    not_if "#{sync_command} --check"
  end

  # apm's agy target still writes Gemini CLI's `httpUrl` key, while Antigravity
  # only accepts `url` (or `serverUrl`) for Streamable HTTP MCP servers.
  agy_mcp_config = "$HOME/.gemini/config/mcp_config.json"
  execute 'normalize Antigravity MCP HTTP URL key' do
    command %(umask 077 && tmp=$(mktemp "#{agy_mcp_config}.XXXXXX") && trap 'rm -f "$tmp"' EXIT && jq '.mcpServers |= with_entries(if (.value | type) == "object" and (.value | has("httpUrl")) then .value |= ((if has("url") then . else . + {url: .httpUrl} end) | del(.httpUrl)) else . end)' "#{agy_mcp_config}" > "$tmp" && mv "$tmp" "#{agy_mcp_config}")
    not_if %(jq -e '[(.mcpServers // {})[] | objects | select(has("httpUrl"))] | length == 0' "#{agy_mcp_config}" >/dev/null 2>&1)
  end

  # Fails the provision when the deploy above reports success without writing
  # the block. grep, not rg: cookbooks/ripgrep is included after this recipe in
  # the darwin role, so rg does not exist yet on a fresh machine.
  execute 'verify Codex MCP configuration' do
    command 'test -f "$HOME/.codex/config.toml" && grep -q "^\\[mcp_servers\\." "$HOME/.codex/config.toml"'
  end
else
  raise NotImplementedError
end

execute '''cat <<EOF >> ~/.zsh/lib/aliases.zsh
# codex
alias x="codex"
EOF
''' do
  not_if { File.exist?(File.expand_path('~/.zsh/lib/aliases.zsh')) && File.read(File.expand_path('~/.zsh/lib/aliases.zsh')).include?('alias x="codex"') }
end
