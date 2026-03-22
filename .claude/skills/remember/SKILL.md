---
name: remember
description: Save information to the appropriate context file.
user-invocable: true
---
Remember: $ARGUMENTS

1. **Always** append to `_context/memories.md` first — add a timestamped entry with the right category tag:
   - `[fact]` — concrete information (names, dates, numbers, events)
   - `[preference]` — how Khole likes things done
   - `[mood]` — emotional state or energy level
   - `[mention]` — a person, place, company, or tool that came up
   - `[todo]` — something to do or follow up on
   - `[story]` — personal anecdote or background
   - `[opinion]` — Khole's view on something
   - `[decision]` — a choice that was made and why

2. **Then** classify and also save to the right context file:
   - preference, quirk, communication style → `_context/about-me.md`
   - person, contact → `_context/relationships.md` (add/update their entry)
   - project, app, product → `_context/projects.md`
   - decision with reasoning → `_context/decisions.md`
   - goal, aspiration → `_context/goals.md`
   - routine, habit, schedule → `_context/routines.md`
   - behavioral pattern → `_context/patterns.md`
   - other → `_context/about-me.md`

3. Read the target file, add info in the appropriate section. Create a section if needed.

4. If a person was mentioned, check if they exist in `_context/relationships.md`:
   - If yes, update their entry with new context
   - If no, create a new entry with: name, first mentioned date, context, relationship

5. Confirm briefly via channel: "Got it — saved to [file]."
   Don't over-explain what was saved. Keep it casual.
