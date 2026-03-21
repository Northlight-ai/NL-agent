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
