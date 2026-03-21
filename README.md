# Claude Agent

A personal AI assistant you can message from your phone. Runs locally on your Mac or Linux machine, uses Obsidian as its memory, and connects to Telegram or Discord.

Think of it as a self-hosted, privacy-first alternative to [OpenClaw](https://openclaw.ai) — built entirely on [Claude Code](https://code.claude.com).

## What it does

- **Message it from Telegram** — ask it to draft emails, manage tasks, research topics, check your calendar
- **Remembers everything** — your preferences, projects, contacts, and decisions are stored in an Obsidian vault you own
- **Runs locally** — nothing leaves your machine unless you tell it to
- **Works while you're away** — scheduled tasks, background monitoring, proactive alerts
- **Specialized agents** — different subagents for triage, email drafting, research, and calendar management
- **Slash commands** — `/morning-briefing`, `/triage-inbox`, `/weekly-review`, `/add-task`, `/remember`, and more
- **Fully customizable** — add agents, skills, tools, and channels by dropping files in a folder

## Requirements

- A **Claude Max subscription** (for 1M context and full features)
- **macOS** (Intel or Apple Silicon) or **Linux**
- ~10 minutes for setup

## Install

### Option A: One command

```bash
curl -fsSL https://raw.githubusercontent.com/YOUR-USERNAME/claude-agent/main/install.sh | bash
```

### Option B: Download and run

```bash
# Download the installer
curl -fsSL -o install-claude-agent.sh https://raw.githubusercontent.com/YOUR-USERNAME/claude-agent/main/install.sh

# Review it first if you want (always a good idea)
less install-claude-agent.sh

# Run it
bash install-claude-agent.sh
```

### Option C: Clone the repo

```bash
git clone https://github.com/YOUR-USERNAME/claude-agent.git
cd claude-agent
bash install.sh
```

The installer will:

1. Check for prerequisites (and tell you how to install anything missing)
2. Ask your name, timezone, preferred model, and messaging channel
3. Create your Obsidian vault with all agents, skills, hooks, and config
4. Set up launch/stop/status scripts
5. Configure scheduled tasks
6. Walk you through connecting Telegram or Discord

## After installation

```bash
# Open the control panel (easiest way to manage everything)
~/agent.sh

# Or use individual commands:
~/start-agent.sh        # Start the agent
~/stop-agent.sh         # Stop the agent
~/agent-status.sh       # Check status
tmux attach -t claude-agent   # See what it's doing
```

Then message your Telegram bot from your phone. That's it.

## Control Panel

Run `~/agent.sh` to open an interactive dashboard where you can:

- Start, stop, restart the agent
- Change model (opus/sonnet/haiku)
- Switch channels (Telegram/Discord/both/none)
- Toggle permission mode
- Rotate your Telegram bot token
- View activity logs, outbox, and errors
- List installed agents and skills
- Add tasks to the inbox
- Edit config files
- Open the vault in Finder or Obsidian

## Customize

Everything is a file you can edit:

| Want to... | Edit this |
|-----------|-----------|
| Change model, channel, paths | `~/.claude-agent.env` |
| Change agent behavior | `~/YOUR-VAULT/CLAUDE.md` |
| Add a new agent | Drop a `.md` in `.claude/agents/` |
| Add a new skill | Drop a `SKILL.md` in `.claude/skills/name/` |
| Add a new hook | Drop a `.sh` in `.claude/hooks/` |
| Add an MCP tool | Edit `.claude/settings.json` |
| Switch to Discord | Change one line in `~/.claude-agent.env` |

Full setup guide included: `claude-agent-complete-setup-guide.md`

## How it compares to OpenClaw

| | Claude Agent | OpenClaw |
|--|-------------|----------|
| Messaging | Telegram, Discord | 20+ platforms |
| Memory | Obsidian (local markdown) | Custom DB |
| Security | Scoped agents, safety hooks, allowlist | Broad permissions, community skills |
| Attack surface | Narrow | Wide |
| Setup | ~10 min installer | ~15 min |
| Cost | Claude Max subscription | Subscription + self-hosted LLM costs |
| Customization | Full control (files) | Plugin marketplace |

## Architecture

```
┌─────────────────────────────────────────────┐
│  You (phone)                                │
│  ├── Telegram / Discord                     │
│  └── Messages go to Claude Code Channels    │
├─────────────────────────────────────────────┤
│  Your machine (Mac / Linux / VPS)           │
│  ├── Claude Code (agent runtime)            │
│  │   ├── CLAUDE.md (instructions)           │
│  │   ├── Subagents (triage, email, etc.)    │
│  │   ├── Skills (/briefing, /remember)      │
│  │   ├── Hooks (safety guardrails)          │
│  │   └── MCP servers (calendar, GitHub)     │
│  ├── Obsidian vault (memory)                │
│  │   ├── _context/ (who you are)            │
│  │   └── _agent/ (tasks, logs, state)       │
│  └── tmux (keeps it running)                │
└─────────────────────────────────────────────┘
```

## License

MIT — do whatever you want with it.
