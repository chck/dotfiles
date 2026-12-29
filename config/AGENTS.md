# Coding Agent Instructions

## Tech Stack
- Backend (in order): Python, Rust
- Frontend (in order): TypeScript with Vite+, HTMX
- Infrastructure: Terraform with OpenTaco (ex. digger)

## Language-specific rules
- Rules that apply only to a given language live in a sibling file. Read the
  relevant one **before** writing code in that language:
  - Python → `python/AGENTS.md` (next to this file)
  - Rust → `rust/AGENTS.md` (next to this file)
  - JavaScript / TypeScript / Node → `javascript/AGENTS.md` (next to this file)

## Design Pattern
- Layered Architecture with Domain-driven design (DDD)
```
src/app_name
├ presentation/  ... Presentation Layer (Interface for external requests, handles routing and input parsing)
│  ├ api/        ... Web API endpoints (FastAPI, Flask, etc.)
│  └ cli/        ... Command-line interface (Typer, Click, argparse, etc.)
├ usecase/     ... Application Layer (Coordinates business workflows and orchestrates domain operations)
├ domain/      ... Domain Layer (Core data structures (Pydantic) and pure business rules)
├ adapter/     ... Infrastructure Layer / Adapters (Concrete implementations for DB, external APIs, notifications)
├ shared/      ... Shared (Common utilities and helper functions)
└ __main__.py    ... Execution entry point (Application bootstrap and configuration)
```

## Domain types
- A domain type carries its own invariants. A type that is nothing but fields,
  with the rules living in `usecase/`, is an anemic model — put the rule on the type
- Validate at construction, so that a value which exists is a value which is valid
- Prefer making an illegal state unrepresentable to validating it away: a separate
  type over a flag, an enum over a pair of bools, a narrow type over a bare string
- An invariant stated only in a docstring or a comment is not enforced
- Do not expose mutable internals; prefer immutable domain values

## Error handling
- Never swallow an error. A handler that logs nothing and changes nothing hides
  the failure from whoever has to debug it later
- Catch the specific error this code can act on. A broad catch also swallows the
  bugs you did not anticipate
- A fallback is a decision, not a default. It has to be asked for, and the caller
  must be able to tell a fallback result from a real one
- Propagate when this layer cannot act on the error — handle it where the decision
  belongs, usually a boundary rather than the middle
- Never fall back to a mock, stub, or fixture outside test code
- An error message states what failed and what the reader can do next

## Workflow
- Always use the `git-wt` skill to work in a worktree — including single-file
  edits, typo fixes, and documentation-only changes
  - **When to apply:** before touching any file, after planning is complete
  - **Base the branch on `origin/main`** (fetch first), not on the current HEAD
  - **Why:** a checkout can be shared with other concurrent sessions. Committing
    on the shared HEAD lands the commit on whatever branch that session switched
    to, and `git switch` / `reset` there can disturb its uncommitted work
  - **The one exception is a session already running in a linked worktree** — an
    Orca workspace under `~/orca/workspaces/<repo>/<name>` is one. It is a real
    worktree registered in the parent repository's `.git/worktrees/`, held by this
    session alone, so the isolation above already holds and `git wt` would only
    nest a second worktree inside it. Work in place and commit on the branch that
    is checked out. Check with:

    ```shell
    [ "$(git rev-parse --git-dir)" = "$(git rev-parse --git-common-dir)" ]
    # true  -> main checkout, possibly shared: create a worktree
    # false -> already a linked worktree: work here
    ```
- Subagents are always permitted. Use the Agent tool whenever it fits — parallel
  independent tasks, broad searches, per-task execution of a plan — without asking
  first. This overrides any default that says to only use it when explicitly requested.
  - Default execution mode after `writing-plans` is Subagent-Driven; do not ask which mode to use

- After creating a PR (`gh pr create`), ask the user whether to run the `pr-map` skill (author mode) for it only
  when the PostToolUse hook tells you to; when the hook says a map is not worth it (or says nothing), do not ask
  and do not run it. Most of these PRs are merged by their author and do not need a reviewer's map, and the run
  costs tokens. The hook decides from the PR's size, whether a reviewer is requested and how often the
  repository's recent PRs got a human review. If the user runs it, the PR body is the skill's output and nothing hand-written (on a public
  repository: privacy check and confirm first); if not, a short plain summary. After a `git push`, a second hook
  speaks only when a map already in the body has gone stale. `PR_MAP_AUTO=0` silences the hooks, `=always`
  makes the first one say to run the skill without asking.

## Verification

- Before reporting that all tests passed, check the test runner's exit status
  or complete summary. Filtered or compressed output can hide failures.
  When only a log is available, search it directly for failure markers
  (e.g. `rg 'status=FAIL' orders.log`) and check that the run finished.
