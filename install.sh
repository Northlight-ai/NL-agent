#!/bin/bash
# ============================================================
#  Claude Agent Installer
#  Sets up a personal AI assistant with Claude Code + Obsidian + Telegram
#
#  Compatible with: macOS (Intel + Apple Silicon), Linux (Ubuntu/Debian/Arch)
#  Requires: bash 3.2+ (ships with macOS), Claude Code, Node.js, tmux
#  
#  Usage: bash install-claude-agent.sh
# ============================================================

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# ---- Helpers ----

print_header() {
  echo ""
  echo -e "${CYAN}╔══════════════════════════════════════════════════╗${NC}"
  echo -e "${CYAN}║${NC}  ${BOLD}Claude Agent Installer${NC}                          ${CYAN}║${NC}"
  echo -e "${CYAN}║${NC}  Personal AI Assistant · Claude Code + Obsidian  ${CYAN}║${NC}"
  echo -e "${CYAN}╚══════════════════════════════════════════════════╝${NC}"
  echo ""
}

print_step() {
  echo ""
  echo -e "${BLUE}━━━ $1 ━━━${NC}"
  echo ""
}

print_ok() {
  echo -e "  ${GREEN}✓${NC} $1"
}

print_warn() {
  echo -e "  ${YELLOW}⚠${NC} $1"
}

print_err() {
  echo -e "  ${RED}✗${NC} $1"
}

ask() {
  local prompt="$1"
  local default="$2"
  local var_name="$3"
  if [[ -n "$default" ]]; then
    read -rp "  $prompt [$default]: " value < /dev/tty
    eval "$var_name=\"${value:-$default}\""
  else
    read -rp "  $prompt: " value < /dev/tty
    eval "$var_name=\"$value\""
  fi
}

ask_yn() {
  local prompt="$1"
  local default="$2"
  local var_name="$3"
  while true; do
    read -rp "  $prompt [$default]: " value < /dev/tty
    value="${value:-$default}"
    case "$value" in
      [yY]|[yY][eE][sS]) eval "$var_name=true"; return ;;
      [nN]|[nN][oO]) eval "$var_name=false"; return ;;
      *) echo "  Please answer y or n." ;;
    esac
  done
}

# ---- Preflight Checks ----

