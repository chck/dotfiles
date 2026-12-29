# Launch agents through Headroom in Orca

After provisioning macOS, run `command -v with-headroom` in an Orca terminal.
It should resolve to the script in `~/bin`. Try `with-headroom codex --version`
to check proxy readiness and CLI startup before changing launch defaults.

In Orca's agent settings, select the agent and set its **Command** for
terminal launches on this Mac. Save the previous value if it was customized.

| Agent | Command |
| --- | --- |
| Claude Code | `with-headroom claude` |
| Codex | `with-headroom codex` |
| OpenCode | `with-headroom opencode` |

Keep model and permission options in Orca's existing settings. Start a new
terminal session using the usual agent button. The wrapper passes arguments
through to the CLI. OpenCode uses a private server and proxies only Ollama.
These instructions cover terminal launches. Native chat may use a separate
provider connection.

If the proxy is unavailable, the wrapper stops before starting the client.
To bypass it, reset **Command** to its default or restore your previous
command and start a new session. This does not stop the shared proxy.
Check for [earlier local endpoint overrides](../../AGENTS.md#deploy-mechanisms)
if the client still connects to port 8787.
