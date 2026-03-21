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
