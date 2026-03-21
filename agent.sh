#!/bin/bash
# ============================================================
#  Claude Agent Control Panel
#  One command to manage your personal AI assistant.
#  Usage: ~/agent.sh
# ============================================================

# Ensure full PATH (macOS compatibility)
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

# Load config
if [[ ! -f "$HOME/.claude-agent.env" ]]; then
  echo "  Error: ~/.claude-agent.env not found. Run the installer first."
  exit 1
fi
source "$HOME/.claude-agent.env"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
DIM='\033[2m'
BOLD='\033[1m'
NC='\033[0m'

# ---- Helpers ----

is_running() {
  tmux has-session -t $CLAUDE_SESSION_NAME 2>/dev/null
}

status_icon() {
  if is_running; then
    echo -e "${GREEN}● RUNNING${NC}"
  else
    echo -e "${RED}● STOPPED${NC}"
  fi
}

press_enter() {
  echo ""
  read -rp "  Press Enter to continue..." < /dev/tty
}

# ---- Actions ----

do_start() {
  if is_running; then
    echo -e "  ${YELLOW}Already running.${NC} Use 'restart' to restart."
  else
    ~/start-agent.sh
    echo -e "  ${GREEN}✓ Agent started${NC}"
  fi
  press_enter
}

do_stop() {
  if is_running; then
    ~/stop-agent.sh
    echo -e "  ${GREEN}✓ Agent stopped${NC}"
  else
    echo "  Not running."
  fi
  press_enter
}

do_restart() {
  ~/stop-agent.sh 2>/dev/null
  sleep 1
  ~/start-agent.sh
  echo -e "  ${GREEN}✓ Agent restarted${NC}"
  press_enter
}

do_attach() {
  if is_running; then
    echo -e "  ${DIM}Attaching... press Ctrl+B then D to detach${NC}"
    sleep 1
    tmux attach -t $CLAUDE_SESSION_NAME
  else
    echo "  Agent is not running. Start it first."
    press_enter
  fi
}

do_status() {
  echo ""
  echo -e "  ${BOLD}Agent Status${NC}"
  echo "  ─────────────────────────────"
  echo -e "  Status:      $(status_icon)"
  echo "  Model:       $CLAUDE_MODEL"
  echo "  Channel:     ${CLAUDE_CHANNEL:-none}"
  echo "  Vault:       $VAULT_PATH"
  echo "  Permissions: $([ "$SKIP_PERMISSIONS" == "true" ] && echo "auto-approve" || echo "interactive")"
  echo ""

  # Claude Code version
  if command -v claude &>/dev/null; then
    echo "  Claude Code: $(claude --version 2>/dev/null | head -1)"
  fi

  # Agents count
  local agent_count=$(ls "$VAULT_PATH/.claude/agents/"*.md 2>/dev/null | wc -l | tr -d ' ')
  echo "  Agents:      $agent_count"

  # Skills count
  local skill_count=$(find "$VAULT_PATH/.claude/skills" -name "SKILL.md" 2>/dev/null | wc -l | tr -d ' ')
  echo "  Skills:      $skill_count"

  # Inbox items
  local inbox_count=$(grep -c '^\- \[ \]' "$VAULT_PATH/_agent/inbox.md" 2>/dev/null || echo "0")
  echo "  Inbox:       $inbox_count pending items"

  # Task queue
  local task_count=$(grep -c '^\- \[ \]' "$VAULT_PATH/_agent/task-queue.md" 2>/dev/null || echo "0")
  echo "  Tasks:       $task_count active"

  echo ""
  press_enter
}