- The pstack skills below set `disable-model-invocation: true`: the agent cannot
  start them itself. Suggest `/name` in Claude Code or `$name` in Codex
  (for example `$architect`), then wait for explicit invocation
- Before non-trivial implementation, suggest `/architect` to sketch types,
  signatures and module layout first
- When reviewing a diff, suggest `/blast-radius` on top of the `review` skill
  to find what the change could break outside the diff
- Before declaring work done, suggest `/principle-prove-it-works`: check
  the real artifact, not a proxy
- `poteto-mode` is deliberately not installed; ignore its mentions inside pstack skills

## Commands
- Use cargo-make as command launcher, alias is `makers`
- Show all commands: `makers help`
- Enable commit hooks: `pre-commit install`

## Tools
- For a Slack channel digest, use the connected Slack search and history tools,
  summarize decisions and open tasks with message links, and keep drafts local
  unless explicitly asked to post. For a document summary, read the requested
  file with the connected provider or local file tools and cite pages or sections.
  Report unavailable content instead of inferring it from search snippets.
- For HTTP requests and HTML extraction, ax is installed. Run `ax agent-context` to learn it — use it instead of curl + throwaway scripts
- For interactive terminal browsing or an explicitly requested Kitesurf engine check, use `kitesurf` (`kitesurf --help`). It is experimental: its ANSI output is a terminal display, not structured page extraction, and CDP support is partial. Keep ax for HTTP/extraction and the existing browser skills for routine web automation.
- Kitesurf display modes require a TTY, including `--mode=ansi`. Allocate a PTY with nonzero rows/columns and use `--seconds <n>` for bounded agent runs. Without a TTY, use `--no-display --seconds <n>` only for rendering measurements; it does not return page content. See `cookbooks/kitesurf/README.md` for the macOS PTY command.
- Kitesurf's default backend uses Cloudflare Browser Run and may start OAuth. `--playground` uses the public remote engine without login; use it only for public pages. A remote engine cannot reach this machine's localhost or inherit its browser login. Use a local engine explicitly for local services.
- Honor a requested browser/tool; otherwise use Orca's embedded browser in Orca and agent-browser for ordinary web automation outside it. Use orca-computer-use for native apps, browser chrome and GUI controls these cannot reach. These routing rules take precedence over a skill's general browser preference.
- Keep browser sessions separate (`agent-browser --session <task>`). After switching tools or engines, inspect fresh state: sessions, cookies and element refs are not interchangeable. Do not silently switch engines after a failure.
- For searching file contents, use ripgrep (`rg`) instead of `grep` — it is faster and respects `.gitignore`
- For finding files by name, use `fd` instead of `find` — it is faster and respects `.gitignore`
- Before reading a large source file, run `zat <file>` — it prints top-level declarations with their line numbers, so you can then read only the ranges you need. One file per run, no flags, no directories; C/C++/C#/Go/Haskell/Java/JS/TS/Kotlin/Markdown/Python/Ruby/Rust/Swift only, not shell
- Keep output you don't need in full out of the context: cut it with `| tail -20`, `--json` plus `-q`, or a narrower filter. Delegate wide searches to a subagent and take back only the conclusion

## Code style
- Add type annotations to new code
- Prefer minimal, focused changes — don't refactor surrounding code

## Response style
- Be concise — skip preamble and trailing summaries
- No emojis unless asked
- Reference code as `file_path:line_number`

## Git
- Commit messages describe **what changed**, not why or who asked
  - Bad: `fix review comments`, `address feedback`, `PR response`
  - Good: `fix: add null check to prevent undefined access`
- Always add a co-author trailer to commits you (the agent) create, using the
  host's canonical footprint so agent involvement is measurable:
  - Claude Code → `Co-Authored-By: Claude <noreply@anthropic.com>`
  - Codex → `Co-Authored-By: Codex <noreply@openai.com>`
- Keep the host name (`Claude`, `Codex`, etc.) in the display name even when the
  model has a more specific name. If the host is unknown, use the host's
  vendor-neutral canonical name rather than guessing a vendor address.

## Security
- **Secret material** — the contents of `*.env`, `*.key`, `*.pem`, a private key block, an
  access token, a live password. Do not open one to read the value, do not copy a value
  elsewhere, never commit one. On finding a stray one, report the path and the kind of
  credential without reproducing the value
- **Source that handles secrets** — `secret_manager.ts`, `password.py`, `credentials.go`,
  `03_parameter.tf`. Ordinary code: read it, review it, change it. Excluding a file because its
  *name* contains `secret` hides the code most worth reading. Mask any literal value quoted out
  of one
- **Writing into a public repository** — check `gh repo view --json visibility` before posting.
  A PR body, issue body, or comment on a public repository is world-readable, and so is its
  edit history: removing text later leaves the original revision viewable. Do not name a
  private or internal org, repository, or cross-reference one by link — describe the situation
  without the identifier instead
