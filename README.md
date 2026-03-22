# Claude Agent

A personal AI assistant that runs locally on your Mac with persistent memory, Telegram integration, and a web dashboard for full control.

## Features

- **Telegram Channel** — Chat with your agent from your phone
- **Persistent Memory** — SQLite database with semantic vector search (Voyage 3 or local MiniLM)
- **Web Dashboard** — Control panel at `localhost:3000` to start/stop, monitor conversations, manage permissions, view files
- **Obsidian Vault** — All agent data stored as markdown files, browsable in Obsidian
- **Skill System** — Slash commands for repeatable workflows (`/remember`, `/morning-briefing`, `/triage-inbox`)
- **Sub-agents** — Specialized agents for triage, email drafting, research, calendar
- **Privacy First** — Everything runs locally. No data leaves your machine unless you explicitly send it.

## Quick Start

### Prerequisites
- macOS with [Homebrew](https://brew.sh)
- [Claude Code CLI](https://docs.anthropic.com/en/docs/claude-code) installed and authenticated
- Python 3.10+
- Node.js 18+ (for dashboard)
- tmux (`brew install tmux`)

### 1. Clone & Configure

```bash
git clone https://github.com/Northlight-ai/NL-agent.git ~/Claude-Agent
cd ~/Claude-Agent
```

Create your environment file:
```bash
cat > ~/.claude-agent.env << 'EOF'
VAULT_PATH="$HOME/Claude-Agent"
CLAUDE_MODEL="sonnet"
CLAUDE_CHANNEL="plugin:telegram@claude-plugins-official"
CLAUDE_MAX_TURNS="20"
CLAUDE_SESSION_NAME="claude-agent"
GIT_AUTOCOMMIT="true"
EOF
```

### 2. Set Up Telegram Bot

1. Message [@BotFather](https://t.me/BotFather) on Telegram → `/newbot`
2. Copy the bot token
3. Save it:
```bash
mkdir -p ~/.claude/channels/telegram
echo 'TELEGRAM_BOT_TOKEN="YOUR_TOKEN_HERE"' > ~/.claude/channels/telegram/.env
chmod 600 ~/.claude/channels/telegram/.env
```

### 3. Set Up Memory System

```bash
# Install dependencies
pip3 install sqlite-vec sentence-transformers

# Initialize the database
python3 .claude/memory/memory_db.py init
```

**Optional — Better embeddings with Voyage 3** (~$0.003/month):
```bash
pip3 install voyageai
# Get a free API key at https://dash.voyageai.com
echo 'VOYAGE_API_KEY="your-key"' >> ~/.claude-agent.env
python3 .claude/memory/memory_db.py reindex
```

### 4. Create Start/Stop Scripts

```bash
cat > ~/start-agent.sh << 'SCRIPT'
#!/bin/bash
source ~/.claude-agent.env
tmux kill-session -t $CLAUDE_SESSION_NAME 2>/dev/null
tmux new-session -d -s $CLAUDE_SESSION_NAME -c "$VAULT_PATH"
tmux send-keys -t $CLAUDE_SESSION_NAME "claude --model $CLAUDE_MODEL --channel $CLAUDE_CHANNEL --max-turns $CLAUDE_MAX_TURNS" Enter
echo "✓ Claude Agent started"
echo "    Model:   $CLAUDE_MODEL"
echo "    Channel: $CLAUDE_CHANNEL"
echo "    Attach:  tmux attach -t $CLAUDE_SESSION_NAME"
SCRIPT
chmod +x ~/start-agent.sh

cat > ~/stop-agent.sh << 'SCRIPT'
#!/bin/bash
source ~/.claude-agent.env
tmux kill-session -t $CLAUDE_SESSION_NAME 2>/dev/null
echo "  ✓ Agent stopped"
SCRIPT
chmod +x ~/stop-agent.sh
```

### 5. Start the Agent

```bash
~/start-agent.sh
```

### 6. Start the Dashboard

```bash
cd ~/Claude-Agent/dashboard
npm install
npm run dev
# Open http://localhost:3000
```

## Dashboard

The web dashboard gives you full control:

| Page | Description |
|------|-------------|
| **Home** | Agent status, start/stop/restart, quick stats |
| **Tasks** | View and manage scheduled tasks |
| **Inbox** | Send messages to the agent |
| **Files** | Browse and edit vault files |
| **Skills** | View available slash commands |
| **Agents** | View sub-agent configurations |
| **Telegram** | Live conversation view, bot settings, access control |
| **Permissions** | Manage what the agent can do without asking |
| **Logs** | Session logs, errors, activity |
| **Settings** | Environment variables, raw config editor |

## Memory System

The agent has a local SQLite database with semantic vector search:

```bash
# Store a memory
python3 .claude/memory/memory_db.py store "User prefers dark mode" "preference"

# Semantic search
python3 .claude/memory/memory_db.py search "what does the user like"

# Get recent memories
python3 .claude/memory/memory_db.py recent 20

# Sync to markdown for Obsidian browsing
python3 .claude/memory/memory_db.py sync

# View stats
python3 .claude/memory/memory_db.py stats
```

## Vault Structure

```
Claude-Agent/
├── CLAUDE.md              # Agent instructions (edit this to customize behavior)
├── _agent/                # Working memory (session data)
│   ├── inbox.md           # Incoming tasks
│   ├── outbox.md          # Completed work
│   ├── task-queue.md      # Scheduled tasks
│   ├── scratchpad.md      # In-progress notes
│   ├── session-log.md     # Activity log
│   ├── channel-log.md     # Telegram conversation log
│   └── errors.md          # Error log
├── _context/              # Persistent knowledge (the agent learns over time)
│   ├── about-me.md        # Your profile — fill this in first
│   ├── memories.md        # Auto-populated memory journal
│   ├── relationships.md   # People you mention
│   ├── patterns.md        # Behavioral patterns the agent observes
│   ├── projects.md        # Active projects
│   ├── goals.md           # Goals
│   ├── contacts.md        # Contacts
│   ├── routines.md        # Routines
│   └── decisions.md       # Decision log
├── .claude/
│   ├── settings.json      # Permissions and hooks
│   ├── skills/            # Slash command definitions
│   ├── agents/            # Sub-agent definitions
│   └── memory/            # SQLite database + embedding engine
└── dashboard/             # Next.js web dashboard
```

## Customization

### Edit `_context/about-me.md`
Fill in your personal details so the agent knows who you are.

### Edit `CLAUDE.md`
Customize the agent's behavior, personality, and workflows.

### Add Skills
Create new slash commands in `.claude/skills/your-skill/SKILL.md`

### Add Permissions
Use the dashboard Permissions page or edit `.claude/settings.local.json`

## Security

- All data stays on your Mac — nothing is sent to external services except Telegram messages and embedding API calls
- API keys are stored in env files with `600` permissions (owner-only)
- The dashboard only binds to localhost
- The vault boundary hook prevents writes outside the project directory
- `.gitignore` excludes all secrets, .env files, and the memory database

**Important**: Never commit `.env` files or `settings.local.json` to git.

## License

MIT
