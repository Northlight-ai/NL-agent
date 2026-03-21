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
