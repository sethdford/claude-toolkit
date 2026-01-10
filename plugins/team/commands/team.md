---
description: "Team coordination - status, broadcast, tasks"
argument-hint: "<subcommand> [args]"
---

# Team Coordination

Coordinate with other Claude Code instances.

## Subcommands

### /team status
Show team status and online members.

```
Use MCP tool: team_status
```

### /team broadcast <message>
Send a message to all team members.

```
Use MCP tool: team_broadcast
  message: "$MESSAGE"
```

### /team tasks
List tasks for the team.

```
Use MCP tool: team_tasks
  filter: "all" | "mine" | "unassigned"
```

### /team assign <agent> <task>
Assign a task to a team member (lead only).

```
Use MCP tool: team_assign
  agent: "$AGENT"
  task: "$TASK"
```

### /team complete <task-id>
Mark a task as complete.

```
Use MCP tool: team_complete
  task_id: "$TASK_ID"
```

### /team claim <file>
Claim a file to prevent conflicts.

```
Use MCP tool: team_claim
  file: "$FILE"
```

## Examples

**Check who's online:**
```
/team status
```

**Announce to the team:**
```
/team broadcast "Auth module complete, ready for review"
```

**See your tasks:**
```
/team tasks mine
```

**Claim a file before editing:**
```
/team claim src/auth/handler.ts
```
