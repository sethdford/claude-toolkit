# Team Plugin

**Multi-instance coordination** - Multiple Claude Code instances working as a team.

## What It Does

Run multiple Claude Code terminals that can:
- Share tasks between instances
- Broadcast messages to the team
- Coordinate work to avoid conflicts
- Track who's working on what

```
┌─────────────────────────────────────────────────────────────────┐
│  TERMINAL 1: Team Lead                                          │
├─────────────────────────────────────────────────────────────────┤
│  > /team broadcast "Sprint started - check your tasks!"         │
│                                                                 │
│  Broadcast sent to dev-team (2 agents online)                   │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│  TERMINAL 2: Worker                                             │
├─────────────────────────────────────────────────────────────────┤
│  [Received broadcast]: "Sprint started - check your tasks!"     │
│                                                                 │
│  > /team tasks                                                  │
│  1. [assigned to me] Implement login API                        │
└─────────────────────────────────────────────────────────────────┘
```

## Requirements

The team plugin requires the `@claude-toolkit/team-server` running locally.

## Installation

### 1. Install the Server

```bash
cd claude-toolkit/packages/team-server
npm install
npm start
```

Or install globally:
```bash
npm install -g @claude-toolkit/team-server
claude-team-server start
```

### 2. Install the Plugin

```bash
claude plugin install path/to/claude-toolkit/plugins/team
```

### 3. Configure Terminals

**Terminal 1 (Team Lead):**
```bash
export CLAUDE_TEAM_ROLE=lead
export CLAUDE_TEAM_NAME=dev-team
claude
```

**Terminal 2 (Worker):**
```bash
export CLAUDE_TEAM_ROLE=worker
export CLAUDE_TEAM_NAME=dev-team
claude
```

## Commands

| Command | Description |
|---------|-------------|
| `/team status` | Show team status and online members |
| `/team broadcast <msg>` | Send message to all team members |
| `/team tasks` | List tasks (filtered by role) |
| `/team assign <agent> <task>` | Assign task to team member |
| `/team complete <task-id>` | Mark task as complete |
| `/team claim <file>` | Claim a file to avoid conflicts |

## How It Works

### Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│  Claude Code Instance 1        Claude Code Instance 2           │
│  (Team Lead)                   (Worker)                         │
│       │                              │                          │
│       └──────────┬───────────────────┘                          │
│                  │                                              │
│                  ▼                                              │
│         ┌─────────────────┐                                     │
│         │  Team Server    │                                     │
│         │  (MCP Protocol) │                                     │
│         │  localhost:3847 │                                     │
│         └────────┬────────┘                                     │
│                  │                                              │
│                  ▼                                              │
│         ┌─────────────────┐                                     │
│         │  SQLite DB      │                                     │
│         │  - Teams        │                                     │
│         │  - Tasks        │                                     │
│         │  - Messages     │                                     │
│         │  - File Claims  │                                     │
│         └─────────────────┘                                     │
└─────────────────────────────────────────────────────────────────┘
```

### MCP Integration

The team server exposes tools via MCP (Model Context Protocol):

```json
{
  "tools": [
    "team_status",
    "team_broadcast",
    "team_tasks",
    "team_assign",
    "team_complete",
    "team_claim"
  ]
}
```

### File Conflict Prevention

When a team member claims a file:

```
Worker 1: /team claim src/auth.ts
→ File claimed

Worker 2: [editing src/auth.ts]
→ WARNING: src/auth.ts is claimed by Worker 1
```

## Configuration

### Environment Variables

| Variable | Description | Default |
|----------|-------------|---------|
| `CLAUDE_TEAM_NAME` | Team identifier | `dev-team` |
| `CLAUDE_TEAM_ROLE` | `lead` or `worker` | `worker` |
| `CLAUDE_TEAM_AGENT` | Agent display name | `agent-{random}` |
| `CLAUDE_TEAM_SERVER` | Server URL | `http://localhost:3847` |

### Server Configuration

Create `team-server.config.json`:

```json
{
  "port": 3847,
  "database": "~/.claude-toolkit/team.db",
  "maxTeamSize": 10,
  "taskTimeout": "24h"
}
```

## Use Cases

### Parallel Feature Development
- Lead assigns different features to workers
- Workers implement independently
- Lead reviews and integrates

### Code Review Workflow
- Worker completes feature
- Worker broadcasts "Ready for review"
- Lead reviews and provides feedback

### Pair Programming
- Two instances work on same feature
- File claims prevent conflicts
- Broadcast for real-time coordination

## Credits

Based on [claude-code-collab](https://github.com/sethdford/claude-code-collab), converted to MCP architecture.
