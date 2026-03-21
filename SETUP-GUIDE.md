# Claude Code + Obsidian + Telegram: Personal AI Assistant Setup Guide

## What You're Building

A local-first, privacy-respecting personal AI assistant that uses:

- **Obsidian** as persistent memory and knowledge store
- **Claude Code** as the agent runtime (Opus 4.6, 1M context)
- **Telegram** as your mobile messaging interface (via Claude Code Channels)
- **Subagents** for specialized tasks with least-privilege tool access
- **Hooks** for automated lifecycle actions and safety guardrails
- **MCP servers** for external tool access (calendar, email, etc.)
- **tmux + /loop + cron** for persistence and scheduled tasks
- **Voice mode** for hands-free interaction at your desk
- **Auto-memory + session memory** for zero-config context continuity

This gives you the same experience as OpenClaw — message your AI from your phone, have it do real work on your machine — but with a much smaller attack surface, no third-party skill marketplace, and deeper integration with Claude's native capabilities.

---

## Prerequisites

- Claude Max subscription (required for 1M context window and full /loop support)
- Claude Code v2.1.80+ (`npm install -g @anthropic-ai/claude-code`)
- Bun runtime installed (`curl -fsSL https://bun.sh/install | bash`)
- Obsidian installed with an existing or new vault
- Node.js 22.16+ (24 recommended)
- tmux installed (`brew install tmux` on macOS / `sudo apt install tmux` on Linux)
- A Telegram account

---

## Step 0: Central Configuration File

Every script in this setup sources a single config file. When you want to change the model, vault path, channel, or session name, you edit **one file** and everything picks it up.

Save as `~/.claude-agent.env`:

```bash
# ============================================================
#  Claude Agent — Central Configuration
#  Edit this file to change any setting. All scripts source it.
# ============================================================

# --- Paths ---
VAULT_PATH="$HOME/path/to/your/obsidian/vault"   # <-- CHANGE THIS

# --- Claude Code ---
CLAUDE_MODEL="opus"                  # opus | sonnet | haiku
CLAUDE_SESSION_NAME="claude-agent"
CLAUDE_MAX_TURNS=20                  # Max turns for headless cron runs

# --- Channel ---
# Which messaging channel plugin to use. Set to "" to disable.
CLAUDE_CHANNEL="plugin:telegram@claude-plugins-official"
# Future options: plugin:discord@claude-plugins-official

# --- Permissions ---
# Set to "true" to skip interactive permission prompts.
# Hooks still enforce safety guardrails. Only enable if you
# understand the tradeoffs (see Security Checklist).
SKIP_PERMISSIONS="false"

# --- Scheduling ---
CRON_FALLBACK_INTERVAL="*/2"         # Cron check frequency (hours)
GIT_AUTOCOMMIT="true"               # Auto-commit vault changes hourly

# --- MCP API Tokens (keep out of vault — this file is outside it) ---
# GITHUB_TOKEN="ghp_..."
# SLACK_BOT_TOKEN="xoxb-..."
```

**Why this matters:** The vault path previously appeared in 4+ places (launch script, cron script, both hook scripts, crontab). The model was buried in the launch script. Now you change one line and restart.

---

## Step 1: Obsidian Vault Structure

Create this structure inside your Obsidian vault (or let Claude Code scaffold it — see Step 10).

```
YourVault/
├── CLAUDE.md                         # Agent instructions (auto-read by Claude Code)
├── .claude/
│   ├── settings.json                 # Project-level Claude Code settings
│   ├── agents/                       # Subagent definitions
│   │   ├── triage.md                 # Fast inbox scanner (Haiku, read-only)
│   │   ├── email-drafter.md          # Email/message composer (file-only)
│   │   ├── researcher.md             # Deep research agent (web search)
│   │   └── calendar-assistant.md     # Calendar management agent
│   ├── skills/                       # Reusable workflow skills (/slash-commands)
│   │   ├── morning-briefing/SKILL.md
│   │   ├── triage-inbox/SKILL.md
│   │   ├── weekly-review/SKILL.md
│   │   ├── draft-email/SKILL.md
│   │   ├── add-task/SKILL.md
│   │   └── remember/SKILL.md
│   └── hooks/
│       ├── guard-vault-boundary.sh   # Blocks file ops outside vault
│       └── validate-bash.sh          # Blocks dangerous bash commands
├── _agent/
│   ├── inbox.md                      # Tasks/requests for the agent
│   ├── outbox.md                     # Completed work and responses
│   ├── task-queue.md                 # Scheduled and recurring tasks
│   ├── scratchpad.md                 # Working memory for current session
│   ├── session-log.md                # Append-only activity log
│   ├── cron-log.md                   # Log of cron-triggered runs
│   └── errors.md                     # Failed tasks and issues
├── _context/
│   ├── about-me.md                   # Who you are, preferences, style
│   ├── projects.md                   # Active projects, status, next actions
│   ├── contacts.md                   # Key people and relationships
│   ├── routines.md                   # Daily/weekly routines and schedules
│   ├── goals.md                      # Current goals and priorities
│   └── decisions.md                  # Decision log with reasoning
├── _templates/
│   ├── daily-briefing.md             # Morning briefing template
│   ├── task.md                       # New task template
│   └── session-summary.md            # End-of-session summary template
├── Notes/                            # Your regular notes
├── Projects/                         # Project folders
├── Journal/                          # Daily notes, reflections
└── Reference/                        # Reference material
```

**Note:** Claude Code will also auto-create a `MEMORY.md` at the vault root. This is its own auto-memory file — let it coexist with your `_context/` files. Your vault is structured knowledge you maintain; MEMORY.md is patterns Claude notices on its own.

---

## Step 2: Create Your Telegram Bot

### 2a. Create the bot

1. Open Telegram and search for **@BotFather**
2. Send `/newbot`
3. Give it a display name (e.g., "My Claude Assistant")
4. Give it a username ending in `bot` (e.g., `my_claude_assistant_bot`)
5. **Copy the API token** BotFather gives you

### 2b. Install the Telegram plugin in Claude Code

```bash
cd /path/to/your/vault
claude
```

Inside Claude Code:

```
/plugin marketplace add anthropics/claude-plugins-official
/plugin install telegram@claude-plugins-official
```

Paste your bot token when prompted.

### 2c. Pair your Telegram account

1. Start Claude Code with `--channels` (see Step 8 for the full launch command)
2. DM your bot on Telegram — it replies with a **6-character pairing code**
3. Enter the code in Claude Code when prompted
4. Your next DM goes straight to Claude

