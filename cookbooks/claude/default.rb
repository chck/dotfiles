case node[:platform]
when 'darwin'
  include_cookbook 'mise'
  execute 'brew install --cask claude' do
    not_if { File.directory?('/Applications/Claude.app') }
  end
  # The CLI is declared as npm:@anthropic-ai/claude-code in
  # config/mise/config.toml, not installed here: the `claude-code` cask lags the
  # npm channel by several patch versions, which gates features released behind a
  # minimum version (Opus 5.5 needs 2.1.280+). Every `claude plugins` call below
  # depends on that entry being installed, which `mise install` in
  # cookbooks/mise does.
  #
  # A machine still holding the cask keeps a /opt/homebrew/bin/claude that wins
  # over the mise shim. Remove it once, by hand:
  #   brew uninstall --cask claude-code
  # The npm package's native binary is installed as an optional dependency.
  # If its postinstall was skipped, the CLI remains a stub and cannot start.
  execute 'mise exec -- node "$(mise where npm:@anthropic-ai/claude-code)/node_modules/@anthropic-ai/claude-code/install.cjs" && mise exec -- claude --version >/dev/null' do
    not_if 'mise exec -- claude --version >/dev/null 2>&1'
  end

  # settings.json is read from ~/.config/claude/ (new path since Claude Code 1.x).
  # Claude Code writes machine-local values (autoMode, model, plugin state) into
  # whichever settings.json it loads, and there is no user-scope settings.local.json
  # to take them. So the file is merged, not linked: the keys tracked in
  # config/.claude/settings.json are applied and everything else stays live-only.
  claude_settings = File.join(dotfiles_root, 'config/.claude/settings.json')
  claude_settings_live = File.expand_path('~/.config/claude/settings.json')
  settings_sync = File.join(dotfiles_root, 'cookbooks/claude/settings-sync/sync_settings.py')
  settings_sync_command = %(python3 "#{settings_sync}" "#{claude_settings}" "#{claude_settings_live}")
  execute 'sync managed Claude Code settings' do
    command settings_sync_command
    not_if "#{settings_sync_command} --check"
  end
  # CLAUDE.md is shared with other coding agents as AGENTS.md
  dotfile ".claude/CLAUDE.md" do
    source "AGENTS.md"
  end
  # Language-specific rules, read on demand from the main AGENTS.md
  dotfile ".claude/python/AGENTS.md" do
    source "python/AGENTS.md"
  end
  dotfile ".claude/rust/AGENTS.md" do
    source "rust/AGENTS.md"
  end
  dotfile ".claude/javascript/AGENTS.md" do
    source "javascript/AGENTS.md"
  end

  # Personal skills are declared in config/apm/apm.yml as a local path and
  # deployed by the `apm install -g` below, same as the third-party ones. They
  # used to go through the "chck" marketplace plugin, which needed a marketplace
  # registration, a plugin install, and an rsync into the plugin cache directory
  # located by `find ... | head -1` on every run.

  # WakaTime for Claude Code (https://wakatime.com/claude-code): time tracking plugin.
  # settings.json already enables "claude-code-wakatime@wakatime": true.
  # The API key lives in ~/.wakatime.cfg (secret, not managed here) — the plugin
  # prompts for it on first run, and wakatime-cli self-installs to ~/.wakatime/.
  execute 'mise exec -- claude plugins marketplace add https://github.com/wakatime/claude-code-wakatime.git' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/known_marketplaces.json')
      File.exist?(f) && File.read(f).include?('"wakatime"')
    }
  end

  execute 'mise exec -- claude plugins install claude-code-wakatime@wakatime --scope user' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/installed_plugins.json')
      File.exist?(f) && File.read(f).include?('claude-code-wakatime@wakatime')
    }
  end

  # Third-party skills (ibelick/skills, anthropics/skills) are declared in
  # config/apm/apm.yml and deployed by apm, which is installed via mise, to
  # ~/.config/claude/skills/ for Claude Code and ~/.agents/skills/ for the other
  # agents — one directory per target declared in that manifest. This replaced
  # ibelick's install.sh, whose not_if guard meant upstream additions were never
  # picked up after the first run.
  #
  # Edit config/apm/apm.yml by hand. Do NOT run `apm install -g <package>`: it
  # rewrites the symlinked manifest and shows up as a diff in this repository.
  apm_manifest = File.join(dotfiles_root, 'config/apm/apm.yml')

  execute 'mkdir -p ~/.apm' do
    not_if 'test -d ~/.apm'
  end

  link File.expand_path('~/.apm/apm.yml') do
    to apm_manifest
    user node[:user]
    force true
  end
  personal_skills = File.join(dotfiles_root, 'config/.claude/plugins/chck/plugins/personal-skills')
  package_link = File.expand_path('~/.apm/personal-skills')
  if File.exist?(package_link) && !File.symlink?(package_link)
    raise "Cannot link #{package_link}. Move the existing file or directory aside and retry."
  end
  link package_link do
    to personal_skills
    user node[:user]
  end

  # Seed the lock on a machine that has none, so a fresh Mac resolves every
  # dependency to the commit recorded in the repository instead of to the latest.
  # A copy and not a symlink: apm rewrites the lock by replacing the file, even on
  # a run that changes nothing, so a symlink would be swapped for a real file on
  # the first install and the repository copy would go stale unnoticed. For the
  # same reason the seed step skips an existing lock. `apm-lock` (cookbooks/apm-lock)
  # runs the update and copies the lock back to config/apm/apm.lock.yaml.
  apm_lock = File.join(dotfiles_root, 'config/apm/apm.lock.yaml')

  execute "cp #{apm_lock} ~/.apm/apm.lock.yaml" do
    only_if "test -f #{apm_lock}"
    not_if 'test -f ~/.apm/apm.lock.yaml'
  end

  # Preserve existing pins and migrate the local path and its ownership records.
  old_package = '~/Works/github.com/chck/dotfiles/config/.claude/plugins/chck/plugins/personal-skills'
  execute 'migrate personal skills in the APM lock' do
    command %Q(OLD_PACKAGE='#{old_package}' perl -pi -e 's|\\Q$ENV{OLD_PACKAGE}\\E|~/.apm/personal-skills|g' ~/.apm/apm.lock.yaml)
    only_if "test ! -L ~/.apm/apm.lock.yaml && grep -Fq '#{old_package}' ~/.apm/apm.lock.yaml"
  end

  # Runs on every provision so newly declared skills are picked up. Goes through
  # `mise exec` because apm is a mise-managed shim and mitamae's /bin/sh does not
  # have the shim directory on PATH.
  #
  # `--only apm` keeps this run off the MCP config. Without it apm resolves the
  # MCP target set from `targets:` in the manifest and prunes context7 from
  # every runtime outside it, so a plain `apm install -g` — the redeploy command
  # in AGENTS.md — silently strips the server from Codex and Antigravity. The single
  # `--only mcp` run in cookbooks/codex is the one authority over MCP.
  execute 'mise exec -- apm install -g --only apm'

  # thedotmack/claude-mem: persistent memory plugin for Claude Code.
  execute 'mise exec -- claude plugins marketplace add https://github.com/thedotmack/claude-mem.git' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/known_marketplaces.json')
      File.exist?(f) && File.read(f).include?('"thedotmack"')
    }
  end

  execute 'mise exec -- claude plugins install claude-mem@thedotmack --scope user' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/installed_plugins.json')
      File.exist?(f) && File.read(f).include?('claude-mem@thedotmack')
    }
  end

  # cathrynlavery/diagram-design: editorial HTML/SVG diagram types, plus the
  # /export-diagram, /import-drawio, /import-mermaid, /profile and /doctor
  # commands. Installed as a plugin rather than an apm skill because apm deploys
  # skills/ only and would drop those commands.
  # settings.json already enables "diagram-design@diagram-design": true.
  # PNG export additionally needs Playwright (`pip install playwright &&
  # playwright install chromium`); HTML and SVG output need nothing.
  execute 'mise exec -- claude plugins marketplace add https://github.com/cathrynlavery/diagram-design.git' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/known_marketplaces.json')
      File.exist?(f) && File.read(f).include?('"diagram-design"')
    }
  end

  execute 'mise exec -- claude plugins install diagram-design@diagram-design --scope user' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/installed_plugins.json')
      File.exist?(f) && File.read(f).include?('diagram-design@diagram-design')
    }
  end

  # JuliusBrussee/caveman: ultra-compressed output mode. A SessionStart hook
  # injects the caveman style and a UserPromptSubmit hook tracks it, so code,
  # commands and errors stay byte-exact while prose drops to telegraph form.
  # Installed as a plugin rather than an apm skill because the hooks resolve
  # ${CLAUDE_PLUGIN_ROOT} and apm deploys skills/ only. The hooks shell out to
  # `node`, which mise provides (config/mise/config.toml).
  # Only the MIT plugin is installed here — not the BSL-1.1 `@caveman-ai/cli`
  # proxy, which would route every provider call through a local process.
  execute 'mise exec -- claude plugins marketplace add https://github.com/JuliusBrussee/caveman.git' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/known_marketplaces.json')
      File.exist?(f) && File.read(f).include?('"caveman"')
    }
  end

  execute 'mise exec -- claude plugins install caveman@caveman --scope user' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/installed_plugins.json')
      File.exist?(f) && File.read(f).include?('caveman@caveman')
    }
  end

  # ppgranger/token-saver: rewrites verbose command output before it enters the
  # context. Measured on `rg` output at -72% cost with the answer going from
  # wrong to right — a processor that reports a count beats making the model
  # count 641 lines by eye. It only acts on commands it recognises, so the win
  # is workload-shaped: `rg` hit, `uvx pytest` and `cat` did not.
  #
  # config/token-saver/config.json disables the two processors that can lose
  # data: `file_content` (truncates file reads; a 42% smaller context produced a
  # wrong answer in testing) and `generic` (the catch-all truncator).
  # `disabled_processors` is deliberately only honoured from the global config,
  # never from a repository, so it belongs here rather than in a project file.
  execute 'mise exec -- claude plugins marketplace add anthropics/claude-plugins-community' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/known_marketplaces.json')
      File.exist?(f) && File.read(f).include?('claude-plugins-community')
    }
  end

  execute 'mise exec -- claude plugins install token-saver --scope user' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/installed_plugins.json')
      File.exist?(f) && File.read(f).include?('token-saver@claude-community')
    }
  end

  dotfile 'config.json' do
    source 'token-saver/config.json'
    destination "#{ENV['HOME']}/.token-saver"
  end

  # Language servers. Each one adds 31 tokens to the startup payload — the
  # cheapest entry measured across 32 plugins — and earns it by letting the
  # agent jump to a definition instead of pulling a whole file into a context
  # that is re-read every turn. Declared here because `claude plugins install`
  # rewrites settings.json, which is merged from the tracked file.
  #
  # The marketplace is registered explicitly: a fresh machine lists the built-in
  # one as `anthropic-plugin-directory`, so `claude-plugins-official` does not
  # exist until it is added. It is then refreshed before each install, because a
  # copy cloned earlier can predate these plugins and install fails with
  # `Plugin ... not found in marketplace`.
  execute 'mise exec -- claude plugins marketplace add anthropics/claude-plugins-official' do
    not_if {
      f = File.expand_path('~/.config/claude/plugins/known_marketplaces.json')
      File.exist?(f) && File.read(f).include?('"claude-plugins-official"')
    }
  end

  ['pyright-lsp', 'typescript-lsp'].each do |lsp|
    execute "mise exec -- claude plugins marketplace update claude-plugins-official && mise exec -- claude plugins install #{lsp}@claude-plugins-official --scope user" do
      not_if {
        f = File.expand_path('~/.config/claude/plugins/installed_plugins.json')
        File.exist?(f) && File.read(f).include?("#{lsp}@claude-plugins-official")
      }
    end
  end

  # headroom is not in the apm MCP registry, so apm cannot deploy it and it is
  # registered with the claude CLI directly. `uvx` comes from the uv that
  # cookbooks/mise installs; without it the server fails with
  # "Executable not found in $PATH: uvx". User scope writes ~/.claude.json.
  execute %q(mise exec -- claude mcp add --scope user headroom -- uvx --from 'headroom-ai[all]' headroom mcp serve) do
    not_if 'mise exec -- claude mcp get headroom >/dev/null 2>&1'
  end

  # Habitify is not in the apm MCP registry either. It is a remote server that
  # signs in with OAuth, so no token lands in this repo; run `/mcp` in Claude
  # Code once to authorize it. Codex and opencode carry the same URL in their
  # own config files.
  execute 'mise exec -- claude mcp add --scope user --transport http habitify https://mcp.habitify.me/mcp' do
    not_if 'mise exec -- claude mcp get habitify >/dev/null 2>&1'
  end

  # Shared MCP servers are declared in config/apm/apm.yml alongside the skills,
  # and deployed by cookbooks/codex in a single run covering claude, agy and
  # codex. It belongs there because that recipe puts ~/.codex/config.toml in
  # place first, and apm would otherwise create the file itself.
  #
  # agy and codex are deliberately absent from that manifest's `targets:` — a
  # full target also copies every skill into ~/.gemini/ or ~/.codex/, which
  # neither CLI reads.
else
  raise NotImplementedError
end

execute '''cat <<EOF >> ~/.zsh/lib/aliases.zsh
# claude
alias c="claude"
EOF
''' do
  not_if { File.exist?(File.expand_path('~/.zsh/lib/aliases.zsh')) && File.read(File.expand_path('~/.zsh/lib/aliases.zsh')).include?('alias c="claude"') }
end
