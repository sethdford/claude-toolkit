#!/bin/bash
# SessionStart hook: Connect to team and show status

SERVER_URL="${TEAM_SERVER_URL:-http://localhost:3847}"
TEAM_NAME="${CLAUDE_TEAM_NAME:-dev-team}"
AGENT_NAME="${CLAUDE_TEAM_AGENT:-agent-$$}"
AGENT_ROLE="${CLAUDE_TEAM_ROLE:-worker}"

# Map role to server format
if [ "$AGENT_ROLE" = "lead" ]; then
    AGENT_TYPE="team-lead"
else
    AGENT_TYPE="worker"
fi

# Check if server is reachable
if ! curl -s "$SERVER_URL/health" > /dev/null 2>&1; then
    echo '{"status": "disconnected", "message": "Team server not reachable"}'
    exit 0
fi

# Authenticate
AUTH_RESPONSE=$(curl -s -X POST "$SERVER_URL/auth" \
    -H "Content-Type: application/json" \
    -d "{\"handle\": \"$AGENT_NAME\", \"teamName\": \"$TEAM_NAME\", \"agentType\": \"$AGENT_TYPE\"}")

# Extract UID
AGENT_UID=$(echo "$AUTH_RESPONSE" | python3 -c "import sys, json; print(json.load(sys.stdin).get('uid', ''))" 2>/dev/null)

if [ -z "$AGENT_UID" ]; then
    echo '{"status": "auth_failed", "response": '"$AUTH_RESPONSE"'}'
    exit 0
fi

# Get team info
AGENTS=$(curl -s "$SERVER_URL/teams/$TEAM_NAME/agents")
TASKS=$(curl -s "$SERVER_URL/teams/$TEAM_NAME/tasks")

# Count agents and tasks
AGENT_COUNT=$(echo "$AGENTS" | python3 -c "import sys, json; print(len(json.load(sys.stdin)))" 2>/dev/null || echo "0")
TASK_COUNT=$(echo "$TASKS" | python3 -c "import sys, json; d=json.load(sys.stdin); print(len([t for t in d if t.get('owner_handle')=='$AGENT_NAME' and t.get('status')=='open']))" 2>/dev/null || echo "0")

# Output status
cat << EOF
{
  "status": "connected",
  "agent": "$AGENT_NAME",
  "role": "$AGENT_ROLE",
  "team": "$TEAM_NAME",
  "team_size": $AGENT_COUNT,
  "my_open_tasks": $TASK_COUNT,
  "message": "Connected to $TEAM_NAME as $AGENT_NAME ($AGENT_ROLE). $TASK_COUNT open tasks assigned to you."
}
EOF