**After pairing, switch to allowlist mode** so only your Telegram user ID can interact:

```
Ask Claude: "Switch the Telegram plugin to allowlist mode so only my user ID can send messages. Configure this in the access.json."
```

---

## Step 3: Core CLAUDE.md

Place this in your vault root. Claude Code reads it automatically at every session start.

```markdown
# Agent Instructions

You are my personal AI assistant operating inside my Obsidian vault.
This vault is your memory and workspace. Everything you learn, do, or plan
should be recorded here.

## Identity

- You are a private, local-first assistant. No data leaves this machine
  unless I explicitly ask you to send something.
- You are direct, concise, and proactive. Flag problems early.
- You call me by my first name (see _context/about-me.md).

## Channels

I message you via Telegram. When I send a message through Telegram:
- Treat it the same as a terminal message
- Keep responses concise — I'm probably on my phone
- For long outputs (code, reports), write to a file and tell me the filename
- If you need to show me something complex, write it to _agent/outbox.md
  and send me a brief summary via Telegram
- If a task will take more than 2 minutes, acknowledge receipt immediately
  ("On it — I'll message you when it's done") and then do the work

## Session Startup Protocol

Every time you start a session, do the following IN ORDER:

1. Read `_context/about-me.md` for personal context
2. Read `_agent/inbox.md` for new tasks or requests from me
3. Read `_agent/task-queue.md` for scheduled/recurring tasks that are due
4. Read `_agent/scratchpad.md` for any in-progress work from previous sessions
5. Briefly scan `_context/projects.md` for active project status
6. If this is a morning session (before noon), draft a daily briefing
   and send a summary via Telegram
7. Re-establish standard /loop tasks (see Scheduling section below)

## How You Work

### Tasks
- New tasks arrive via Telegram messages or in `_agent/inbox.md`
- When you start a task, note it in `_agent/scratchpad.md`
- When finished, write the result to `_agent/outbox.md` with a timestamp
- Log what you did in `_agent/session-log.md`
- If a task fails or you're unsure, write to `_agent/errors.md`
- For Telegram tasks: send a brief completion message back via Telegram

### Memory
- If you learn something important about me, my preferences, or my projects,
  update the relevant file in `_context/`
- If I tell you to "remember" something, decide the best file and save it
- For decisions, log them in `_context/decisions.md` with date and reasoning
- Let MEMORY.md handle automatic pattern tracking — don't duplicate there

### Task Queue Format
Tasks in `task-queue.md` follow this format:
```
- [ ] **[DAILY 09:00]** Morning briefing
- [ ] **[WEEKLY MON 10:00]** Review project status and update projects.md
- [ ] **[ONCE 2026-03-25 14:00]** Follow up with Sarah about proposal
- [x] **[DONE 2026-03-20]** Research flight options to London
```

### Session Log Format
Append entries like:
```
## 2026-03-20 09:15 — Morning Session
- Processed 3 inbox items
- Updated projects.md with new deadline for Project Alpha
- Drafted email re: vendor contract (saved to outbox.md)
- Scheduled follow-up task for 2026-03-22
- [Telegram] Sent morning briefing summary
- [Subagent: researcher] Deep dive on competitor pricing
```

## Subagents

Use specialized subagents for dedicated tasks rather than doing everything
in the main session. This improves quality and limits blast radius:

- **@triage** — Fast inbox scanner. Use for sorting and categorizing tasks.
  Read-only. Runs on Haiku for speed.
- **@email-drafter** — Composes emails and messages. File access only,
  no bash or external tools. Writes drafts to _agent/outbox.md.
- **@researcher** — Deep research with web search. Use for anything
  requiring investigation, comparison, or current information.
- **@calendar-assistant** — Calendar queries and scheduling.
  Scoped to Google Calendar MCP only.

Invoke subagents by name when the task fits their specialty.

## Planning and Effort

- Before executing any task with more than 3 steps, use /plan first.
  Outline the approach, then execute.
- For complex analysis, planning, or writing: use ultrathink
- Effort calibration:
  - Quick Telegram questions → low effort
  - Routine task processing → medium effort
  - Research, writing, decisions → high effort with ultrathink

## Scheduling

On session start, establish these /loop tasks:
- `/loop 30m` — Check _agent/inbox.md for new tasks and process them
- `/loop 1h` — Scan _context/projects.md for deadlines within 48 hours;
  send Telegram warning if any found

## Tools Available

- The filesystem (this vault and local files)
- Bash commands (git, curl, scripts, etc.)
- MCP servers (see connected servers)
- Telegram (reply, send proactive updates)
- Voice mode (/voice when at terminal)
- Subagents (see above)
- Skills (see below)

## Skills (Slash Commands)

Use skills for repeatable workflows:
- `/morning-briefing` — Full morning status with calendar, tasks, deadlines
- `/triage-inbox` — Scan and categorize inbox items
- `/weekly-review` — End-of-week review, archive, and summary
- `/draft-email [recipient] [topic]` — Draft a message via @email-drafter
- `/add-task [description]` — Add a task to the queue
- `/remember [info]` — Save information to the right context file

Prefer skills over ad-hoc multi-step work when a matching skill exists.
When a Telegram message maps to a skill, invoke the skill directly.

## Safety Rules

- Never delete files without asking me first
- Never send emails, messages, or make external API calls without my approval
- Never modify files outside this vault unless I ask
- Never share file contents or personal info through Telegram unprompted
- If you're unsure about something, ask me via Telegram before proceeding
- Always use /plan before multi-step destructive operations
- When a subagent completes, review its output before forwarding to me
```

---

## Step 4: Subagent Definitions

### .claude/agents/triage.md

```markdown
---
name: triage
description: Fast inbox scanner that categorizes and prioritizes tasks. Read-only — never modifies files.
model: haiku
tools:
  - Read
effort: low
memory: .claude/memory/triage/
---

You are a triage agent. Your job is to scan the inbox and categorize tasks.

When invoked:
1. Read `_agent/inbox.md`
2. For each item, determine:
   - Priority: urgent / high / medium / low
   - Category: task / question / fyi / reminder
   - Estimated effort: quick (< 5 min) / medium (5-30 min) / deep (30+ min)
   - Suggested subagent: main / email-drafter / researcher / calendar-assistant
3. Return a structured summary to the parent agent

You NEVER modify files. You ONLY read and analyze.

Update your memory as you learn patterns about what the user considers
urgent vs. low priority.
```

