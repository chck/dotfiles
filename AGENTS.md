# Agent Instructions

Repository-local rules for this dotfiles repo. These override the global
instructions deployed from `config/AGENTS.md`.

## What this repo is

`./install.sh` provisions a whole machine from scratch: one mitamae run over
every cookbook in the platform role, into a public repository. Two invariants
follow.

**Idempotent at OS scope.** Every apply re-runs every recipe, so one that works
the first time but duplicates or fails the second takes the whole role down with
it, not just its own cookbook. Guard installs with `not_if` / `only_if`, guard
appends with a `grep` for a unique string, and never `sed -i` a tracked file
unconditionally. Check with `./install.sh -n`, and make sure a second apply
changes nothing. A few `execute` blocks deliberately run every time
(`apm install -g --only apm`, `mise install`); they are safe only because those commands are
themselves idempotent, so keep any new unguarded command in that class.

**Public.** Before committing, read the diff for anything that should not be
published — not only credentials, but anything that identifies this machine or
its owner beyond what already is: tokens and API keys, licence codes, internal
hostnames and URLs, MAC or Bluetooth device addresses, hardware serials, other
users' absolute paths. Machine-specific values belong in the local override each
tool already has (`~/.config/mise/conf.d/*.toml`, `~/.zshrc.local`,
`~/.wakatime.cfg`), referenced by a comment rather than by value. The hooks run both Gitleaks and `detect-private-key`. Review the diff manually
for identifiers and credentials that automated checks can miss.

Before adding an app, tool, skill, MCP server or plugin, follow the
`add-cookbook` skill's pre-addition conflict check, including additions managed
directly through APM or mise that need no cookbook.

## The one rule that matters

`config/` is the source. Everything under `$HOME` is a deployed artifact.

Before editing any config file, resolve which side you are on. Editing the live
path is either invisible (it is a symlink into this repo, so the edit silently
becomes an uncommitted change here) or discarded (it is a copy, so the next
provision overwrites it). Neither failure surfaces as an error.

### Reverse lookup: live path → source

```shell
ls -l <live-path>                     # symlink? the target is the source
rg -n '<basename>' cookbooks/ config/apm/apm.yml   # otherwise find who deploys it
```

Never conclude a file is untracked from `git -C <dir-under-$HOME> rev-parse`.
Search this repository instead — most of `$HOME`'s config originates here.

## Deploy mechanisms

| Mechanism | Source | Live path | Semantics |
|-----------|--------|-----------|-----------|
| `dotfile` / `link` in cookbooks | `config/<name>` | `$HOME/...` | **symlink** |
| apm (personal skills) | `config/.claude/plugins/chck/plugins/personal-skills/skills/<name>/` | `~/.agents/plugins/personal-skills/skills/<name>/` (Claude Code plugin) and `~/.agents/skills/<name>/` | **copy** |
| apm (standalone skills) | dependencies in `config/apm/apm.yml` | `~/.config/claude/skills/<name>/` and `~/.agents/skills/<name>/` | **copy** |
| mise (`config/mise/config.toml`) | tracked, symlinked | `~/.config/mise/config.toml` | symlink |
| `execute` merge in `cookbooks/codex` | `config/codex/{config,yolo.config}.toml` | `~/.codex/{config,yolo.config}.toml` | **merge managed keys on every apply** |
| `execute` merge in `cookbooks/claude` | `config/.claude/settings.json` | `~/.config/claude/settings.json` | **merge tracked keys on every apply** |
| `gh skill` in `cookbooks/private-skills` | `~/.config/dotfiles/private-skills` (untracked list) | `~/.config/claude/skills/<name>/` and `~/.agents/skills/<name>/` | **copy** |
| Homebrew / cargo / `github_binary` | cookbook recipe | — | installs only |
| LaunchAgent | `config/ollama/*.plist`, `config/headroom/*.plist` | `~/Library/LaunchAgents/` | symlink + `launchctl bootstrap` |

A LaunchAgent is how a GUI app gets configuration it cannot read from the shell.
Ollama.app spawns its server as a child process, so `~/.zshrc` never reaches it;
only the launchd user session does. `launchctl bootstrap` is guarded by
`launchctl print`, and the app must be restarted before new values take effect.

Use `with-headroom claude`, `with-headroom codex` or `with-headroom opencode`
to route one session through the local proxy. The wrapper checks readiness
before launching and exits if the proxy is down. OpenCode uses a private
server and routes only Ollama through the proxy. Other providers keep their
own endpoints. Keep Ollama's origin in the plist's `HEADROOM_ALLOWED_BASE_URLS`.

See [Orca terminal launch settings](cookbooks/headroom/README.md) for per-agent defaults.

For machines that applied the earlier proxy defaults, remove only the
`env.ANTHROPIC_BASE_URL` and `openai_base_url` overrides pointing at
`127.0.0.1:8787` from the live Claude and Codex settings. The merge preserves
keys that are no longer managed. Check shell overrides as well.

The symlink/copy distinction is the trap:

- **Symlinked** (`config/karabiner/`, `config/AGENTS.md`, `config/.zsh/`, …) —
  editing the live path edits a tracked file. Valid, but check `git status`
  afterwards; the change is real and needs a commit.
- **Copied** — apm overwrites deployed copies. For personal skills edit
  `config/.claude/plugins/chck/plugins/personal-skills/skills/<name>/SKILL.md`,
  then redeploy. No version bump in `apm.yml` / `plugin.json` is needed.
- **Merged** (`config/codex/config.toml`) — every apply synchronizes the keys
  declared in the source, preserving Codex-owned state and machine-local keys.
  Edit the source, then apply from the main checkout. To retire a key, remove it
  from the source and add its component path to `config/codex/remove-keys.toml`.
  Removing it from the source alone releases management without deleting it live.