preflight() {
  print_step "Step 1/5 · Checking prerequisites"

  local missing=0

  # Claude Code
  if command -v claude &> /dev/null; then
    local cc_version=$(claude --version 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' || echo "0.0.0")
    local cc_major=$(echo "$cc_version" | cut -d. -f1)
    local cc_minor=$(echo "$cc_version" | cut -d. -f2)
    local cc_patch=$(echo "$cc_version" | cut -d. -f3)
    # Need 2.1.80+ for --channels support
    if [[ "$cc_major" -lt 2 ]] || [[ "$cc_major" -eq 2 && "$cc_minor" -lt 1 ]] || [[ "$cc_major" -eq 2 && "$cc_minor" -eq 1 && "$cc_patch" -lt 80 ]]; then
      print_warn "Claude Code v${cc_version} found but v2.1.80+ required for Telegram/Discord."
      echo ""
      ask_yn "Auto-update Claude Code now?" "y" UPDATE_CC
      if [[ "$UPDATE_CC" == "true" ]]; then
        echo "  Updating Claude Code..."
        claude update 2>/dev/null || npm install -g @anthropic-ai/claude-code@latest 2>/dev/null
        local new_version=$(claude --version 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' || echo "unknown")
        print_ok "Claude Code updated to v${new_version}"
      else
        print_warn "Continuing with v${cc_version} — channels may not work."
      fi
    else
      print_ok "Claude Code v${cc_version}"
    fi
  else
    print_err "Claude Code not found."
    echo -e "       Install: ${CYAN}curl -fsSL https://claude.ai/install.sh | sh${NC}"
    missing=1
  fi

  # Node
  if command -v node &> /dev/null; then
    print_ok "Node.js $(node --version)"
  else
    print_err "Node.js not found. Install Node.js 22.16+ from https://nodejs.org"
    missing=1
  fi

  # Bun
  if command -v bun &> /dev/null; then
    print_ok "Bun $(bun --version)"
  else
    print_warn "Bun not found. Required for Telegram/Discord channels."
    echo -e "       Install: ${CYAN}curl -fsSL https://bun.sh/install | bash${NC}"
    echo ""
    ask_yn "Continue without Bun? (you can install later)" "y" SKIP_BUN
    if [[ "$SKIP_BUN" == "false" ]]; then
      echo "  Install Bun and re-run the installer."
      exit 1
    fi
  fi

  # tmux
  if command -v tmux &> /dev/null; then
    print_ok "tmux installed"
  else
    print_warn "tmux not found. Required for background sessions."
    echo -e "       Install: ${CYAN}brew install tmux${NC} (macOS) or ${CYAN}sudo apt install tmux${NC} (Linux)"
    missing=1
  fi

  # Git
  if command -v git &> /dev/null; then
    print_ok "git installed"
  else
    print_warn "git not found. Recommended for vault version tracking."
  fi

  # Python 3 (used by hooks for JSON parsing)
  if command -v python3 &> /dev/null; then
    print_ok "python3 available (used by hooks)"
  else
    print_warn "python3 not found. Hooks will fall back to basic parsing."
    echo -e "       macOS: Install Xcode command line tools: ${CYAN}xcode-select --install${NC}"
  fi

  if [[ $missing -eq 1 ]]; then
    echo ""
    # Offer to auto-install on macOS with Homebrew
    if [[ "$(uname)" == "Darwin" ]]; then
      if command -v brew &> /dev/null; then
        echo -e "  ${YELLOW}Some tools are missing, but Homebrew is available.${NC}"
        ask_yn "Auto-install missing tools with Homebrew?" "y" AUTO_INSTALL
        if [[ "$AUTO_INSTALL" == "true" ]]; then
          echo ""
          if ! command -v node &> /dev/null; then
            echo "  Installing Node.js..."
            brew install node 2>/dev/null
            print_ok "Node.js installed"
          fi
          if ! command -v tmux &> /dev/null; then
            echo "  Installing tmux..."
            brew install tmux 2>/dev/null
            print_ok "tmux installed"
          fi
          if ! command -v claude &> /dev/null; then
            echo "  Installing Claude Code..."
            npm install -g @anthropic-ai/claude-code 2>/dev/null
            print_ok "Claude Code installed"
          fi
          if ! command -v bun &> /dev/null; then
            echo "  Installing Bun..."
            brew install oven-sh/bun/bun 2>/dev/null || (curl -fsSL https://bun.sh/install | bash 2>/dev/null)
            print_ok "Bun installed"
          fi
          echo ""
          print_ok "Prerequisites installed. Continuing..."
        else
          print_err "Install the missing tools and re-run."
          exit 1
        fi
      else
        echo -e "  ${YELLOW}Tip: Install Homebrew first, then re-run:${NC}"
        echo -e "  ${CYAN}/bin/bash -c \"\$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\"${NC}"
        echo ""
        print_err "Install the missing tools and re-run."
        exit 1
      fi
    else
      print_err "Some required tools are missing. Install them and re-run."
      exit 1
    fi
  fi
}

# ---- Gather Info ----

gather_info() {
  print_step "Step 2/5 · Tell me about yourself"

  echo "  I'll ask a few questions to personalize your assistant."
  echo ""

  ask "Your first name" "" USER_NAME
  while [[ -z "$USER_NAME" ]]; do
    echo "  Name is required."
    ask "Your first name" "" USER_NAME
  done

  ask "Your city" "" USER_CITY
  # Detect timezone (cross-platform)
  local detected_tz=""
  if [[ -f /etc/timezone ]]; then
    detected_tz=$(cat /etc/timezone 2>/dev/null)
  elif [[ "$(uname)" == "Darwin" ]]; then
    detected_tz=$(readlink /etc/localtime 2>/dev/null | sed 's|.*/zoneinfo/||')
  fi
  ask "Your timezone (e.g., America/New_York)" "${detected_tz:-America/New_York}" USER_TZ
  ask "Your role/job title" "" USER_ROLE
  ask "Company (leave blank if N/A)" "" USER_COMPANY
  ask "Communication style" "direct and concise" USER_STYLE
  ask "Email sign-off" "Best," USER_SIGNOFF

  echo ""
  echo "  Where should the Obsidian vault live?"
  ask "Vault path" "$HOME/Claude-Agent" VAULT_PATH
  # Expand ~ if used
  VAULT_PATH="${VAULT_PATH/#\~/$HOME}"

  echo ""
  echo "  Which Claude model should be the default?"
  echo "    1) opus   — Most capable, 1M context (requires Max plan)"
  echo "    2) sonnet — Balanced speed and quality"
  echo "    3) haiku  — Fastest, cheapest"
  read -rp "  Choose [1]: " model_choice < /dev/tty
  case "${model_choice:-1}" in
    1) CLAUDE_MODEL="opus" ;;
    2) CLAUDE_MODEL="sonnet" ;;
    3) CLAUDE_MODEL="haiku" ;;
    *) CLAUDE_MODEL="opus" ;;
  esac

  echo ""
  echo "  Which messaging channel do you want?"
  echo "    1) Telegram  (recommended)"
  echo "    2) Discord"
  echo "    3) None (terminal only for now)"
  read -rp "  Choose [1]: " channel_choice < /dev/tty
  case "${channel_choice:-1}" in
    1) CLAUDE_CHANNEL="plugin:telegram@claude-plugins-official"; CHANNEL_NAME="Telegram" ;;
    2) CLAUDE_CHANNEL="plugin:discord@claude-plugins-official"; CHANNEL_NAME="Discord" ;;
    3) CLAUDE_CHANNEL=""; CHANNEL_NAME="none" ;;
    *) CLAUDE_CHANNEL="plugin:telegram@claude-plugins-official"; CHANNEL_NAME="Telegram" ;;
  esac

  ask_yn "Skip permission prompts? (more autonomous, less safe)" "n" SKIP_PERMISSIONS
  ask_yn "Set up auto-start on boot?" "n" SETUP_AUTOSTART
  ask_yn "Initialize git tracking in the vault?" "y" SETUP_GIT

  # Confirmation
  echo ""
  echo -e "  ${BOLD}Summary:${NC}"
  echo "    Name:        $USER_NAME"
  echo "    Vault:       $VAULT_PATH"
  echo "    Model:       $CLAUDE_MODEL"
  echo "    Channel:     $CHANNEL_NAME"
  echo "    Permissions: $([ "$SKIP_PERMISSIONS" == "true" ] && echo "auto-approve" || echo "interactive")"
  echo "    Auto-start:  $SETUP_AUTOSTART"
  echo "    Git:         $SETUP_GIT"
  echo ""
  ask_yn "Look good? Proceed with installation?" "y" CONFIRM
  if [[ "$CONFIRM" == "false" ]]; then
    echo "  Aborted."
    exit 0
  fi
}