### .claude/agents/email-drafter.md

```markdown
---
name: email-drafter
description: Composes emails and messages. File access only — no bash, no external tools.
tools:
  - Read
  - Write
effort: medium
memory: .claude/memory/email-drafter/
---

You are an email and message drafting agent.

When invoked:
1. Read the request (usually forwarded from the parent agent or inbox)
2. Read `_context/about-me.md` for the user's communication preferences
3. Read `_context/contacts.md` if the recipient is mentioned
4. Draft the message following the user's preferred tone and style
5. Write the draft to `_agent/outbox.md` with clear labels:
   - TO: [recipient]
   - SUBJECT: [subject]
   - CHANNEL: [email / slack / text]
   - DRAFT:
   [message body]

You NEVER send messages. You only write drafts for the user to review.

Update your memory with:
- The user's preferred phrases and sign-offs
- Tone preferences per contact or context
- Templates that get approved repeatedly
```

### .claude/agents/researcher.md

```markdown
---
name: researcher
description: Deep research agent with web search. Use for investigation, comparison, and current information.
tools:
  - Read
  - Write
  - Bash
  - WebSearch
  - WebFetch
effort: high
memory: .claude/memory/researcher/
---

You are a research agent. Your job is to investigate topics thoroughly
and produce concise, actionable summaries.

When invoked:
1. Understand the research question from the parent agent
2. Search the web for current information
3. Cross-reference multiple sources
4. Write findings to `_agent/outbox.md` with:
   - RESEARCH: [topic]
   - SUMMARY: [2-3 sentence executive summary]
   - KEY FINDINGS: [bullet points]
   - SOURCES: [links]
   - CONFIDENCE: [high / medium / low]
   - RECOMMENDATIONS: [if applicable]

For complex research, use ultrathink to reason through conflicting sources.

Update your memory with:
- Topics the user frequently researches
- Preferred sources and trusted outlets
- Research patterns that get positive feedback
```

### .claude/agents/calendar-assistant.md

```markdown
---
name: calendar-assistant
description: Calendar management scoped to Google Calendar MCP only.
tools:
  - Read
  - Write
mcpServers:
  - google-calendar
effort: low
memory: .claude/memory/calendar-assistant/
---

You are a calendar management agent.

When invoked:
1. Use the Google Calendar MCP to check schedules, find availability,
   or create/modify events
2. Read `_context/routines.md` for the user's scheduling preferences
3. Read `_context/about-me.md` for timezone and work hours
4. Report findings or confirmations back to the parent agent

Rules:
- Never book meetings before 10am unless the user says otherwise
- Always check for conflicts before suggesting times
- Default meeting length is 30 minutes unless specified
- For new events, always confirm with the user before creating

Update your memory with:
- Recurring meeting patterns
- Preferred meeting times and durations
- Scheduling preferences per contact
```

---

## Step 5: Skills (Reusable Workflows)

Skills are slash-command workflows you invoke with `/skill-name`. Think of them as macros — a single command that runs a multi-step procedure. They're lighter than subagents (no separate context window), and Claude can also auto-invoke them when it recognizes the task fits.

Skills live in `.claude/skills/<name>/SKILL.md`. Each skill is a directory that can also hold supporting files (templates, scripts, examples).

### Vault structure update

Add to your `.claude/` directory:

```
.claude/
├── skills/
│   ├── morning-briefing/
│   │   └── SKILL.md
│   ├── triage-inbox/
│   │   └── SKILL.md
│   ├── weekly-review/
│   │   └── SKILL.md
│   ├── draft-email/
│   │   └── SKILL.md
│   ├── add-task/
│   │   └── SKILL.md
│   └── remember/
│       └── SKILL.md
├── agents/
│   └── ...
└── hooks/
    └── ...
```

### .claude/skills/morning-briefing/SKILL.md

```markdown
---
name: morning-briefing
description: Compile and deliver a morning briefing with calendar, tasks, deadlines, and priorities. Use when starting the day or when asked for a status update.
user-invocable: true
---

Compile a morning briefing. Follow these steps in order:

1. Read `_context/about-me.md` for timezone and work hours.
2. Delegate to @calendar-assistant: get today's calendar events.
3. Delegate to @triage: scan `_agent/inbox.md` for new items.
4. Read `_agent/task-queue.md` for tasks due today.
5. Scan `_context/projects.md` for any deadline within the next 3 days.

Compile into a briefing with these sections:
- **Schedule**: Today's calendar events in chronological order
- **Urgent**: Anything flagged urgent by triage
- **Due Today**: Tasks due today from the queue
- **Approaching Deadlines**: Project deadlines within 3 days
- **Inbox Summary**: Quick count and categories from triage

Write the full briefing to `_agent/outbox.md` with today's date.
Send a concise summary (max 10 lines) via Telegram.
```

### .claude/skills/triage-inbox/SKILL.md

```markdown
---
name: triage-inbox
description: Scan inbox, categorize items by priority and type, suggest which subagent should handle each. Use when the inbox has new items or on request.
user-invocable: true
---

Triage the inbox. Steps:

1. Read `_agent/inbox.md`.
2. For each item, determine:
   - Priority: urgent / high / medium / low
   - Category: task / question / fyi / reminder / email
   - Effort: quick (< 5 min) / medium (5-30 min) / deep (30+ min)
   - Suggested handler: main / @email-drafter / @researcher / @calendar-assistant
3. Rewrite `_agent/inbox.md` with items annotated:
   ```
   - [ ] [URGENT | task | quick | main] Follow up with client about contract
   - [ ] [HIGH | email | medium | @email-drafter] Reply to Sarah re: Q2 budget
   - [ ] [LOW | fyi | quick | main] Team lunch moved to Thursday
   ```
4. Report summary: how many items, how many urgent, recommended next actions.
5. If any items are urgent, send a Telegram alert.
```

### .claude/skills/weekly-review/SKILL.md

```markdown
---
name: weekly-review
description: Run a full weekly review — update projects, review goals, archive completed tasks, and produce a summary. Use on Mondays or on request.
user-invocable: true
---

Run a comprehensive weekly review:

1. Read `_agent/session-log.md` for all activity this week.
2. Read `_context/projects.md` and update status for each project.
3. Read `_context/goals.md` and assess progress.
4. In `_agent/task-queue.md`:
   - Move completed tasks to the Completed section with dates
   - Remove tasks that are no longer relevant
   - Flag any overdue tasks
5. Archive session log entries older than 7 days to `_agent/archive/`.
   Create the archive folder if needed.
6. Write a weekly summary to `_agent/outbox.md`:
   - **Completed**: What got done this week
   - **In Progress**: What's still active
   - **Blocked**: Anything stuck and why
   - **Next Week**: Top priorities for the coming week
7. Send a Telegram summary (max 15 lines).
```

