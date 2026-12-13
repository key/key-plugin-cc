# statusline

Two-line statusline for Claude Code. Shows execution environment,
host, working directory, git branch, worktree, the logged-in Claude
account, model, context window usage, and 5h / 7d rate-limit
consumption — each as a fine-grained gradient bar.

```text
📦 DevContainer | 🏠 vscode@d597:workspaces/the-space-memory | 🌿 main
              | 📧 v***@example.com
🤖 Claude Sonnet 4.6 | 🧠 ctx ███████░░░ 72%
              | ⏱️ 5h ████░░░░░░ 41% | 📅 7d ██░░░░░░░░ 23%
```

(One actual line — wrapped here for readability.)

## Install

Claude Code plugins cannot ship `statusLine` configuration directly
(the manifest only covers commands, agents, skills, hooks, and MCP
servers). The script must be wired in from your own settings file.

The simplest pattern is to copy the script into your project and
reference it via `$CLAUDE_PROJECT_DIR`:

```bash
mkdir -p .claude/scripts
cp "${CLAUDE_PLUGIN_ROOT:-.}/scripts/statusline.sh" .claude/scripts/
chmod +x .claude/scripts/statusline.sh
```

Then add to `.claude/settings.json` (or your user-level
`~/.claude/settings.json`):

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/scripts/statusline.sh\""
  }
}
```

Reload Claude Code (`/reload-plugins` or restart) and the statusline
appears at the bottom of the session.

## What it shows

## Line 1

| Segment | Source |
|---|---|
| `📦 <env>` | `Sandbox` if `SANDBOX_RUNTIME=1` / `CLAUDE_CODE_BUBBLEWRAP=1`; `DevContainer` if `/.dockerenv` exists or `REMOTE_CONTAINERS` is set; otherwise omitted |
| `🏠 user@host:dir` | `whoami` + `hostname -s` + last two `cwd` segments |
| `🌿 <branch>` | `git -C <cwd> branch --show-current`; omitted outside a repo |
| `🌳 <worktree>` | Directory name of a linked git worktree; omitted in the main worktree |
| `📧 <account>` | `oauthAccount.emailAddress` from `$CLAUDE_CONFIG_DIR/.claude.json` (falling back to `$HOME`); masked by default, omitted when no account is logged in, `?` when the file cannot be read |

## Line 2

| Segment | Source |
|---|---|
| `🤖 <model>` | `model.display_name` from the JSON Claude Code pipes to the script |
| `🧠 ctx <bar> <pct>%` | `context_window.used_percentage` |
| `⏱️ 5h <bar> <pct>%` | `rate_limits.five_hour.used_percentage` |
| `📅 7d <bar> <pct>%` | `rate_limits.seven_day.used_percentage` |

The bars use 1/8-block characters (`▏▎▍▌▋▊▉█`) for sub-cell
resolution and recolour green → yellow → red as the percentage
crosses 50% and 80%.

## Account masking

The `📧` segment tells you which Claude account the session is logged
in as — useful when `CLAUDE_CONFIG_DIR` is switched between accounts.
Because a statusline is always on screen, the address is **masked by
default** so it does not leak during screen sharing or recording.

Set `CLAUDE_STATUSLINE_ACCOUNT` to choose the form:

| Value | Shows | Example |
|---|---|---|
| `masked` (default) | First character of the local part, then the domain | `📧 m***@example.com` |
| `full` | The whole address | `📧 mitsu.sato@example.com` |
| `domain` | The domain only | `📧 @example.com` |
| `off` | Nothing — the segment is dropped and the config file is never read | |

The `***` is fixed width, so it does not reveal the length of the
local part, and a single-character local part is masked whole
(`📧 ***@example.com`).

Two markers replace the address when it cannot be shown:

| Marker | Meaning |
|---|---|
| `📧 ?` | `.claude.json` is missing, unreadable, or not valid JSON. Run `claude --debug` for the underlying error |
| `📧 ?mode` | `CLAUDE_STATUSLINE_ACCOUNT` holds an unrecognised value. The address stays hidden until the value is fixed |

A readable `.claude.json` with no logged-in account (an API-key login,
for example) still drops the segment.

## Subagent rows

The plugin also ships a hooks module (`hooks/subagent-rows.ts`) that
redraws each row of the subagent list. It replaces the deprecated
`subagentStatusLine` setting and needs no configuration: enabling the
plugin is enough.

```text
🤖 researcher (Explore)  ● running  🧩 haiku-5-5  ⏱️ 2m5s  🧠 50k 25%
   📝 find the config loader
```

| Segment | Content |
|---|---|
| `🤖 <name> (<type>)` | Agent name and type; the type alone when it has no name |
| `● <status>` | `running` (green), `waiting` (yellow), `idle` / `pending` (dim) |
| `🧩 <model>` | Model id without the `claude-` prefix; omitted when unknown |
| `⏱️ <elapsed>` | Green under 1 min, yellow under 3 min, red after |
| `🧠 <tokens> <pct>%` | Context window usage: green under 50%, yellow under 80%, red after. Without a known window, tokens only (green under 10k, yellow under 50k, red after) |
| `📝 <task>` | The task description given when the agent was spawned (second line) |

Rows of agents that are not running are hidden. If your settings still
set `subagentStatusLine`, remove it to silence the deprecation warning.

Run the module's tests with `claude plugin test plugins/statusline`.

## Dependencies

- `bash`
- `jq` (the script silently exits if `jq` is missing, so it never
  breaks Claude Code start-up)
- `git` (optional — branch segment is skipped outside a repo)

## License

MIT.