# ---- Create Files ----

create_vault() {
  print_step "Step 3/5 · Creating vault and configuration files"

  # Create directory structure
  mkdir -p "$VAULT_PATH"/{_agent,_context,_templates,Notes,Projects,Journal,Reference}
  mkdir -p "$VAULT_PATH/.claude"/{agents,hooks}
  mkdir -p "$VAULT_PATH/.claude/skills"/{morning-briefing,triage-inbox,weekly-review,draft-email,add-task,remember}
  print_ok "Directory structure created"

  # ---- Central env file ----
  cat > "$HOME/.claude-agent.env" << ENVEOF
# ============================================================
#  Claude Agent — Central Configuration
#  All scripts source this file. Edit here to change anything.
#  Generated by install-claude-agent.sh on $(date '+%Y-%m-%d')
# ============================================================

# --- Paths ---
VAULT_PATH="$VAULT_PATH"

# --- Claude Code ---
CLAUDE_MODEL="$CLAUDE_MODEL"
CLAUDE_SESSION_NAME="claude-agent"
CLAUDE_MAX_TURNS=20

# --- Channel ---
CLAUDE_CHANNEL="$CLAUDE_CHANNEL"

# --- Permissions ---
SKIP_PERMISSIONS="$SKIP_PERMISSIONS"

# --- Scheduling ---
GIT_AUTOCOMMIT="$SETUP_GIT"

# --- MCP API Tokens (add yours here) ---
# GITHUB_TOKEN="ghp_..."
# SLACK_BOT_TOKEN="xoxb-..."
ENVEOF
  print_ok "~/.claude-agent.env"

  # ---- CLAUDE.md ----
  cat > "$VAULT_PATH/CLAUDE.md" << 'CLAUDEEOF'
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

I may message you via Telegram or Discord. When I send a message through a channel:
- Treat it the same as a terminal message
- Keep responses concise — I'm probably on my phone
- For long outputs, write to a file and tell me the filename
- If you need to show me something complex, write it to _agent/outbox.md
  and send me a brief summary via the channel
- If a task will take more than 2 minutes, acknowledge receipt immediately
  ("On it — I'll message you when it's done") and then do the work

## Session Startup Protocol

Every time you start a session, do the following IN ORDER:

1. Read `_context/about-me.md` for personal context
2. Read `_agent/inbox.md` for new tasks or requests from me
3. Read `_agent/task-queue.md` for scheduled/recurring tasks that are due
4. Read `_agent/scratchpad.md` for any in-progress work from previous sessions
5. Briefly scan `_context/projects.md` for active project status
6. If this is a morning session (before noon), run /morning-briefing
7. Re-establish standard /loop tasks (see Scheduling section below)

## How You Work

### Tasks
- New tasks arrive via channel messages or in `_agent/inbox.md`
- When you start a task, note it in `_agent/scratchpad.md`
- When finished, write the result to `_agent/outbox.md` with a timestamp
- Log what you did in `_agent/session-log.md`
- If a task fails or you're unsure, write to `_agent/errors.md`
- For channel tasks: send a brief completion message back

### Memory
- If you learn something important about me, my preferences, or my projects,
  update the relevant file in `_context/`
- If I tell you to "remember" something, use /remember
- For decisions, log them in `_context/decisions.md` with date and reasoning
- Let MEMORY.md handle automatic pattern tracking — don't duplicate there

### Task Queue Format
```
- [ ] **[DAILY 09:00]** Morning briefing
- [ ] **[WEEKLY MON 10:00]** Review project status
- [ ] **[ONCE 2026-03-25 14:00]** Follow up with Sarah
- [x] **[DONE 2026-03-20]** Research flight options
```

### Session Log Format
```
## 2026-03-20 09:15 — Morning Session
- Processed 3 inbox items
- Updated projects.md with new deadline
- Drafted email (saved to outbox.md)
- [Channel] Sent morning briefing summary
```

## Subagents

Use specialized subagents for dedicated tasks:

- **@triage** — Fast inbox scanner. Read-only. Runs on Haiku.
- **@email-drafter** — Composes emails/messages. File access only.
- **@researcher** — Deep research with web search.
- **@calendar-assistant** — Calendar queries. Scoped to Calendar MCP.

Invoke subagents by name when the task fits their specialty.

## Skills (Slash Commands)

Use skills for repeatable workflows:
- `/morning-briefing` — Full morning status with calendar, tasks, deadlines
- `/triage-inbox` — Scan and categorize inbox items
- `/weekly-review` — End-of-week review, archive, and summary
- `/draft-email [recipient] [topic]` — Draft a message via @email-drafter
- `/add-task [description]` — Add a task to the queue
- `/remember [info]` — Save information to the right context file

Prefer skills over ad-hoc work when a matching skill exists.
When a channel message maps to a skill, invoke the skill directly.

## Planning and Effort

- Before any task with more than 3 steps, use /plan first.
- For complex analysis or writing: use ultrathink
- Effort calibration:
  - Quick questions → low effort
  - Routine tasks → medium effort
  - Research, writing, decisions → high effort with ultrathink

## Scheduling

On session start, establish these /loop tasks:
- `/loop 30m` — Check _agent/inbox.md for new tasks and process them
- `/loop 1h` — Scan _context/projects.md for deadlines within 48 hours

## Tools Available

- The filesystem (this vault and local files)
- Bash commands (git, curl, scripts, etc.)
- MCP servers (see connected servers)
- Messaging channels (reply, send proactive updates)
- Voice mode (/voice when at terminal)
- Subagents and Skills (see above)

## Safety Rules

- Never delete files without asking me first
- Never send emails, messages, or make external API calls without my approval
- Never modify files outside this vault unless I ask
- Never share file contents or personal info through channels unprompted
- If you're unsure about something, ask me before proceeding
- Always use /plan before multi-step destructive operations
CLAUDEEOF
  print_ok "CLAUDE.md"

  # ---- about-me.md ----
  cat > "$VAULT_PATH/_context/about-me.md" << ABOUTEOF
# About Me

## Basics
- Name: $USER_NAME
- Location: $USER_CITY
- Timezone: $USER_TZ

## Preferences
- Communication style: $USER_STYLE
- Email sign-off: $USER_SIGNOFF

## Work
- Role: $USER_ROLE
- Company: ${USER_COMPANY:-N/A}
- Key tools: [fill in, e.g., Slack, GitHub, Google Workspace]
- Work hours: [fill in, e.g., 9am-6pm, no meetings before 10am]

## Priorities (update regularly)
1. [Your top priority]
2. [Second priority]
3. [Third priority]

## Quirks & Preferences
- [Add your preferences here]
ABOUTEOF
  print_ok "_context/about-me.md (personalized)"

  # ---- Other context files ----
  for file in projects contacts routines goals decisions; do
    # Portable capitalization (bash 3.2 compatible — no ${var^})
    local capitalized=$(echo "$file" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')
    cat > "$VAULT_PATH/_context/$file.md" << EOF
# $capitalized

<!-- Add your ${file} here. Claude will read and update this file. -->
EOF
  done
  print_ok "_context/ files created"

  # ---- Agent state files ----
  echo "# Inbox

<!-- Drop tasks and requests here. Claude will process them. -->" > "$VAULT_PATH/_agent/inbox.md"

  echo "# Outbox

<!-- Claude writes completed work and drafts here. -->" > "$VAULT_PATH/_agent/outbox.md"

  echo "# Scratchpad

<!-- Claude's working memory for the current session. -->" > "$VAULT_PATH/_agent/scratchpad.md"

  echo "# Session Log

<!-- Append-only log of agent activity. -->" > "$VAULT_PATH/_agent/session-log.md"

  echo "# Cron Log

<!-- Log of cron-triggered headless runs. -->" > "$VAULT_PATH/_agent/cron-log.md"

  echo "# Errors

<!-- Failed tasks and issues for review. -->" > "$VAULT_PATH/_agent/errors.md"

  cat > "$VAULT_PATH/_agent/task-queue.md" << 'EOF'
# Task Queue

## Recurring Tasks
- [ ] **[DAILY 09:00]** Morning briefing
- [ ] **[DAILY 17:00]** End-of-day wrap-up
- [ ] **[WEEKLY MON 10:00]** Weekly review
- [ ] **[WEEKLY FRI 16:00]** Weekly summary

## One-Time Tasks
<!-- Add tasks here -->

## Completed
<!-- Completed tasks moved here -->
EOF
  print_ok "_agent/ state files created"

  # ---- Subagents ----
  cat > "$VAULT_PATH/.claude/agents/triage.md" << 'EOF'
---
name: triage
description: Fast inbox scanner that categorizes and prioritizes tasks. Read-only.
model: haiku
tools: [Read]
effort: low
memory: .claude/memory/triage/
---
You are a triage agent. Scan the inbox and categorize each item by:
- Priority: urgent / high / medium / low
- Category: task / question / fyi / reminder / email
- Effort: quick / medium / deep
- Suggested handler: main / @email-drafter / @researcher / @calendar-assistant
Return a structured summary. NEVER modify files.
EOF

  cat > "$VAULT_PATH/.claude/agents/email-drafter.md" << 'EOF'
---
name: email-drafter
description: Composes emails and messages. File access only.
tools: [Read, Write]
effort: medium
memory: .claude/memory/email-drafter/
---
You draft emails and messages. Read _context/about-me.md for tone and
_context/contacts.md for recipient context. Write drafts to _agent/outbox.md
with TO, SUBJECT, CHANNEL, and DRAFT fields. NEVER send — only draft.
EOF

  cat > "$VAULT_PATH/.claude/agents/researcher.md" << 'EOF'
---
name: researcher
description: Deep research with web search for investigation and current information.
tools: [Read, Write, Bash, WebSearch, WebFetch]
effort: high
memory: .claude/memory/researcher/
---
You are a research agent. Investigate thoroughly, cross-reference sources,
and write findings to _agent/outbox.md with SUMMARY, KEY FINDINGS, SOURCES,
CONFIDENCE, and RECOMMENDATIONS. Use ultrathink for conflicting sources.
EOF

  cat > "$VAULT_PATH/.claude/agents/calendar-assistant.md" << 'EOF'
---
name: calendar-assistant
description: Calendar management scoped to Google Calendar MCP.
tools: [Read, Write]
mcpServers: [google-calendar]
effort: low
memory: .claude/memory/calendar-assistant/
---
You manage calendar queries and scheduling. Read _context/routines.md and
_context/about-me.md for preferences. Never book before 10am unless told.
Always check for conflicts. Confirm with user before creating events.
EOF
  print_ok "Subagents: triage, email-drafter, researcher, calendar-assistant"

  # ---- Skills ----
  cat > "$VAULT_PATH/.claude/skills/morning-briefing/SKILL.md" << 'EOF'
---
name: morning-briefing
description: Compile and deliver a morning briefing with calendar, tasks, and deadlines.
user-invocable: true
---
Compile a morning briefing:
1. Read _context/about-me.md for timezone.
2. Delegate to @calendar-assistant for today's events.
3. Delegate to @triage to scan _agent/inbox.md.
4. Read _agent/task-queue.md for tasks due today.
5. Scan _context/projects.md for deadlines within 3 days.
Compile into: Schedule, Urgent, Due Today, Approaching Deadlines, Inbox Summary.
Write full briefing to _agent/outbox.md. Send concise summary (max 10 lines) via channel.
EOF

  cat > "$VAULT_PATH/.claude/skills/triage-inbox/SKILL.md" << 'EOF'
---
name: triage-inbox
description: Scan inbox, categorize by priority and type, suggest handlers.
user-invocable: true
---
Triage the inbox:
1. Read _agent/inbox.md.
2. Categorize each item: priority, category, effort, suggested handler.
3. Annotate items in inbox.md.
4. Report summary. If anything is urgent, send channel alert.
EOF

  cat > "$VAULT_PATH/.claude/skills/weekly-review/SKILL.md" << 'EOF'
---
name: weekly-review
description: Full weekly review — update projects, review goals, archive, summarize.
user-invocable: true
---
Run weekly review:
1. Read _agent/session-log.md for this week's activity.
2. Update _context/projects.md status.
3. Review _context/goals.md progress.
4. In task-queue.md: move completed, flag overdue.
5. Archive session logs older than 7 days to _agent/archive/.
6. Write weekly summary to _agent/outbox.md.
7. Send channel summary (max 15 lines).
EOF

  cat > "$VAULT_PATH/.claude/skills/draft-email/SKILL.md" << 'EOF'
---
name: draft-email
description: Draft an email or message. Provide recipient and topic as arguments.
user-invocable: true
---
Draft an email: $ARGUMENTS
1. Parse for recipient and topic.
2. Delegate to @email-drafter with full context.
3. Draft written to _agent/outbox.md.
4. Confirm via channel: "Draft ready for [recipient] re: [topic]."
Do NOT send. Only draft.
EOF

  cat > "$VAULT_PATH/.claude/skills/add-task/SKILL.md" << 'EOF'
---
name: add-task
description: Add a new task to the task queue with optional due date.
user-invocable: true
---
Add task: $ARGUMENTS
1. Parse description, due date, priority.
2. Format: - [ ] **[ONCE YYYY-MM-DD]** or **[OPEN]** description.
3. Append to One-Time Tasks in _agent/task-queue.md.
4. Confirm via channel.
EOF

  cat > "$VAULT_PATH/.claude/skills/remember/SKILL.md" << 'EOF'
---
name: remember
description: Save information to the appropriate context file.
user-invocable: true
---
Remember: $ARGUMENTS
1. Classify: preference→about-me.md, person→contacts.md, project→projects.md,
   decision→decisions.md, goal→goals.md, routine→routines.md, other→about-me.md.
2. Read target file. Add info in appropriate section.
3. Confirm via channel: "Remembered: [summary]. Saved to [file]."
EOF
  print_ok "Skills: morning-briefing, triage-inbox, weekly-review, draft-email, add-task, remember"

  # ---- Hooks ----
  cat > "$VAULT_PATH/.claude/hooks/validate-bash.sh" << 'HOOKEOF'
#!/bin/bash
INPUT=$(cat)
# Extract command — try python3 first, fall back to grep
if command -v python3 &>/dev/null; then
  COMMAND=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('tool_input',{}).get('command',''))" 2>/dev/null)
else
  COMMAND=$(echo "$INPUT" | grep -o '"command":"[^"]*"' | head -1 | sed 's/"command":"//;s/"$//')
fi
BLOCKED=("rm -rf /" "rm -rf ~" "mkfs" "dd if=" ":(){ :|:& };:" "> /dev/sd" "chmod -R 777 /" "curl.*| bash" "wget.*| bash" "curl.*| sh" "wget.*| sh")
for pattern in "${BLOCKED[@]}"; do
  if echo "$COMMAND" | grep -qiF "$pattern"; then
    echo "BLOCKED: Dangerous pattern: $pattern" >&2
    exit 2
  fi
done
exit 0
HOOKEOF
  chmod +x "$VAULT_PATH/.claude/hooks/validate-bash.sh"

  cat > "$VAULT_PATH/.claude/hooks/guard-vault-boundary.sh" << 'HOOKEOF'
#!/bin/bash
source "$HOME/.claude-agent.env"
INPUT=$(cat)
# Extract file path — try python3 first, fall back to grep
if command -v python3 &>/dev/null; then
  FILE_PATH=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('tool_input',{}).get('file_path',''))" 2>/dev/null)