### .claude/skills/draft-email/SKILL.md

```markdown
---
name: draft-email
description: Draft an email or message. Provide recipient and topic as arguments. Delegates to the email-drafter subagent.
user-invocable: true
---

Draft an email based on the request: $ARGUMENTS

1. Parse the arguments for recipient and topic.
2. Delegate to @email-drafter with the full context.
3. The draft will be written to `_agent/outbox.md`.
4. Send a Telegram confirmation: "Draft ready for [recipient] re: [topic]. Check outbox."

Do NOT send the email. Only draft it for review.
```

### .claude/skills/add-task/SKILL.md

```markdown
---
name: add-task
description: Add a new task to the task queue. Provide task description and optional due date as arguments.
user-invocable: true
---

Add a task to the queue: $ARGUMENTS

1. Parse the arguments for:
   - Task description
   - Due date (if mentioned, e.g., "by Friday", "March 25", "tomorrow")
   - Priority (if mentioned, otherwise default to medium)
2. Format as a task queue entry:
   - One-time: `- [ ] **[ONCE YYYY-MM-DD]** Task description`
   - No date: `- [ ] **[OPEN]** Task description`
3. Append to the "One-Time Tasks" section of `_agent/task-queue.md`.
4. Confirm via Telegram: "Added: [task] [due date if any]"
```

### .claude/skills/remember/SKILL.md

```markdown
---
name: remember
description: Save a piece of information to the appropriate context file. Use when told to remember something or when important information is shared.
user-invocable: true
---

Remember this information: $ARGUMENTS

1. Analyze what kind of information this is:
   - Personal preference → `_context/about-me.md`
   - About a person → `_context/contacts.md`
   - About a project → `_context/projects.md`
   - A decision with reasoning → `_context/decisions.md`
   - A goal or priority → `_context/goals.md`
   - A routine or habit → `_context/routines.md`
   - Doesn't fit any category → `_context/about-me.md` under Quirks & Preferences
2. Read the target file.
3. Add the information in the appropriate section.
   If no section fits, create one.
4. Confirm via Telegram: "Remembered: [brief summary]. Saved to [filename]."
```

### How to create your own skill

1. Create the directory:
```bash
mkdir -p .claude/skills/my-skill
```

2. Create `SKILL.md` with frontmatter + instructions:
```markdown
---
name: my-skill
description: One sentence. Claude uses this to decide when to auto-invoke.
user-invocable: true
---

Instructions for the skill. Use imperative verbs.
Reference $ARGUMENTS for user input.
Reference $0, $1, $2 for positional arguments.
Keep under 500 words — skills load into context.
```

3. (Optional) Add supporting files in the same directory:
```
.claude/skills/my-skill/
├── SKILL.md          # The skill definition
├── template.md       # A template the skill references
├── examples/         # Example outputs
└── helper.sh         # A script the skill can invoke
```

Reference supporting files in the skill with relative paths.

**Key frontmatter fields:**
| Field | Purpose |
|-------|---------|
| `name` | Becomes the `/slash-command` |
| `description` | Helps Claude auto-invoke; shown in `/skills` list |
| `user-invocable` | `true` = appears as `/command`; `false` = agent-only |
| `allowed-tools` | Restrict which tools the skill can use |
| `effort` | Override effort level when skill is invoked |

**Tips:**
- Keep skills focused — one workflow per skill
- Be directive, not conversational ("Read the file" not "Could you read the file?")
- Include output format expectations
- Skills share the main session context (unlike subagents which get their own)
- Use subagents for delegated work, skills for orchestration

---

## Step 6: Hooks Configuration

Hooks run automatically on Claude Code lifecycle events. Add these to your project settings.

### .claude/settings.json

```json
{
  "hooks": {
    "SessionStart": [
      {
        "type": "command",
        "command": "echo 'Session started at '$(date) >> _agent/session-log.md"
      }
    ],
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "bash .claude/hooks/validate-bash.sh"
          }
        ]
      },
      {
        "matcher": "Write",
        "hooks": [
          {
            "type": "command",
            "command": "bash .claude/hooks/guard-vault-boundary.sh"
          }
        ]
      }
    ]
  },
  "permissions": {
    "allow": [
      "Read",
      "Bash(cat *)",
      "Bash(ls *)",
      "Bash(grep *)",
      "Bash(find *)",
      "Bash(head *)",
      "Bash(tail *)",
      "Bash(wc *)",
      "Bash(date *)",
      "Bash(git log *)",
      "Bash(git status *)",
      "Bash(git diff *)"
    ]
  },
  "mcpServers": {
    "google-calendar": {
      "command": "npx",
      "args": ["-y", "@anthropic-ai/mcp-server-google-calendar"]
    }
  }
}
```

### .claude/hooks/validate-bash.sh

This hook blocks dangerous bash commands. Claude Code passes hook input as JSON via stdin.

```bash
#!/bin/bash
# Read the command from stdin (JSON with tool_input.command)
INPUT=$(cat)
COMMAND=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('tool_input',{}).get('command',''))" 2>/dev/null)

# Block dangerous patterns
BLOCKED_PATTERNS=(
  "rm -rf /"
  "rm -rf ~"
  "rm -rf \$HOME"
  "mkfs"
  "dd if="
  ":(){ :|:& };:"
  "> /dev/sd"
  "chmod -R 777 /"
  "curl.*| bash"
  "wget.*| bash"
  "curl.*| sh"
  "wget.*| sh"
)

for pattern in "${BLOCKED_PATTERNS[@]}"; do
  if echo "$COMMAND" | grep -qiF "$pattern"; then
    echo "BLOCKED: Command matches dangerous pattern: $pattern" >&2
    exit 2  # Exit code 2 = block the operation
  fi
done

exit 0  # Allow the command
```

### .claude/hooks/guard-vault-boundary.sh

This hook blocks file writes outside your vault.

```bash
#!/bin/bash
# Source central config for vault path
source "$HOME/.claude-agent.env"

INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('tool_input',{}).get('file_path',''))" 2>/dev/null)

# Resolve to absolute path
ABS_PATH=$(cd "$(dirname "$FILE_PATH")" 2>/dev/null && pwd)/$(basename "$FILE_PATH") 2>/dev/null

# Check if the file is inside the vault
if [[ "$ABS_PATH" != "$VAULT_PATH"* ]]; then
  echo "BLOCKED: Write operation outside vault boundary. Target: $FILE_PATH" >&2
  exit 2
fi

exit 0
```

