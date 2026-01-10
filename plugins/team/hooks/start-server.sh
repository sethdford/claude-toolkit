#!/bin/bash
# SessionStart hook: Ensure shared team server is running

PORT="${TEAM_SERVER_PORT:-3847}"

# Check if server is already running
if curl -s "http://localhost:$PORT/health" > /dev/null 2>&1; then
    echo '{"status": "server_running", "port": '$PORT'}'
    exit 0
fi

# Server not running - inform user
echo '{"status": "server_not_running", "port": '$PORT', "message": "Team server not running. Start it with: cd ~/Downloads/claude-collab-local && node server.js"}'
exit 0