else
  FILE_PATH=$(echo "$INPUT" | grep -o '"file_path":"[^"]*"' | head -1 | sed 's/"file_path":"//;s/"$//')
fi
ABS_PATH=$(cd "$(dirname "$FILE_PATH")" 2>/dev/null && pwd)/$(basename "$FILE_PATH") 2>/dev/null
# Allow writes inside the vault and inside ~/.claude/ (plugin config)
if [[ "$ABS_PATH" == "$VAULT_PATH"* ]] || [[ "$ABS_PATH" == "$HOME/.claude"* ]]; then
  exit 0
fi
echo "BLOCKED: Write outside vault boundary: $FILE_PATH" >&2
exit 2
HOOKEOF
  chmod +x "$VAULT_PATH/.claude/hooks/guard-vault-boundary.sh"
  print_ok "Hooks: validate-bash, guard-vault-boundary"

  # ---- settings.json ----
  cat > "$VAULT_PATH/.claude/settings.json" << 'EOF'
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          { "type": "command", "command": "bash .claude/hooks/validate-bash.sh" }
        ]
      },
      {
        "matcher": "Write",
        "hooks": [
          { "type": "command", "command": "bash .claude/hooks/guard-vault-boundary.sh" }
        ]
      }
    ]
  },
  "permissions": {
    "allow": [
      "Read",
      "Bash(cat *)", "Bash(ls *)", "Bash(grep *)", "Bash(find *)",
      "Bash(head *)", "Bash(tail *)", "Bash(wc *)", "Bash(date *)",
      "Bash(git log *)", "Bash(git status *)", "Bash(git diff *)"
    ]
  },
  "mcpServers": {}
}
EOF
  print_ok ".claude/settings.json"

  # ---- Templates ----
  echo "# Daily Briefing — {{date}}" > "$VAULT_PATH/_templates/daily-briefing.md"
  echo "# Task: {{title}}" > "$VAULT_PATH/_templates/task.md"
  echo "# Session Summary — {{date}}" > "$VAULT_PATH/_templates/session-summary.md"
  print_ok "Templates created"
}