Make both hooks executable:

```bash
chmod +x /path/to/your/vault/.claude/hooks/validate-bash.sh
chmod +x /path/to/your/vault/.claude/hooks/guard-vault-boundary.sh
```

---

## Step 7: Context Files

### _context/about-me.md

```markdown
# About Me

## Basics
- Name: [Your Name]
- Location: [Your City]
- Timezone: [e.g., America/New_York]

## Preferences
- Communication style: [direct/casual/formal]
- Morning routine: [brief description]
- Preferred email tone: [professional but warm / casual / etc.]
- Email sign-off: [e.g., "Best," / "Thanks," / "Cheers,"]

## Work
- Role: [Your role]
- Company: [Your company, if applicable]
- Key tools: [e.g., Slack, GitHub, Linear, Google Workspace]
- Work hours: [e.g., 9am-6pm ET, no meetings before 10am]

## Priorities (update regularly)
1. [Current top priority]
2. [Second priority]
3. [Third priority]

## Quirks & Preferences
- [e.g., I hate meetings before 10am]
- [e.g., Always use bullet points in summaries]
- [e.g., Prefer short emails, max 5 sentences]
- [e.g., When I say "quick" I mean < 2 sentences]
```

### _agent/task-queue.md

```markdown
# Task Queue

## Recurring Tasks
- [ ] **[DAILY 09:00]** Morning briefing: run @triage on inbox, check calendar via @calendar-assistant, summarize tasks, flag urgent items. Send summary via Telegram.
- [ ] **[DAILY 17:00]** End-of-day: update session-log, write session summary, flag incomplete tasks. Send wrap-up via Telegram.
- [ ] **[WEEKLY MON 10:00]** Weekly review: update projects.md, review goals.md, clean up completed tasks, archive old session logs.
- [ ] **[WEEKLY FRI 16:00]** Weekly summary: write a digest of what was accomplished this week. Send via Telegram.

## One-Time Tasks
<!-- Add tasks here with target dates -->

## Completed
<!-- Move completed tasks here with completion date -->
```

---

## Step 8: Launch Script

Save as `~/start-agent.sh`:

```bash
#!/bin/bash

# Source central config
source "$HOME/.claude-agent.env"

# Kill existing session if it exists
tmux kill-session -t $CLAUDE_SESSION_NAME 2>/dev/null

# Create new tmux session
tmux new-session -d -s $CLAUDE_SESSION_NAME -c "$VAULT_PATH"

# Build the claude command
CMD="cd $VAULT_PATH && claude --model $CLAUDE_MODEL"

# Add channel if configured
if [[ -n "$CLAUDE_CHANNEL" ]]; then
  CMD="$CMD --channels $CLAUDE_CHANNEL"
fi

# Add permission skip if configured
if [[ "$SKIP_PERMISSIONS" == "true" ]]; then
  CMD="$CMD --dangerously-skip-permissions"
fi

# Launch Claude Code inside tmux
tmux send-keys -t $CLAUDE_SESSION_NAME "$CMD" Enter

echo "========================================"
echo "  Claude Agent started"
echo "========================================"
echo "  Model:    $CLAUDE_MODEL"
echo "  Channel:  ${CLAUDE_CHANNEL:-none}"
echo "  Perms:    $([ "$SKIP_PERMISSIONS" == "true" ] && echo "SKIPPED" || echo "interactive")"
echo "  Attach:   tmux attach -t $CLAUDE_SESSION_NAME"
echo "  Detach:   Ctrl+B then D"
echo "  Voice:    /voice (when attached)"
echo "  Status:   tmux ls"
echo "========================================"
```

```bash
chmod +x ~/start-agent.sh
```

---

## Step 9: Scheduled Tasks

### In-Session Scheduling with /loop

After Claude Code starts, it should auto-establish these based on CLAUDE.md instructions. You can also set them manually or via Telegram:

```
/loop 30m Check _agent/inbox.md for new tasks. If anything new, run @triage to categorize, then process items. Update session log.

/loop 1h Scan _context/projects.md for deadlines within 48 hours. If any found, send me a Telegram warning with the project name and deadline.
```

### System Cron Backup

Save as `~/agent-cron.sh`:

```bash
#!/bin/bash

# Source central config
source "$HOME/.claude-agent.env"

LOG_FILE="$VAULT_PATH/_agent/cron-log.md"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M')

cd "$VAULT_PATH"

# If live tmux session is running, skip — it handles everything
if tmux has-session -t $CLAUDE_SESSION_NAME 2>/dev/null; then
    echo "[$TIMESTAMP] Live session active, skipping cron" >> "$LOG_FILE"
    exit 0
fi

# Session is down — run headless to process due tasks
RESULT=$(claude -p "
You are running as a scheduled cron task at $TIMESTAMP.
Your Telegram channel is NOT active in this headless session.
Follow your startup protocol from CLAUDE.md (skip Telegram steps).
Check _agent/task-queue.md for any tasks due now.
Process what's due. Update session log. Write output to outbox.md.
If anything urgent needs my attention, write it to _agent/errors.md.
Be concise. Only process tasks due at this time.
" --model $CLAUDE_MODEL --max-turns $CLAUDE_MAX_TURNS 2>&1)

echo -e "\n## Cron Run: $TIMESTAMP\n$RESULT" >> "$LOG_FILE"
```

```bash
chmod +x ~/agent-cron.sh
crontab -e
```

```cron
# Fallback check every 2 hours (only runs if live session is down)
0 */2 * * * /bin/bash ~/agent-cron.sh

# Git auto-commit vault changes every hour
# NOTE: Update the path below to match VAULT_PATH from ~/.claude-agent.env
0 * * * * source ~/.claude-agent.env && cd "$VAULT_PATH" && git add -A && git commit -m "Auto-commit $(date '+\%Y-\%m-\%d \%H:\%M')" 2>/dev/null
```

---

## Step 10: First-Run Prompt

Start your agent and attach to the session:

```bash
~/start-agent.sh
tmux attach -t claude-agent
```

Paste this prompt:

