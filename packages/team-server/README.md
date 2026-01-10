# Claude Toolkit Team Server

MCP server for multi-instance Claude Code team coordination.

## Installation

```bash
cd packages/team-server
npm install
```

## Usage

```bash
# Start the server
npm start

# Or with environment variables
TEAM_NAME=my-team AGENT_ROLE=lead npm start
```

## Features

- **Team Status** - See who's online
- **Broadcasting** - Send messages to all team members
- **Task Management** - Create, assign, and complete tasks
- **File Claims** - Prevent conflicts by claiming files

## MCP Tools

| Tool | Description |
|------|-------------|
| `team_status` | Get team status and online members |
| `team_broadcast` | Send message to all team members |
| `team_tasks` | List tasks (all, mine, unassigned) |
| `team_assign` | Assign task to team member |
| `team_complete` | Mark task as complete |
| `team_claim` | Claim file to prevent conflicts |

## Database

Uses SQLite stored at `~/.claude-toolkit/team.db`.

## Based On

This is an MCP-compatible version of [claude-code-collab](https://github.com/sethdford/claude-code-collab).
