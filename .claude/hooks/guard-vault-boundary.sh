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
if [[ "$ABS_PATH" != "$VAULT_PATH"* ]]; then
  echo "BLOCKED: Write outside vault boundary: $FILE_PATH" >&2
  exit 2
fi
exit 0