do_change_model() {
  echo ""
  echo -e "  ${BOLD}Change Model${NC}"
  echo "  Current: $CLAUDE_MODEL"
  echo ""
  echo "    1) opus   — Most capable, 1M context"
  echo "    2) sonnet — Balanced speed and quality"
  echo "    3) haiku  — Fastest, cheapest"
  echo "    4) Cancel"
  echo ""
  read -rp "  Choose: " choice < /dev/tty
  case "$choice" in
    1) new_model="opus" ;;
    2) new_model="sonnet" ;;
    3) new_model="haiku" ;;
    *) echo "  Cancelled."; press_enter; return ;;
  esac

  sed -i '' "s/CLAUDE_MODEL=\".*\"/CLAUDE_MODEL=\"$new_model\"/" "$HOME/.claude-agent.env" 2>/dev/null || \
  sed -i "s/CLAUDE_MODEL=\".*\"/CLAUDE_MODEL=\"$new_model\"/" "$HOME/.claude-agent.env"
  source "$HOME/.claude-agent.env"
  echo -e "  ${GREEN}✓ Model changed to $new_model${NC}"

  if is_running; then
    read -rp "  Restart agent to apply? [y]: " restart < /dev/tty
    if [[ "${restart:-y}" =~ ^[yY] ]]; then
      do_restart
      return
    fi
  fi
  press_enter
}

do_change_channel() {
  echo ""
  echo -e "  ${BOLD}Change Channel${NC}"
  echo "  Current: ${CLAUDE_CHANNEL:-none}"
  echo ""
  echo "    1) Telegram"
  echo "    2) Discord"
  echo "    3) Both"
  echo "    4) None (terminal only)"
  echo "    5) Cancel"
  echo ""
  read -rp "  Choose: " choice < /dev/tty
  case "$choice" in
    1) new_channel="plugin:telegram@claude-plugins-official" ;;
    2) new_channel="plugin:discord@claude-plugins-official" ;;
    3) new_channel="plugin:telegram@claude-plugins-official,plugin:discord@claude-plugins-official" ;;
    4) new_channel="" ;;
    *) echo "  Cancelled."; press_enter; return ;;
  esac

  # Escape slashes for sed
  local escaped=$(echo "$new_channel" | sed 's/[\/&]/\\&/g')
  sed -i '' "s|CLAUDE_CHANNEL=\".*\"|CLAUDE_CHANNEL=\"$new_channel\"|" "$HOME/.claude-agent.env" 2>/dev/null || \
  sed -i "s|CLAUDE_CHANNEL=\".*\"|CLAUDE_CHANNEL=\"$new_channel\"|" "$HOME/.claude-agent.env"
  source "$HOME/.claude-agent.env"
  echo -e "  ${GREEN}✓ Channel changed${NC}"

  if is_running; then
    read -rp "  Restart agent to apply? [y]: " restart < /dev/tty
    if [[ "${restart:-y}" =~ ^[yY] ]]; then
      do_restart
      return
    fi
  fi
  press_enter
}

do_toggle_permissions() {
  echo ""
  echo -e "  ${BOLD}Permission Mode${NC}"
  if [[ "$SKIP_PERMISSIONS" == "true" ]]; then
    echo "  Current: auto-approve (hooks still enforce safety)"
    read -rp "  Switch to interactive mode? [y]: " confirm < /dev/tty
    if [[ "${confirm:-y}" =~ ^[yY] ]]; then
      sed -i '' 's/SKIP_PERMISSIONS="true"/SKIP_PERMISSIONS="false"/' "$HOME/.claude-agent.env" 2>/dev/null || \
      sed -i 's/SKIP_PERMISSIONS="true"/SKIP_PERMISSIONS="false"/' "$HOME/.claude-agent.env"
      echo -e "  ${GREEN}✓ Switched to interactive mode${NC}"
    fi
  else
    echo "  Current: interactive (asks before risky actions)"
    echo -e "  ${YELLOW}Warning: auto-approve lets Claude act without asking.${NC}"
    echo "  Hooks still block dangerous commands and out-of-vault writes."
    read -rp "  Switch to auto-approve? [n]: " confirm < /dev/tty
    if [[ "${confirm:-n}" =~ ^[yY] ]]; then
      sed -i '' 's/SKIP_PERMISSIONS="false"/SKIP_PERMISSIONS="true"/' "$HOME/.claude-agent.env" 2>/dev/null || \
      sed -i 's/SKIP_PERMISSIONS="false"/SKIP_PERMISSIONS="true"/' "$HOME/.claude-agent.env"
      echo -e "  ${GREEN}✓ Switched to auto-approve${NC}"
    fi
  fi
  source "$HOME/.claude-agent.env"

  if is_running; then
    read -rp "  Restart agent to apply? [y]: " restart < /dev/tty
    if [[ "${restart:-y}" =~ ^[yY] ]]; then
      do_restart
      return
    fi
  fi
  press_enter
}

