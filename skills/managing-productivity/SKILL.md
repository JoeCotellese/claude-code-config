---
name: managing-productivity
effort: medium
description: Run Joe's GTD conventions on Apple Reminders (via Pontemac) and the Obsidian vault. Use when the user wants to process their inbox or Reminders "Todo" list, capture a task, asks "what should I be working on?", asks about a project's status, or says they finished a task. Covers inbox triage shorthand, rewriting vague captures, routing ideas to permanent notes, and pulling next actions from Obsidian project backlogs.
---

# Managing Productivity

GTD on two layers:
- **Apple Reminders** (Pontemac MCP) is the execution layer: the inbox and the few tasks in flight.
- **Obsidian** `/Users/joec/obsidian-vault/4_Projects/` is the planning layer: each project note holds its full next-action backlog.

Pontemac's tool schemas give the parameters.

## Reminders structure

- **"Todo"** is the capture inbox. Joe adds items here through Siri during the day.

## Process the inbox

Fetch incomplete items from "Todo" and report the count. Present items in batches of 3 to 5 and accept shorthand:
- `x` / `remove`: delete it
- `done`: complete it
- `keep`: clarify if needed and leave it in "Todo"
- `note`: turn it into a permanent note (see below), then complete the reminder

Stop to ask only when an item is too vague to keep; offer a rewrite.

### Note to future self

Before keeping an item, make sure it answers what, why, and where to find more. Vague captures become orphans that get deleted weeks later.
- "Follow up with John" becomes "Email John re: partnership proposal from the Dec 15 meeting".
- "Look up that thing": delete it. If Joe can't remember it, it isn't important.

## Ideas versus tasks

Insights, content ideas, questions to explore, and quotes become **permanent notes** in `/Users/joec/obsidian-vault/3_Permanent Notes/`, not reminders. Title them descriptively with no timestamp, and follow the vault's `CLAUDE.md` for structure. For a content idea, the note holds the idea and an optional reminder holds the deliverable: "Draft LinkedIn post based on [[Note Title]]".

## What should I work on?

Read the open "Todo" reminders and suggest the top 3, given what Joe says he is doing right now.

## Projects and completion

- Project status: read the project note in `4_Projects/`, list its next actions and waiting items.
- When Joe finishes a project-related task, complete the reminder, then offer to pull the next action from the project note into Reminders.
- Put an Obsidian link in a reminder's notes when it belongs to a project: `obsidian://open?vault=obsidian-vault&file=4_Projects%2F<ProjectName>` (encode `/` as `%2F`, spaces as `%20`, `#` as `%23`).

Project note skeleton:

```markdown
---
tags:
  - type/project
created: "YYYY-MM-DD, HH:MM"
updated: "YYYY-MM-DD, HH:MM"
status: active
---

# [Project Name]

## Desired Outcome
## Context
## Next Actions
- [ ] First action
## Waiting For
- [ ] Person to do thing (requested YYYY-MM-DD)
## Notes
```