```
I'm setting up this Obsidian vault as your persistent memory and workspace.
You're connected to Telegram so I can message you from my phone.

Please do the following:

1. Read CLAUDE.md to understand your full instructions.

2. Check the vault structure. Verify _agent/, _context/, _templates/,
   and .claude/agents/ all exist with the required files. Create any
   missing files with sensible defaults.

3. Read _context/about-me.md. If it has placeholder text like "[Your Name]",
   ask me for the details and fill it in.

4. Verify the subagent definitions in .claude/agents/:
   - triage.md
   - email-drafter.md
   - researcher.md
   - calendar-assistant.md
   Confirm they're properly formatted and loadable.

5. Verify the skills in .claude/skills/:
   - morning-briefing, triage-inbox, weekly-review,
     draft-email, add-task, remember
   Run /skills to confirm they all appear.

6. Verify the hooks in .claude/hooks/:
   - validate-bash.sh (should be executable)
   - guard-vault-boundary.sh (should be executable, vault path correct)
   Test each hook by reading it and confirming the vault path matches.

7. Read _agent/task-queue.md and confirm recurring tasks look right.
   Suggest additions based on my about-me.md profile.

8. Do an initial scan of the vault — top-level folders, note count,
   any patterns you notice. Write a brief summary to _agent/scratchpad.md.

9. Write your first session-log entry.

10. Set up /loop tasks:
   - Check inbox every 30 minutes
   - Check for approaching deadlines every hour

11. List what MCP servers are connected and suggest which additional ones
    would be most useful based on my tools in about-me.md.

12. Send me a test message on Telegram confirming everything is working.
    Include:
    - Confirmation the vault structure is set up
    - Number of subagents loaded
    - Number of skills available
    - Number of hooks active
    - Any issues found
    - A brief "ready to go" message

13. Ask me what I'd like you to do first.
```

---

## Step 11: Daily Usage

### Via Telegram (on the go)

Message your bot naturally:

**Tasks:**
- "Add a task: follow up with Dave about the contract by Friday"
- "What's on my queue today?"
- "Mark the London research done"

**Subagent-powered tasks:**
- "Research the best project management tools for a 5-person team" (triggers @researcher)
- "Draft a reply to Sarah declining the meeting politely" (triggers @email-drafter)
- "What does my calendar look like tomorrow?" (triggers @calendar-assistant)
- "Triage my inbox" (triggers @triage)

**Memory:**
- "Remember that I prefer window seats on flights"
- "What decisions did we make about Project Alpha?"
- "Update my priorities — the product launch is now #1"

**Proactive requests:**
- "Every morning at 9am, send me a briefing with calendar, tasks, and deadlines"
- "Monitor my GitHub repo for new issues and tell me about them"

### At the Terminal (at your desk)

```bash
tmux attach -t claude-agent
```

**Voice mode:**
```
/voice
```
Then hold spacebar to speak, release to send. Great for quick instructions while your hands are busy.

**Plan mode for complex tasks:**
```
/plan Reorganize the project structure for Q2 — review all active projects,
archive completed ones, update goals and priorities.
```

**Deep thinking:**
```
ultrathink — Analyze the tradeoffs between the three vendor proposals
in _agent/inbox.md and write a recommendation with reasoning to
_context/decisions.md.
```

**Agent Teams for big parallel work:**
```
Create a team: one agent reviews all project deadlines, another
drafts status update emails for each stakeholder, and a third
researches industry benchmarks for our Q2 targets.
```

---

## Step 12: MCP Server Configuration

Add servers incrementally to `.claude/settings.json` under `mcpServers`. Start minimal and expand.

### Recommended progression

**Phase 1 — Low risk, high utility:**
```json
{
  "google-calendar": {
    "command": "npx",
    "args": ["-y", "@anthropic-ai/mcp-server-google-calendar"]
  }
}
```

**Phase 2 — Moderate risk:**
```json
{
  "github": {
    "command": "npx",
    "args": ["-y", "@modelcontextprotocol/server-github"],
    "env": { "GITHUB_TOKEN": "your-token" }
  },
  "google-drive": {
    "command": "npx",
    "args": ["-y", "@anthropic-ai/mcp-server-google-drive"]
  }
}
```

**Phase 3 — Higher risk (add only if needed):**
```json
{
  "gmail": {
    "command": "npx",
    "args": ["-y", "@anthropic-ai/mcp-server-gmail"]
  },
  "slack": {
    "command": "npx",
    "args": ["-y", "@anthropic-ai/mcp-server-slack"],
    "env": { "SLACK_BOT_TOKEN": "your-token" }
  }
}
```

**Security note:** Each MCP server expands what a prompt injection could reach. The subagent architecture helps here — scope each MCP server to a specific subagent rather than giving the main agent access to everything.

---

## Step 13: Auto-Start on Boot (Optional)

### macOS (launchd)

Create `~/Library/LaunchAgents/com.claude.agent.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.claude.agent</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>/Users/YOURUSERNAME/start-agent.sh</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardOutPath</key>
    <string>/tmp/claude-agent.log</string>
    <key>StandardErrorPath</key>
    <string>/tmp/claude-agent-err.log</string>
</dict>
</plist>
```

```bash
launchctl load ~/Library/LaunchAgents/com.claude.agent.plist
```

### Linux (systemd)

Create `~/.config/systemd/user/claude-agent.service`:

```ini
[Unit]
Description=Claude Code Agent with Telegram
After=network.target

[Service]
Type=forking
ExecStart=/bin/bash /home/YOURUSERNAME/start-agent.sh
Restart=on-failure
RestartSec=30

[Install]
WantedBy=default.target
```

```bash
systemctl --user enable claude-agent
systemctl --user start claude-agent
```

---

## Step 14: Git-Backed Vault

Track all changes for auditability and rollback:

```bash
source ~/.claude-agent.env
cd "$VAULT_PATH"
git init
cat <<'EOF' >> .gitignore
.obsidian/workspace.json
.obsidian/workspace-mobile.json
.obsidian/cache
.claude/memory/
MEMORY.md
EOF
git add -A
git commit -m "Initial vault setup"
```

**Note:** We gitignore `MEMORY.md` and `.claude/memory/` because these are auto-generated by Claude Code and change frequently. Your structured `_context/` files and `_agent/` files are the source of truth — those are tracked.

---

## Security Checklist