do_rotate_token() {
  echo ""
  echo -e "  ${BOLD}Rotate Telegram Token${NC}"
  echo ""
  echo "  1. Open Telegram → @BotFather → /revoke → select your bot"
  echo "  2. Copy the new token"
  echo ""
  read -rp "  Paste new token (or 'cancel'): " new_token < /dev/tty
  if [[ "$new_token" == "cancel" || -z "$new_token" ]]; then
    echo "  Cancelled."
    press_enter
    return
  fi

  mkdir -p "$HOME/.claude/channels/telegram"
  echo "TELEGRAM_BOT_TOKEN=$new_token" > "$HOME/.claude/channels/telegram/.env"
  echo -e "  ${GREEN}✓ Token updated${NC}"

  if is_running; then
    read -rp "  Restart agent to apply? [y]: " restart < /dev/tty
    if [[ "${restart:-y}" =~ ^[yY] ]]; then
      do_restart
      return
    fi
  fi
  press_enter
}

do_view_logs() {
  echo ""
  echo -e "  ${BOLD}Recent Activity${NC}"
  echo "  ─────────────────────────────"
  if [[ -f "$VAULT_PATH/_agent/session-log.md" ]]; then
    tail -30 "$VAULT_PATH/_agent/session-log.md"
  else
    echo "  No session log yet."
  fi
  press_enter
}

do_view_outbox() {
  echo ""
  echo -e "  ${BOLD}Outbox (Recent Output)${NC}"
  echo "  ─────────────────────────────"
  if [[ -f "$VAULT_PATH/_agent/outbox.md" ]]; then
    tail -40 "$VAULT_PATH/_agent/outbox.md"
  else
    echo "  Outbox is empty."
  fi
  press_enter
}

do_view_errors() {
  echo ""
  echo -e "  ${BOLD}Errors${NC}"
  echo "  ─────────────────────────────"
  if [[ -f "$VAULT_PATH/_agent/errors.md" ]]; then
    cat "$VAULT_PATH/_agent/errors.md"
  else
    echo "  No errors."
  fi
  press_enter
}

do_add_inbox() {
  echo ""
  echo -e "  ${BOLD}Add Task to Inbox${NC}"
  echo ""
  read -rp "  Task: " task < /dev/tty
  if [[ -z "$task" ]]; then
    echo "  Cancelled."
    press_enter
    return
  fi
  echo "- [ ] $task" >> "$VAULT_PATH/_agent/inbox.md"
  echo -e "  ${GREEN}✓ Added to inbox${NC}"
  press_enter
}

do_edit_config() {
  echo ""
  echo -e "  ${BOLD}Edit Configuration${NC}"
  echo ""
  echo "    1) Central config     (~/.claude-agent.env)"
  echo "    2) Agent instructions (CLAUDE.md)"
  echo "    3) About me           (_context/about-me.md)"
  echo "    4) Projects           (_context/projects.md)"
  echo "    5) Goals              (_context/goals.md)"
  echo "    6) Settings           (.claude/settings.json)"
  echo "    7) Cancel"
  echo ""
  read -rp "  Choose: " choice < /dev/tty

  local editor="${EDITOR:-nano}"
  case "$choice" in
    1) $editor "$HOME/.claude-agent.env" ;;
    2) $editor "$VAULT_PATH/CLAUDE.md" ;;
    3) $editor "$VAULT_PATH/_context/about-me.md" ;;
    4) $editor "$VAULT_PATH/_context/projects.md" ;;
    5) $editor "$VAULT_PATH/_context/goals.md" ;;
    6) $editor "$VAULT_PATH/.claude/settings.json" ;;
    *) echo "  Cancelled." ;;
  esac
  press_enter
}

