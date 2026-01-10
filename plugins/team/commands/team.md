---
description: "Team coordination - status, broadcast, tasks"
argument-hint: "<subcommand> [args]"
---

# Team Coordination

Coordinate with other Claude Code instances using MCP tools.

**IMPORTANT**: When this command is invoked, you MUST call the appropriate MCP tool from the `team` MCP server. The tools are: `team_status`, `team_broadcast`, `team_tasks`, `team_assign`, `team_complete`, `team_claim`.

## Command Routing

Parse the arguments and call the corresponding MCP tool:

### /team status
Call the `team_status` MCP tool with no arguments.

### /team broadcast <message>
Call the `team_broadcast` MCP tool with:
- `message`: The message text (everything after "broadcast")

### /team tasks [filter]
Call the `team_tasks` MCP tool with:
- `filter`: "all" (default), "mine", or "unassigned"

### /team assign <agent> <task>
Call the `team_assign` MCP tool with:
- `agent`: The agent name to assign to
- `task`: The task description
- `description`: Optional detailed description

### /team complete <task-id>
Call the `team_complete` MCP tool with:
- `task_id`: The task ID to mark complete

### /team claim <file>
Call the `team_claim` MCP tool with:
- `file`: The file path to claim

## Examples

```
/team status
→ Calls team_status tool

/team broadcast "Sprint meeting at 3pm"
→ Calls team_broadcast with message="Sprint meeting at 3pm"

/team tasks mine
→ Calls team_tasks with filter="mine"

/team assign bob "Implement login"
→ Calls team_assign with agent="bob", task="Implement login"

/team complete abc123
→ Calls team_complete with task_id="abc123"

/team claim src/auth.ts
→ Calls team_claim with file="src/auth.ts"
```

## MCP Server

The team MCP server must be connected. Add it with:
```bash
claude mcp add team -- /path/to/plugins/team/scripts/mcp-bridge-wrapper.sh
```

Or set environment variables before starting Claude:
```bash
CLAUDE_TEAM_AGENT=myname CLAUDE_TEAM_ROLE=lead CLAUDE_TEAM_NAME=myteam claude
```