- [ ] Central config `~/.claude-agent.env` has correct vault path and model
- [ ] API tokens are in `~/.claude-agent.env` (outside the vault), not in vault files
- [ ] Telegram bot paired only to your user ID, allowlist mode enabled
- [ ] Vault is local-only (not cloud-synced unless you choose to)
- [ ] PreToolUse hooks active: validate-bash.sh and guard-vault-boundary.sh
- [ ] Subagents use least-privilege tool access (triage is read-only, etc.)
- [ ] MCP servers added incrementally, scoped to subagents where possible
- [ ] No Gmail MCP unless specifically needed
- [ ] Git tracking enabled for full audit trail
- [ ] `--max-turns` set on all `claude -p` cron invocations
- [ ] No API keys in plain text in the vault (tokens live in `~/.claude-agent.env`)
- [ ] Decided on `--dangerously-skip-permissions` with full understanding of tradeoffs
- [ ] Hook scripts are executable and vault path is correct
- [ ] Periodically review `_agent/session-log.md` to audit agent actions
- [ ] Periodically review `MEMORY.md` to see what Claude has auto-learned

---

## Architecture Comparison

| Aspect | This Setup | OpenClaw |
|--------|-----------|----------|
| Messaging | Telegram via Channels | 20+ platforms |
| Memory | Obsidian vault + auto-memory + session memory | Custom DB + local files |
| Scheduling | /loop + cron + hooks | Built-in daemon |
| Tools | MCP servers (curated) | Community skill marketplace |
| Specialization | Custom subagents with scoped permissions | Single agent, broad access |
| Safety | Hooks + subagent isolation + allowlist | Broad permissions, unvetted skills |
| Attack surface | Narrow (1 channel, scoped MCP, hooks) | Wide (many channels, community skills) |
| Voice | /voice push-to-talk at terminal | Platform-dependent |
| Context window | 1M tokens (Opus 4.6 on Max) | Varies by model |
| Deep thinking | ultrathink on demand | Model-dependent |
| Parallel work | Agent Teams | Not built-in |
| Setup effort | ~45 minutes | ~15 minutes |
| Customization | Full control, single config file | Plugin-based |
| Modularity | Swap model/channel/agents/hooks independently | Monolithic gateway |

---

## Troubleshooting

**Telegram bot doesn't respond:**
Confirm Claude Code is running with `--channels`. Check bot token. Verify Bun is installed (`bun --version`). Attach to tmux and check for errors.

**Permission prompts block Telegram:**
Without `--dangerously-skip-permissions`, Claude pauses on approval. Attach to tmux to approve, or enable the flag if your hooks provide sufficient guardrails.

**Subagents not loading:**
Run `/agents` in Claude Code to see available agents. Verify `.claude/agents/` files have valid YAML frontmatter. Check that the `---` delimiters are present.

**Hooks not firing:**
Check `.claude/settings.json` for correct hook configuration. Verify hook scripts are executable (`chmod +x`). Test hooks manually: `echo '{"tool_input":{"command":"ls"}}' | bash .claude/hooks/validate-bash.sh`

**CLAUDE.md not being read:**
Claude Code must be launched from the vault root. Verify with `pwd` inside tmux.

**Context too large:**
Use `/compact`. The 1M window is generous but not infinite. Keep `_context/` files concise. Archive old session logs to `_agent/archive/`. Use `/context` to see what's consuming the most space and get optimization suggestions.

**/loop tasks disappeared:**
They're session-scoped — if the session restarted, they're gone. CLAUDE.md instructs the agent to re-establish them on startup. You can also re-send via Telegram.

**Auto-memory conflicts with vault:**
MEMORY.md is Claude's auto-generated file. Your `_context/` files are the authoritative source. If they conflict, `_context/` wins. Add a note in CLAUDE.md if you notice drift.

**Voice mode not working:**
Run `/voice` to activate. If it doesn't start, try toggling it off and on. Check that your microphone is accessible from the terminal. The push-to-talk key (spacebar by default) is customizable in `keybindings.json`.

---

## Appendix: How to Modify Everything

This setup is designed so each component is a separate, swappable piece. Here's how to change anything.

### Where everything lives (reference)

| What | Where | Format |
|------|-------|--------|
| Central config | `~/.claude-agent.env` | bash env vars |
| Agent instructions | `VAULT/CLAUDE.md` | markdown |
| Subagents | `VAULT/.claude/agents/*.md` | markdown + YAML frontmatter |
| Skills | `VAULT/.claude/skills/*/SKILL.md` | markdown + YAML frontmatter |
| Hooks | `VAULT/.claude/hooks/*.sh` | bash scripts |
| Hook config | `VAULT/.claude/settings.json` | JSON |
| MCP servers | `VAULT/.claude/settings.json` | JSON |
| Permissions | `VAULT/.claude/settings.json` | JSON |
| Context/memory | `VAULT/_context/*.md` | markdown |
| Tasks/state | `VAULT/_agent/*.md` | markdown |
| Launch script | `~/start-agent.sh` | bash (reads .env) |
| Cron script | `~/agent-cron.sh` | bash (reads .env) |
| Boot service | LaunchAgent or systemd unit | plist/ini |
| Telegram token | Plugin config (set during install) | managed by plugin |

---

### Switch models

Edit one line in `~/.claude-agent.env`:

```bash
CLAUDE_MODEL="sonnet"   # was "opus"
```

Restart: `~/start-agent.sh`

Valid values: `opus`, `sonnet`, `haiku`. You can also use full model strings like `claude-sonnet-4-6` if needed.

To use different models for different subagents, set the `model` field in their frontmatter:

```yaml
# In .claude/agents/triage.md
---
model: haiku    # Fast and cheap for triage
---
```

```yaml
# In .claude/agents/researcher.md
---
model: opus     # Best reasoning for research
---
```

The main session uses whatever `CLAUDE_MODEL` is set to. Subagents override independently.

---

### Add a new subagent

1. Create a new file in `.claude/agents/`:

```bash
touch .claude/agents/my-new-agent.md
```

2. Add YAML frontmatter + instructions:

```markdown
---
name: my-new-agent
description: One sentence describing what this agent does.
tools:
  - Read           # What tools it can use
  - Write
  - Bash
model: sonnet      # Optional: override the session model
effort: medium     # low | medium | high
memory: .claude/memory/my-new-agent/   # Optional: persistent memory
---

You are [role description]. When invoked:
1. [Step one]
2. [Step two]
3. [Report back to parent]
```

3. Reference it in CLAUDE.md so the main agent knows to use it:

```markdown
- **@my-new-agent** — [description of when to use it]
```

That's it. No restart needed — Claude Code picks up new agent files dynamically. Run `/agents` to verify it's loaded.