do_list_agents() {
  echo ""
  echo -e "  ${BOLD}Installed Agents${NC}"
  echo "  ─────────────────────────────"
  for f in "$VAULT_PATH/.claude/agents/"*.md; do
    if [[ -f "$f" ]]; then
      local name=$(grep -m1 '^name:' "$f" | sed 's/name: *//')
      local desc=$(grep -m1 '^description:' "$f" | sed 's/description: *//')
      local model=$(grep -m1 '^model:' "$f" | sed 's/model: *//')
      echo -e "  ${CYAN}@$name${NC} ${DIM}($model)${NC}"
      echo "    $desc"
      echo ""
    fi
  done
  press_enter
}

do_list_skills() {
  echo ""
  echo -e "  ${BOLD}Installed Skills${NC}"
  echo "  ─────────────────────────────"
  find "$VAULT_PATH/.claude/skills" -name "SKILL.md" 2>/dev/null | while read f; do
    local name=$(grep -m1 '^name:' "$f" | sed 's/name: *//')
    local desc=$(grep -m1 '^description:' "$f" | sed 's/description: *//')
    echo -e "  ${CYAN}/$name${NC}"
    echo "    $desc"
    echo ""
  done
  press_enter
}

do_open_vault() {
  if [[ "$(uname)" == "Darwin" ]]; then
    open "$VAULT_PATH"
    echo -e "  ${GREEN}✓ Opened in Finder${NC}"
  else
    xdg-open "$VAULT_PATH" 2>/dev/null || echo "  Vault: $VAULT_PATH"
  fi
  press_enter
}

do_open_obsidian() {
  local vault_name=$(basename "$VAULT_PATH")
  if [[ "$(uname)" == "Darwin" ]]; then
    open "obsidian://open?vault=$vault_name" 2>/dev/null || echo "  Obsidian not found. Open it manually."
  else
    xdg-open "obsidian://open?vault=$vault_name" 2>/dev/null || echo "  Open Obsidian and add vault: $VAULT_PATH"
  fi
  press_enter
}

# ---- Main Menu ----

show_menu() {
  clear
  echo ""
  echo -e "  ${CYAN}${BOLD}Claude Agent Control Panel${NC}      $(status_icon)"
  echo -e "  ${DIM}$CLAUDE_MODEL · ${CLAUDE_CHANNEL:+channel active}${CLAUDE_CHANNEL:-no channel}${NC}"
  echo ""
  echo -e "  ${BOLD}Agent${NC}"
  echo "    1)  Start"
  echo "    2)  Stop"
  echo "    3)  Restart"
  echo "    4)  Attach to session"
  echo "    5)  Status & info"
  echo ""
  echo -e "  ${BOLD}Settings${NC}"
  echo "    6)  Change model"
  echo "    7)  Change channel"
  echo "    8)  Toggle permissions"
  echo "    9)  Rotate Telegram token"
  echo "    10) Edit config files"
  echo ""
  echo -e "  ${BOLD}View${NC}"
  echo "    11) Recent activity log"
  echo "    12) Outbox"
  echo "    13) Errors"
  echo "    14) List agents"
  echo "    15) List skills"
  echo ""
  echo -e "  ${BOLD}Quick Actions${NC}"
  echo "    16) Add task to inbox"
  echo "    17) Open vault in Finder"
  echo "    18) Open vault in Obsidian"
  echo ""
  echo "    q)  Quit"
  echo ""
  read -rp "  Choose: " choice < /dev/tty
}

main() {
  while true; do
    show_menu
    case "$choice" in
      1)  do_start ;;
      2)  do_stop ;;
      3)  do_restart ;;
      4)  do_attach ;;
      5)  do_status ;;
      6)  do_change_model ;;
      7)  do_change_channel ;;
      8)  do_toggle_permissions ;;
      9)  do_rotate_token ;;
      10) do_edit_config ;;
      11) do_view_logs ;;
      12) do_view_outbox ;;
      13) do_view_errors ;;
      14) do_list_agents ;;
      15) do_list_skills ;;
      16) do_add_inbox ;;
      17) do_open_vault ;;
      18) do_open_obsidian ;;
      q|Q) echo ""; exit 0 ;;
      *) ;;
    esac
  done
}

main
