# Team Plugin Development

This is the Team Plugin for Claude Code - enabling multi-agent coordination across terminals.

## Quick Reference

### MCP Tools Available
- `team_status` - Get team status
- `team_broadcast` - Send message to team
- `team_tasks` - List tasks
- `team_assign` - Assign task (lead only)
- `team_complete` - Mark task complete
- `team_claim` - Claim file

### Key Files
- `scripts/mcp-http-bridge.py` - MCP protocol bridge (main logic)
- `hooks/team-connect.sh` - Auto-connect on session start
- `commands/team.md` - /team command definition

### Testing
```bash
# Run E2E demo
./demo/e2e-demo.sh

# Test MCP bridge
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}' | \
  TEAM_NAME=test AGENT_NAME=test python3 scripts/mcp-http-bridge.py
```

### Server
The team server runs at `http://localhost:3847` (Node.js/SQLite).
Repository: https://github.com/sethdford/claude-code-collab