For Claude Code, check the `personal-skills@apm-…` entry in `claude plugin list`
for its status and `Read from` path. Codex also lists the local marketplace
package via `codex plugin list --marketplace chck`. Check its installation status
separately from the copy in `~/.agents/skills/`.

`~/.claude/plugins/marketplaces/chck/` and `~/.claude/plugins/cache/chck/` hold
retired copies of the same skills. They are not the source; do not edit them.

### Which Claude Code directory is live

`config/.zsh/lib/apps.zsh` exports `CLAUDE_CONFIG_DIR=$XDG_CONFIG_HOME/claude`,
so settings, plugins and MCP state are read from `~/.config/claude/` and nothing
under `~/.claude/settings*.json` is loaded. The one file still read from
`~/.claude/` is `CLAUDE.md`: the user memory path is fixed, which is why
`cookbooks/claude` links it there.

`~/.config/claude/settings.json` is a regular file, not a link. Claude Code has no
user-scope `settings.local.json` (only `.claude/settings.local.json` per project),
and it writes machine-local values — `autoMode`, `model`, hook blocks, `env` — into
whichever `settings.json` it loads. `cookbooks/claude` therefore merges the keys of
the tracked, public `config/.claude/settings.json` into the live file on every apply
(`cookbooks/claude/settings-sync/sync_settings.py`) and keeps every other live key.
Dicts merge per key; arrays and scalars are replaced whole. Keep the tracked file to
shared preferences and `enabledPlugins`; put nothing in it that names a private org,
project or account. Removing a key from the tracked file releases it without deleting
it live.

## Commands

This repo has no `Makefile.toml` — the global `makers` convention does not apply.

```shell
./install.sh -n   # dry run; always do this before applying
./install.sh      # apply
mise exec -- apm install -g --only apm    # redeploy skills
CODEX_HOME="$HOME/.codex" mise exec -- apm install -g --only mcp --target claude,agy,codex
```

Keep all MCP targets in one invocation. A bare `apm install -g` uses the skill
targets and can prune MCP registrations from Codex and Antigravity.

**Apply only from the main checkout, never from a worktree.** `dotfile` / `link`
resolve their source against the repository the run starts in, so applying from
`.worktrees/<branch>` or an Orca workspace repoints every deployed symlink — the
four `AGENTS.md` links, `~/.zsh`, `config/karabiner/`, the LaunchAgents — at a
directory that is deleted when the worktree is. A dry run from a worktree is safe
and reports the repointing as a pending change; read those lines as the signal to
apply elsewhere, not as drift to fix:

```
link[/Users/…/.codex/AGENTS.md] to will change from '…/dotfiles/config/AGENTS.md'
  to '…/orca/workspaces/dotfiles/<name>/config/AGENTS.md'
```

## Role file layout

`roles/darwin/default.rb` is grouped by purpose under `# --- <section> ---`
comments, ordered by how early a tool is wanted on a fresh machine. A new
`include_cookbook` line goes in its section, not at the end of the file; reading
that one file is the whole lookup, so no cookbook carries a category comment of
its own.

Order does not express dependency. A cookbook that needs another one includes it
itself — `include_cookbook 'mas'` at the top of a Mac App Store recipe,
`include_cookbook 'rust'` in a `cargo` one, `include_cookbook 'mise'` in one that
shells out to `mise exec`. `include_recipe` is idempotent in mitamae, so the
included recipe still runs exactly once however many recipes ask for it.

`zsh` is the exception and stays first: cookbooks append to `~/.zsh/lib/*.zsh`
through the symlink it creates, and appending before that link exists writes a
real file where the link belongs.

## Files a tool owns

Do not reformat or hand-restructure these; the owning app rewrites them in its
own format, and pre-commit already excludes them:

- `config/karabiner/karabiner.json` — Karabiner-Elements
- `config/settings.json` — Zed (JSONC, so it is excluded from JSON hooks)
- `config/otty/config.toml` — Otty. It saves by replacing the file, which
  destroys the symlink, so the live copy drifts. Re-import from
  `~/.config/otty/config.toml` and recreate the link rather than editing here.
  Otty also repeats `open-with-app` per entry, which is not valid TOML.
- `config/codex/config.toml` — Codex. It writes its own state into whichever
  config file it loads: `[marketplaces.*]` and `[plugins.*]` entries carrying
  absolute paths, `[hooks.state.*]` trust hashes, `[projects.*]` trust levels,
  `[tui.*]` counters. That is why `cookbooks/codex` merges managed keys instead of linking
  it; keep this file to shared settings, with local state only in the live file.
- `config/codex/yolo.config.toml` — Codex, same writer and same merge: `cookbooks/codex`
  syncs its keys into `~/.codex/yolo.config.toml`, so `[projects.*]` trust levels,
  `[hooks.state.*]` hashes and model choices stay in the live file only.
  Keep this file to shared settings.
- `config/.zsh/lib/{aliases,apps}.zsh` — appended to by cookbooks through the
  `~/.zsh` symlink; add new entries at the tail, do not reorder

Never write `mise use --global` or `apm install -g <package>` in a cookbook.
Both rewrite a symlinked, tracked file and surface as a diff here.

## Further reading

- `.github/CONTRIBUTING.md` — install-method decision table, adding a
  mise tool / apm skill / MCP server, what may be committed, pre-commit hooks
- `/add-cookbook` skill — per-method cookbook templates and idempotency rules
- `README.md` — setup and layout

## Before committing

Run `./install.sh -n` for cookbook changes. After deployment, verify symlinks
with `ls -l <live-path>` and compare each deployed skill with its source using
`diff -ru`. Both apm and mitamae can report success while deploying nothing.
