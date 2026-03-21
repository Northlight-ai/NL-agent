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