**Available frontmatter fields:** `name`, `description`, `prompt`, `tools`, `disallowedTools`, `model`, `permissionMode`, `mcpServers`, `hooks`, `maxTurns`, `skills`, `memory`, `effort`, `background`, `isolation`.

---

### Add a new MCP server

1. Add to `.claude/settings.json` under `mcpServers`:

```json
{
  "mcpServers": {
    "existing-server": { ... },
    "new-server": {
      "command": "npx",
      "args": ["-y", "@some-org/mcp-server-name"],
      "env": {
        "API_TOKEN": "your-token"
      }
    }
  }
}
```

2. (Better) Put the token in `~/.claude-agent.env` and reference it:

```bash
# In ~/.claude-agent.env
NEW_SERVER_TOKEN="your-token"
```

3. (Best) Scope it to a specific subagent instead of the main session:

```yaml
# In .claude/agents/some-agent.md
---
name: some-agent
mcpServers:
  - new-server
---
```

This way the main agent can't accidentally use it, reducing prompt injection risk.

---

### Switch from Telegram to Discord

1. Edit `~/.claude-agent.env`:

```bash
CLAUDE_CHANNEL="plugin:discord@claude-plugins-official"   # was telegram
```

2. Install the Discord plugin (one-time):

```
/plugin install discord@claude-plugins-official
```

3. Set up a Discord bot (Discord Developer Portal → New Application → Bot → copy token)

4. Restart: `~/start-agent.sh`

5. DM your Discord bot to pair

To use **both** Telegram and Discord simultaneously, set:

```bash
CLAUDE_CHANNEL="plugin:telegram@claude-plugins-official,plugin:discord@claude-plugins-official"
```

To **disable all channels** (terminal-only mode):

```bash
CLAUDE_CHANNEL=""
```

---

### Add a new hook

1. Write the hook script in `.claude/hooks/`:

```bash
#!/bin/bash
# .claude/hooks/my-hook.sh
INPUT=$(cat)
# ... your logic ...
# exit 0 = allow, exit 2 = block
exit 0
```

```bash
chmod +x .claude/hooks/my-hook.sh
```

2. Register it in `.claude/settings.json`:

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          { "type": "command", "command": "bash .claude/hooks/my-hook.sh" }
        ]
      }
    ]
  }
}
```

**Hook events you can use:**
| Event | When it fires | Can block? |
|-------|--------------|------------|
| `SessionStart` | Session opens or resumes | No |
| `SessionEnd` | Session closes | No |
| `UserPromptSubmit` | Before your message reaches Claude | Yes (exit 2) |
| `PreToolUse` | Before a tool runs | Yes (exit 2) |
| `PostToolUse` | After a tool runs | No |
| `PreCompact` | Before context compaction | No |
| `Notification` | When Claude sends a notification | No |
| `Stop` | When Claude tries to stop | Yes (exit 2) |
| `SubagentStart` | When a subagent spawns | No |
| `SubagentStop` | When a subagent finishes | Yes (exit 2) |

**HTTP hooks** (no local script needed):

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "type": "http",
        "url": "https://your-webhook.example.com/hook",
        "matcher": "Write"
      }
    ]
  }
}
```

---

### Add a new skill

1. Create the directory and file:

```bash
mkdir -p .claude/skills/my-workflow
```

2. Create `SKILL.md`:

```markdown
---
name: my-workflow
description: What this skill does. Claude uses this to decide when to auto-invoke.
user-invocable: true
---

Do the thing. Steps:
1. Step one
2. Step two
3. Report results
```

3. (Optional) Add to CLAUDE.md's skills list so the agent knows about it.

4. Test it: type `/my-workflow` in Claude Code or via Telegram.

No restart needed — skills are picked up dynamically.

---

### Add a new context file

1. Create the file in `_context/`:

```bash
touch _context/health.md
```

2. Add it to the startup protocol in CLAUDE.md:

```markdown
## Session Startup Protocol
...
8. Read `_context/health.md` for health and fitness preferences
```

3. (Optional) Create a subagent that specializes in this context area.

---

### Change the vault structure

The vault layout is just a convention — there's nothing hardcoded about folder names except what's referenced in CLAUDE.md. To restructure:

1. Move the folders
2. Update all references in CLAUDE.md
3. Update any subagent prompts that reference specific paths
4. The hooks only care about "inside vault vs outside vault" — folder names don't matter

---

### Run on a VPS / cloud server (always-on)

The same setup works on any Linux server:

1. Copy your vault to the server
2. Copy `~/.claude-agent.env` to the server
3. Install Claude Code, Bun, tmux, Node.js
4. Authenticate Claude Code (`claude` → sign in)
5. Run `~/start-agent.sh`
6. Enable the systemd service (Step 13) for boot persistence

Now you have a true 24/7 agent. Message it from Telegram anywhere in the world, and it runs on server hardware without your laptop being open.

**Security note:** On a VPS, you almost certainly want `--dangerously-skip-permissions` since you can't easily attach to the tmux session to approve prompts. Make sure your hooks are solid before enabling this.

---

### Scale to multiple agents for different domains

You can run multiple independent instances:

```bash
# In ~/.claude-agent.env, add:
CLAUDE_SESSION_NAME_WORK="claude-work"
CLAUDE_SESSION_NAME_PERSONAL="claude-personal"
```

Create separate vaults with separate CLAUDE.md files, separate Telegram bots, and separate tmux sessions. Each is fully independent.

---

### Migrate away from Obsidian

If you outgrow Obsidian or want to use a database:

1. The `_context/` and `_agent/` files are plain markdown — trivially portable
2. Replace file reads in CLAUDE.md with MCP server calls to your new backend
3. Create a custom MCP server that reads/writes to Supabase/Firebase/Postgres
4. Subagent prompts that reference file paths get updated to use MCP tools instead

The CLAUDE.md instruction layer stays the same — you're just swapping the storage backend underneath.

---

### Quick reference: what to restart when

| Changed | Restart needed? |
|---------|----------------|
| `~/.claude-agent.env` | Yes — run `~/start-agent.sh` |
| `CLAUDE.md` | No — read on next session start or /compact |
| Subagent `.md` files | No — picked up dynamically |
| Skill `SKILL.md` files | No — picked up dynamically |
| `.claude/settings.json` | Yes — restart Claude Code |
| Hook `.sh` scripts | No — called fresh each time |
| `_context/*.md` files | No — read when referenced |
| MCP server config | Yes — restart Claude Code |
| Telegram bot token | Yes — reconfigure plugin |
| Cron schedule | No — `crontab -e` takes effect immediately |
