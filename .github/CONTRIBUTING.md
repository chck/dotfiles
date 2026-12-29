# Contributing

## Prerequisites

- macOS
- [Homebrew](https://brew.sh/)
- Git

## Setup

```shell
git clone --recursive https://github.com/chck/dotfiles.git
cd dotfiles
```

### pre-commit hooks

```shell
mise install pre-commit
pre-commit install
```

## Development

### Dry-run before applying

```shell
./install.sh -n
```

### Apply changes

```shell
./install.sh
```

## Adding a new cookbook

1. Create the cookbook directory and recipe:

```shell
mkdir cookbooks/:app_name
$EDITOR cookbooks/:app_name/default.rb
```

2. Register it in the role for your platform:

```shell
$EDITOR roles/$(uname)/default.rb
```

### Cookbook structure

```
cookbooks/:app_name/
└── default.rb   # mitamae recipe
```

Refer to existing cookbooks (e.g. `cookbooks/bat/`, `cookbooks/awscli/`) as examples.

## Choosing an install method

| Method | Use for |
|--------|---------|
| apm | Agent skills and MCP servers |
| `brew install --cask` or `mas` | GUI applications |
| `brew install` | CLI tools not in the mise registry, and build dependencies (openssl, cmake, pkg-config) |
| mise | Language runtimes, anything whose version you want to control, and any CLI in `mise registry` |
| `cargo` | `cargo-*` subcommands and crates that should track the Rust toolchain |
| `github_binary` | One-off binaries available in no registry |

Use APM for skills and MCP servers, Homebrew Cask or mas for GUI apps,
and mise for CLIs when available. Use a cookbook for tools that require
custom setup or a different installer. Check existing declarations first
to avoid installing the same tool twice.

A package published as a Claude Code **plugin** still goes to apm when it ships
skills and nothing else — apm deploys it to `~/.agents/skills/` as well, so codex
and the other agents get it too, which the plugin system cannot do.
`mattpocock/skills` is carried that way.

Reach for the plugin system only when the package carries something apm drops.
apm deploys `skills/` alone, so a plugin's commands and hooks are lost:
diagram-design's `/export-diagram` and `/doctor`, caveman's `${CLAUDE_PLUGIN_ROOT}`
hooks. The same applies to a package runtime — claude-mem builds from npm, and
claude-code-wakatime shells out to a self-installing `wakatime-cli`. Those are
registered by `cookbooks/claude`.

aqua is installed by `cookbooks/aqua` but manages no packages here on purpose.
Its strength is per-repository pinning with checksum verification, which does not
fit a repo whose job is building one global environment. Use it inside individual
project repositories; keep dotfiles' global tools in mise.

### Keeping the agents in parity

The same task should find the same environment whichever agent starts it, so the
install method is chosen by how far the package reaches, not by which agent
happened to ask for it.

| The package ships | Install with | Reaches |
|-------------------|--------------|---------|
| skills only | apm | `~/.config/claude/skills/` and `~/.agents/skills/`, which Codex reads as well |
| an MCP server | apm's `mcp:` block | `claude,agy,codex` in one run |
| commands, hooks or subagents | the plugin system, registered on **both** sides | whichever runtimes the plugin is added to |
| skills from a repository this repository may not name | `cookbooks/private-skills` | the same two skill directories apm writes |

A plugin does not need a `.codex-plugin` manifest to be shared. Codex reads a
`.claude-plugin` marketplace directly — `anthropics/claude-plugins-official`,
`JuliusBrussee/caveman` and `thedotmack/claude-mem` all install into Codex from
the same repository Claude Code uses, and a `.codex-plugin` only changes which files
Codex picks out of the package. So a plugin added on one side is a gap on the
other until it is added there too, never a limitation.

The two sides are declared in different files, which is where they drift apart:
Declare shared Claude plugin settings in `config/.claude/settings.json`
and Codex installations in `cookbooks/codex/default.rb`. The Claude cookbook
merges tracked settings into the live file, preserving machine-local keys.

Single-runtime is a last resort, and worth stating in the recipe when it happens.
The language-server plugins (pyright, typescript, rust-analyzer) configure Claude
Code's own LSP client and have no Codex counterpart; `cookbooks/codex` names them
as deliberately absent rather than leaving the omission to be rediscovered.

That gap stays open on purpose. An LSP-backed MCP server (serena) would close it
for every agent at once, but it was measured at +1,814 tokens of startup load
against a benefit that the same measurement failed to observe at all — across 51
transcripts the agent never called an LSP or serena tool, reaching for plain file
reads instead, while the Claude-side plugins cost +31. Closing a gap in a
capability nothing calls buys startup load and no parity. Reconsider once a run
that forbids whole-file reads shows the tools actually being used.

Do not install the same MCP server twice. A server that apm already deploys is
live in Codex and Claude both, and adding the plugin that bundles it registers it
a second time under the same name.

### Adding a mise-managed tool

Add one line to `config/mise/config.toml`. Do **not** write `mise use --global`
in a cookbook: that file is symlinked to `~/.config/mise/config.toml`, so the
command would rewrite a tracked file and show up as a diff.

For the same reason every entry stays on `"latest"` — the `up` alias runs
`mise up --bump`, which rewrites pinned versions in place.

### Adding an agent skill or MCP server

Add an entry to `config/apm/apm.yml`, which is symlinked to `~/.apm/apm.yml` by
`cookbooks/claude`. Follow the [deployment commands](../README.md#add-an-agent-skill-or-mcp-server)
for the section you edited. Keep all three MCP targets in one invocation.

```yaml
dependencies:
  apm:
    - owner/repo/skills/<name>          # a skill inside a repo
    - ~/absolute/path/to/package        # a skill kept locally
  mcp:
    - name: <server>
      transport: stdio
      command: uvx
      args: [...]
```

Edit the manifest by hand. Passing a package to the global install command
rewrites the tracked file. A bare global install can prune MCP registrations.

Two failure modes are worth knowing, because **both fail silently and
`apm install --dry-run` reports success in either case**:

- A local package needs its own `apm.yml`. Without one, apm resolves the path,
  reports it as installed, and deploys nothing.
- A local path must be absolute or `~`-expanded. A relative path resolves
  against `~/.apm/` rather than the manifest, and fails the same silent way.

Check standalone skills in both `~/.config/claude/skills/` and `~/.agents/skills/`.
For personal skills, check `~/.agents/plugins/personal-skills/skills/` and
`~/.agents/skills/`. Run `bin/check-skill-parity` to compare deployed copies.

Preview upstream updates with `apm-lock -n`. Running `apm-lock` updates live
skills and copies the resolved lockfile into the linked checkout. Review
and commit the lockfile changes. Avoid SHA pins because they block updates.

### Adding a skill that cannot be named here

A skill repository that is private, or whose owner identifies an internal org,
cannot go in `config/apm/apm.yml`: that file is published. `cookbooks/private-skills`
holds the mechanism instead and reads the identifiers from
`~/.config/dotfiles/private-skills`, one `OWNER/REPO` per line, which is not
tracked:

```shell
mkdir -p ~/.config/dotfiles
printf '%s\n' 'owner/repo' >> ~/.config/dotfiles/private-skills
./install.sh
```

Each line is installed twice, once per agent target, because `gh skill` writes
one directory per agent: `--agent claude-code` follows `CLAUDE_CONFIG_DIR` to
`~/.config/claude/skills/` and `--agent codex` writes `~/.agents/skills/`, which
every other agent reads. Dropping the second run is the parity gap this cookbook
exists to close.

Nothing else belongs there. A public skill repository is more legible as an
`apm.yml` entry, and only `apm.yml` records which skill of a repository is
wanted — `gh skill install --all` takes them all.

## What belongs in this repository

This repository is public. Committed files must contain no secrets and nothing
specific to one machine.

| Location | Tracked | Contents |
|----------|---------|----------|
| `config/mise/config.toml` | yes | Global tool list |
| `~/.config/mise/conf.d/*.toml` | no | Machine-local tools, pinned versions, `[env]` secrets |
| `config/apm/apm.yml` | yes | Skill and MCP declarations |
| `config/apm/apm.lock.yaml` | yes | Seed for new installations |
| `~/.apm/apm.lock.yaml` | no | Live resolution and deployment state |

mise reads `conf.d/*.toml` alongside `config.toml`, so local additions need no
changes here and never risk being committed.

The Claude cookbook seeds the live lockfile only when missing. APM replaces
that file during installation, so it must remain a separate copy.

The same split applies generally:
if a config file is rewritten by the tool that owns it, or holds credentials,
keep it out of `config/` and let the local override mechanism handle it.

## Commit conventions

Follow [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <subject>
```

Common types: `feat`, `fix`, `chore`, `docs`, `refactor`

Examples:
- `chore(zsh): add new alias`
- `feat(cookbooks): add ripgrep cookbook`
- `fix(install): correct submodule init path`

## Pull requests

1. Fork the repository
2. Create a feature branch: `git checkout -b feat/my-change`
3. Make changes and verify with a dry-run
4. Push and open a pull request against `main`

## pre-commit checks

The following checks run automatically on commit:

| Stage | Hook |
|-------|------|
| pre-commit | Trailing whitespace |
| pre-commit | End-of-file newline |
| pre-commit | Line endings normalized |
| pre-commit | YAML / JSON / TOML syntax |
| pre-commit | JSON auto-formatting |
| pre-commit | Executable files have shebangs |
| pre-commit | No merge conflict markers |
| pre-commit | Private key detection and Gitleaks scanning |
| pre-commit | Large file guard (≤ 100 MB) |
| commit-msg | Conventional Commits format (commitizen) |

> JSON syntax and formatting checks skip `config/settings.json` because it is JSONC (contains comments).
