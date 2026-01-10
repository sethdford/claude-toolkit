#!/bin/bash
# SessionStart hook: Ensure shared team server is running

SERVER_SCRIPT="${CLAUDE_PLUGIN_ROOT}/../../../packages/team-server/src/shared_server.py"
PORT="${TEAM_SERVER_PORT:-3456}"
LOG_FILE="$HOME/.claude-toolkit/team-server.log"

# Check if server is already running
if curl -s "http://localhost:$PORT/health" > /dev/null 2>&1; then
    echo '{"status": "server_running", "port": '$PORT'}'
    exit 0
fi

# Start server in background
mkdir -p "$HOME/.claude-toolkit"
nohup python3 "$SERVER_SCRIPT" --port "$PORT" >> "$LOG_FILE" 2>&1 &

# Wait for server to start
for i in {1..10}; do
    sleep 0.5
    if curl -s "http://localhost:$PORT/health" > /dev/null 2>&1; then
        echo '{"status": "server_started", "port": '$PORT'}'
        exit 0
    fi
done

echo '{"status": "server_start_failed", "port": '$PORT'}'
exit 1