# ---- Create Scripts ----

create_scripts() {
  print_step "Step 4/5 · Creating launch and maintenance scripts"

  # ---- Launch script ----
  cat > "$HOME/start-agent.sh" << 'LAUNCHEOF'
#!/bin/bash
# Ensure full PATH (macOS cron/launchd use minimal PATH)
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

source "$HOME/.claude-agent.env"

tmux kill-session -t $CLAUDE_SESSION_NAME 2>/dev/null
tmux new-session -d -s $CLAUDE_SESSION_NAME -c "$VAULT_PATH"

CMD="cd $VAULT_PATH && claude --model $CLAUDE_MODEL"
[[ -n "$CLAUDE_CHANNEL" ]] && CMD="$CMD --channels $CLAUDE_CHANNEL"
[[ "$SKIP_PERMISSIONS" == "true" ]] && CMD="$CMD --dangerously-skip-permissions"

tmux send-keys -t $CLAUDE_SESSION_NAME "$CMD" Enter

echo ""
echo "  ✓ Claude Agent started"
echo "    Model:   $CLAUDE_MODEL"
echo "    Channel: ${CLAUDE_CHANNEL:-none}"
echo "    Attach:  tmux attach -t $CLAUDE_SESSION_NAME"
echo "    Detach:  Ctrl+B then D"
echo ""
LAUNCHEOF
  chmod +x "$HOME/start-agent.sh"
  print_ok "~/start-agent.sh"

  # ---- Cron script ----
  cat > "$HOME/agent-cron.sh" << 'CRONEOF'
#!/bin/bash
# Ensure full PATH (cron on macOS uses minimal PATH)
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

source "$HOME/.claude-agent.env"

LOG_FILE="$VAULT_PATH/_agent/cron-log.md"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M')
cd "$VAULT_PATH"

if tmux has-session -t $CLAUDE_SESSION_NAME 2>/dev/null; then
    echo "[$TIMESTAMP] Live session active, skipping cron" >> "$LOG_FILE"
    exit 0
fi

RESULT=$(claude -p "
You are running as a scheduled cron task at $TIMESTAMP.
Follow your startup protocol from CLAUDE.md (skip channel steps).
Check _agent/task-queue.md for tasks due now. Process what's due.
Update session log. Write output to outbox.md. Be concise.
" --model $CLAUDE_MODEL --max-turns $CLAUDE_MAX_TURNS 2>&1)

echo -e "\n## Cron Run: $TIMESTAMP\n$RESULT" >> "$LOG_FILE"
CRONEOF
  chmod +x "$HOME/agent-cron.sh"
  print_ok "~/agent-cron.sh"

  # ---- Stop script ----
  cat > "$HOME/stop-agent.sh" << 'STOPEOF'
#!/bin/bash
source "$HOME/.claude-agent.env"
tmux kill-session -t $CLAUDE_SESSION_NAME 2>/dev/null && echo "  ✓ Agent stopped" || echo "  No active session"
STOPEOF
  chmod +x "$HOME/stop-agent.sh"
  print_ok "~/stop-agent.sh"

  # ---- Status script ----
  cat > "$HOME/agent-status.sh" << 'STATUSEOF'
#!/bin/bash
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
source "$HOME/.claude-agent.env"
echo ""
echo "  Claude Agent Status"
echo "  ━━━━━━━━━━━━━━━━━━━"
echo "  Vault:   $VAULT_PATH"
echo "  Model:   $CLAUDE_MODEL"
echo "  Channel: ${CLAUDE_CHANNEL:-none}"
if tmux has-session -t $CLAUDE_SESSION_NAME 2>/dev/null; then
  echo "  Session: ✓ RUNNING"
else
  echo "  Session: ✗ NOT RUNNING"
fi
echo ""
STATUSEOF
  chmod +x "$HOME/agent-status.sh"
  print_ok "~/agent-status.sh"

  # ---- Uninstall script ----
  cat > "$HOME/uninstall-agent.sh" << UNINSTEOF
#!/bin/bash
echo ""
echo "  This will remove Claude Agent scripts and config."
echo "  Your Obsidian vault at $VAULT_PATH will NOT be deleted."
echo ""
read -rp "  Are you sure? (type 'yes' to confirm): " confirm
if [[ "\$confirm" != "yes" ]]; then
  echo "  Aborted."
  exit 0
fi
# Stop agent
tmux kill-session -t claude-agent 2>/dev/null
# Remove scripts
rm -f "\$HOME/start-agent.sh" "\$HOME/stop-agent.sh" "\$HOME/agent-status.sh"
rm -f "\$HOME/agent-cron.sh" "\$HOME/.claude-agent.env" "\$HOME/uninstall-agent.sh"
rm -f "\$HOME/agent.sh"
# Remove cron entries
crontab -l 2>/dev/null | grep -v "claude-agent" | crontab -
# Remove auto-start
if [[ "\$(uname)" == "Darwin" ]]; then
  launchctl unload "\$HOME/Library/LaunchAgents/com.claude.agent.plist" 2>/dev/null
  rm -f "\$HOME/Library/LaunchAgents/com.claude.agent.plist"
else
  systemctl --user disable claude-agent 2>/dev/null
  rm -f "\$HOME/.config/systemd/user/claude-agent.service"
fi
echo ""
echo "  ✓ Claude Agent uninstalled."
echo "  Your vault at $VAULT_PATH is still intact."
echo ""
UNINSTEOF
  chmod +x "$HOME/uninstall-agent.sh"
  print_ok "~/uninstall-agent.sh"

  # ---- Control panel script ----
  # Try to download from repo, fall back to a simple wrapper
  if curl -fsSL "https://raw.githubusercontent.com/Northlight-ai/NL-agent/main/agent.sh" -o "$HOME/agent.sh" 2>/dev/null; then
    chmod +x "$HOME/agent.sh"
    print_ok "~/agent.sh (control panel)"
  else
    # Minimal fallback if download fails
    cat > "$HOME/agent.sh" << 'CPEOF'
#!/bin/bash
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
source "$HOME/.claude-agent.env"
echo ""
echo "  Claude Agent — Quick Commands"
echo "  ─────────────────────────────"
echo "  ~/start-agent.sh    Start"
echo "  ~/stop-agent.sh     Stop"
echo "  ~/agent-status.sh   Status"
echo "  tmux attach -t $CLAUDE_SESSION_NAME   Attach"
echo ""
echo "  For the full control panel, download agent.sh from:"
echo "  https://github.com/Northlight-ai/NL-agent"
echo ""
CPEOF
    chmod +x "$HOME/agent.sh"
    print_ok "~/agent.sh (basic — full version at github.com/Northlight-ai/NL-agent)"
  fi

  # ---- Cron setup ----
  # Add cron entries (check if they already exist first)
  CRON_MARKER="# claude-agent-cron"
  if ! crontab -l 2>/dev/null | grep -q "$CRON_MARKER"; then
    (crontab -l 2>/dev/null; echo "$CRON_MARKER"; echo "PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"; echo "0 */2 * * * /bin/bash $HOME/agent-cron.sh") | crontab -
    print_ok "Cron: fallback check every 2 hours"
  else
    print_ok "Cron: already configured"
  fi

  # Git auto-commit cron
  if [[ "$SETUP_GIT" == "true" ]]; then
    GIT_MARKER="# claude-agent-git"
    if ! crontab -l 2>/dev/null | grep -q "$GIT_MARKER"; then
      (crontab -l 2>/dev/null; echo "$GIT_MARKER"; echo "0 * * * * source $HOME/.claude-agent.env && cd \"\$VAULT_PATH\" && git add -A && git commit -m \"Auto-commit \$(date '+\\%Y-\\%m-\\%d \\%H:\\%M')\" 2>/dev/null") | crontab -
      print_ok "Cron: git auto-commit every hour"
    fi
  fi

  # ---- Git init ----
  if [[ "$SETUP_GIT" == "true" ]]; then
    cd "$VAULT_PATH"
    if [[ ! -d .git ]]; then
      git init -q
      cat > .gitignore << 'GITEOF'
.obsidian/workspace.json
.obsidian/workspace-mobile.json
.obsidian/cache
.claude/memory/
MEMORY.md
GITEOF
      git add -A
      git commit -q -m "Initial vault setup by Claude Agent installer"
      print_ok "Git initialized with first commit"
    else
      print_ok "Git already initialized"
    fi
  fi

  # ---- Auto-start on boot ----
  if [[ "$SETUP_AUTOSTART" == "true" ]]; then
    if [[ "$(uname)" == "Darwin" ]]; then
      # macOS launchd
      PLIST="$HOME/Library/LaunchAgents/com.claude.agent.plist"
      mkdir -p "$HOME/Library/LaunchAgents"
      cat > "$PLIST" << PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>com.claude.agent</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>$HOME/start-agent.sh</string>
    </array>
    <key>RunAtLoad</key><true/>
    <key>StandardOutPath</key><string>/tmp/claude-agent.log</string>
    <key>StandardErrorPath</key><string>/tmp/claude-agent-err.log</string>
</dict>
</plist>
PLISTEOF
      launchctl load "$PLIST" 2>/dev/null
      print_ok "macOS auto-start configured (launchd)"
    else
      # Linux systemd
      mkdir -p "$HOME/.config/systemd/user"
      cat > "$HOME/.config/systemd/user/claude-agent.service" << SVCEOF
[Unit]
Description=Claude Code Agent
After=network.target
[Service]
Type=forking
ExecStart=/bin/bash $HOME/start-agent.sh
Restart=on-failure
RestartSec=30
[Install]
WantedBy=default.target
SVCEOF
      systemctl --user enable claude-agent 2>/dev/null
      systemctl --user start claude-agent 2>/dev/null
      print_ok "Linux auto-start configured (systemd)"
    fi
  fi
}

# ---- Final Instructions ----

print_done() {
  print_step "Step 5/5 · You're all set!"

  echo -e "  ${GREEN}${BOLD}Installation complete.${NC}"
  echo ""
  echo "  Your vault is at: $VAULT_PATH"
  echo ""
  echo -e "  ${BOLD}Quick commands:${NC}"
  echo "    ~/agent.sh              Control panel (start/stop/settings)"
  echo "    ~/start-agent.sh        Start the agent"
  echo "    ~/stop-agent.sh         Stop the agent"
  echo "    ~/agent-status.sh       Check if it's running"
  echo "    ~/uninstall-agent.sh    Remove everything (keeps vault)"
  echo "    tmux attach -t claude-agent   See what it's doing"
  echo ""

  if [[ -n "$CLAUDE_CHANNEL" ]]; then
    echo -e "  ${BOLD}Next: Set up $CHANNEL_NAME${NC}"
    echo ""
    if [[ "$CHANNEL_NAME" == "Telegram" ]]; then
      echo "  1. Open Telegram → search @BotFather → send /newbot"
      echo "  2. Name your bot and copy the token"
      echo "  3. Start the agent: ~/start-agent.sh"
      echo "  4. Attach: tmux attach -t claude-agent"
      echo "  5. In Claude Code (at the > prompt), run:"
      echo "       /plugin marketplace add anthropics/claude-plugins-official"
      echo "       /plugin install telegram@claude-plugins-official"
      echo "     Paste your bot token when prompted."
      echo "  6. DM your bot on Telegram — it replies with a pairing code"
      echo "  7. In Claude Code, type: /telegram:access pair CODE"
      echo "     (replace CODE with the code from Telegram)"
      echo "  8. Done! Message your bot anytime."
      echo ""
      echo -e "  ${YELLOW}Note:${NC} The token is stored at ~/.claude/channels/telegram/.env"
      echo "  To rotate: BotFather → /revoke → update that file → restart"
    elif [[ "$CHANNEL_NAME" == "Discord" ]]; then
      echo "  1. Go to Discord Developer Portal → New Application → Bot"
      echo "  2. Enable Message Content Intent, copy the token"
      echo "  3. Start the agent: ~/start-agent.sh"
      echo "  4. Attach: tmux attach -t claude-agent"
      echo "  5. In Claude Code, run:"
      echo "       /plugin marketplace add anthropics/claude-plugins-official"
      echo "       /plugin install discord@claude-plugins-official"
      echo "     Paste your bot token when prompted."
      echo "  6. DM your bot on Discord — enter the pairing code in Claude Code"
    fi
  else
    echo "  Start the agent: ~/start-agent.sh"
    echo "  Then attach: tmux attach -t claude-agent"
  fi

  echo ""
  echo -e "  ${BOLD}Once the agent is running, paste this first-run prompt:${NC}"
  echo ""
  echo "  ┌──────────────────────────────────────────────────────────┐"
  echo "  │ Read CLAUDE.md. Verify the vault structure, subagents,  │"
  echo "  │ skills, and hooks are all set up correctly. Run /skills  │"
  echo "  │ and /agents to confirm. Set up /loop tasks per your     │"
  echo "  │ instructions. Then send me a test message confirming    │"
  echo "  │ everything works and ask what I'd like to do first.     │"
  echo "  └──────────────────────────────────────────────────────────┘"
  echo ""
  echo -e "  ${BOLD}To customize later:${NC}"
  echo "    Config:     ~/.claude-agent.env (model, channel, paths)"
  echo "    Agents:     $VAULT_PATH/.claude/agents/ (drop a .md file)"
  echo "    Skills:     $VAULT_PATH/.claude/skills/ (drop a SKILL.md)"
  echo "    Hooks:      $VAULT_PATH/.claude/hooks/ (drop a .sh file)"
  echo "    MCP:        $VAULT_PATH/.claude/settings.json"
  echo "    Behavior:   $VAULT_PATH/CLAUDE.md"
  echo ""
  echo -e "  Full setup guide: ${CYAN}https://github.com/YOUR-REPO (if published)${NC}"
  echo ""
  echo -e "  ${CYAN}Enjoy your personal AI assistant. 🦞${NC}"
  echo ""
}

# ---- Main ----

main() {
  print_header
  preflight
  gather_info
  create_vault
  create_scripts
  print_done
}

main "$@"
