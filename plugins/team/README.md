# Team Plugin

**Multi-agent coordination for Claude Code** - Run multiple Claude instances as a coordinated team.

![Demo](assets/demo.svg)

## Overview

The Team plugin enables multiple Claude Code terminals to work together:

- **Task Assignment** - Lead assigns tasks to workers
- **Broadcasting** - Send messages to all team members
- **File Claims** - Prevent merge conflicts by claiming files
- **Status Tracking** - See who's online and what they're working on

```
┌─────────────────────────────────────────────────────────────────┐
│  TERMINAL 1: alice (team-lead)                                  │
├─────────────────────────────────────────────────────────────────┤
│  > /team broadcast "Sprint started!"                            │
│  Broadcast sent to dev-team (3 agents)                          │
│                                                                 │
│  > /team assign bob "Implement authentication"                  │
│  Task assigned to bob (id: f3087e5f...)                         │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│  TERMINAL 2: bob (worker)                                       │
├─────────────────────────────────────────────────────────────────┤
│  [Broadcast from alice]: "Sprint started!"                      │
│                                                                 │
│  > /team tasks mine                                             │
│  Tasks (1):                                                     │
│    [open] Implement authentication -> bob                       │
│                                                                 │
│  > /team claim src/auth/handler.ts                              │
│  Claimed: src/auth/handler.ts                                   │
└─────────────────────────────────────────────────────────────────┘
```

## Quick Start

### 1. Start the Team Server

```bash
# Clone and start the collaboration server
cd ~/Downloads
git clone https://github.com/sethdford/claude-code-collab.git
cd claude-code-collab
npm install
node server.js
```

Server runs at `http://localhost:3847`

### 2. Install the Plugin

```bash
claude mcp add team -- /path/to/plugins/team/scripts/mcp-bridge-wrapper.sh
```

Or add to your Claude Code settings.

### 3. Launch Team Terminals

**Terminal 1 - Team Lead:**
```bash
CLAUDE_TEAM_AGENT=alice CLAUDE_TEAM_ROLE=lead CLAUDE_TEAM_NAME=dev-team claude
```

**Terminal 2 - Worker:**
```bash
CLAUDE_TEAM_AGENT=bob CLAUDE_TEAM_ROLE=worker CLAUDE_TEAM_NAME=dev-team claude
```

**Terminal 3 - Worker:**
```bash
CLAUDE_TEAM_AGENT=carol CLAUDE_TEAM_ROLE=worker CLAUDE_TEAM_NAME=dev-team claude
```

## Commands

| Command | Description |
|---------|-------------|
| `/team status` | Show team members and task summary |
| `/team broadcast <message>` | Send message to all team members |
| `/team tasks [all\|mine]` | List tasks (optionally filtered) |
| `/team assign <agent> <task>` | Assign task to team member |
| `/team complete <task-id>` | Mark task as resolved |
| `/team claim <file>` | Claim file to prevent conflicts |

## MCP Tools

The plugin exposes these tools via MCP:

| Tool | Description |
|------|-------------|
| `team_status` | Get team status and online members |
| `team_broadcast` | Send message to all team members |
| `team_tasks` | List tasks with optional filter |
| `team_assign` | Assign task to agent (lead only) |
| `team_complete` | Mark task as complete |
| `team_claim` | Claim file to prevent conflicts |

## Environment Variables

| Variable | Description | Default |
|----------|-------------|---------|
| `CLAUDE_TEAM_AGENT` | Your agent name | `agent-{pid}` |
| `CLAUDE_TEAM_ROLE` | `lead` or `worker` | `worker` |
| `CLAUDE_TEAM_NAME` | Team identifier | `dev-team` |
| `TEAM_SERVER_URL` | Server URL | `http://localhost:3847` |

## Architecture

