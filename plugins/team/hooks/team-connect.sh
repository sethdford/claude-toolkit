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
AGENT_UID=$(echo "$AUTH_RESPONSE" | jq -r '.uid // empty' 2>/dev/null)

if [ -z "$AGENT_UID" ]; then
    echo '{"status": "auth_failed", "response": '"$AUTH_RESPONSE"'}'
    exit 0
fi

# Get team info
AGENTS=$(curl -s "$SERVER_URL/teams/$TEAM_NAME/agents")
TASKS=$(curl -s "$SERVER_URL/teams/$TEAM_NAME/tasks")

# Count agents and tasks using jq
AGENT_COUNT=$(echo "$AGENTS" | jq 'length' 2>/dev/null || echo "0")
TASK_COUNT=$(echo "$TASKS" | jq --arg name "$AGENT_NAME" '[.[] | select(.owner_handle == $name and .status == "open")] | length' 2>/dev/null || echo "0")

# Output status
jq -n \
    --arg agent "$AGENT_NAME" \
    --arg role "$AGENT_ROLE" \
    --arg team "$TEAM_NAME" \
    --argjson team_size "$AGENT_COUNT" \
    --argjson tasks "$TASK_COUNT" \
    '{
        status: "connected",
        agent: $agent,
        role: $role,
        team: $team,
        team_size: $team_size,
        my_open_tasks: $tasks,
        message: "Connected to \($team) as \($agent) (\($role)). \($tasks) open tasks assigned to you."
    }'