```
┌──────────────────┐     ┌──────────────────┐     ┌──────────────────┐
│  Claude (alice)  │     │  Claude (bob)    │     │  Claude (carol)  │
│  [team-lead]     │     │  [worker]        │     │  [worker]        │
└────────┬─────────┘     └────────┬─────────┘     └────────┬─────────┘
         │                        │                        │
         │    MCP Bridge          │    MCP Bridge          │    MCP Bridge
         │    (Bash/jq)           │    (Bash/jq)           │    (Bash/jq)
         │                        │                        │
         └────────────────────────┼────────────────────────┘
                                  │
                                  ▼
                    ┌─────────────────────────┐
                    │     Team Server         │
                    │     (Node.js)           │
                    │     localhost:3847      │
                    ├─────────────────────────┤
                    │  - REST API             │
                    │  - WebSocket (real-time)│
                    │  - JWT Authentication   │
                    └────────────┬────────────┘
                                 │
                                 ▼
                    ┌─────────────────────────┐
                    │     SQLite Database     │
                    │  - agents               │
                    │  - tasks                │
                    │  - messages             │
                    │  - file claims          │
                    └─────────────────────────┘
```

## Use Cases

### Parallel Feature Development
1. Lead creates feature tasks
2. Assigns different components to workers
3. Workers claim files before editing
4. Workers broadcast when ready for review
5. Lead reviews and integrates

### Code Review Workflow
1. Worker completes implementation
2. Worker broadcasts "Ready for review: PR #123"
3. Lead reviews and provides feedback
4. Worker addresses feedback
5. Lead merges

### Bug Bash
1. Lead creates bug tasks from issue tracker
2. Workers claim bugs
3. Workers broadcast blockers
4. Lead reassigns or helps unblock

## Demo

Run the E2E demo to see team coordination in action:

```bash
./demo/e2e-demo.sh
```

This simulates alice, bob, and carol coordinating through:
- Connecting to team
- Broadcasting messages
- Assigning tasks
- Claiming files
- Completing tasks

## File Structure

```
plugins/team/
├── .claude-plugin/
│   └── plugin.json          # Plugin manifest
├── .mcp/
│   └── .mcp.json            # MCP server configuration
├── commands/
│   └── team.md              # /team command definition
├── hooks/
│   ├── hooks.json           # Hook definitions
│   ├── start-server.sh      # Check server status
│   └── team-connect.sh      # Auto-connect on session start
├── scripts/
│   ├── mcp-http-bridge.sh   # MCP protocol bridge
│   ├── mcp-bridge-wrapper.sh# Wrapper for environment setup
│   ├── check-messages.sh    # Check for unread messages
│   └── file-coordinator.sh  # File-based fallback (no server)
├── demo/
│   └── e2e-demo.sh          # End-to-end demonstration
├── assets/
│   └── demo.svg             # Animated demo
└── README.md
```

## Requirements

- **jq** - JSON processor (required for all scripts)
- **curl** - HTTP client (standard on macOS/Linux)
- **Node.js** - For the team server

Install jq:
```bash
# macOS
brew install jq

# Ubuntu/Debian
apt-get install jq

# Other
https://jqlang.github.io/jq/download/
```

## Troubleshooting

### Server not running
```
Error: Connection failed
```
Start the team server: `node server.js` in the claude-code-collab directory.

### Agent not found
```
Error: Agent bob not found
```
The target agent must connect to the team before receiving tasks.

### MCP tools not available
Ensure the plugin is installed and the MCP bridge is configured:
```bash
claude mcp list  # Should show 'team' server
```

## Development

### Testing the MCP Bridge

```bash
# Test initialization
echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' | \
  TEAM_NAME=test AGENT_NAME=test bash scripts/mcp-http-bridge.sh

# Test tools/list
echo '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' | \
  TEAM_NAME=test AGENT_NAME=test bash scripts/mcp-http-bridge.sh
```

### Server API

The team server exposes a REST API:

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/health` | GET | Health check |
| `/auth` | POST | Authenticate agent |
| `/teams/:team/agents` | GET | List team members |
| `/teams/:team/tasks` | GET | List team tasks |
| `/teams/:team/broadcast` | POST | Send broadcast |
| `/tasks` | POST | Create task |
| `/tasks/:id` | PATCH | Update task |

## Credits

- Server based on [claude-code-collab](https://github.com/sethdford/claude-code-collab)
- Part of [claude-toolkit](https://github.com/sethdford/claude-toolkit)

## License

MIT
