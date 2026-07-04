#!/bin/bash
# Check for new team messages and broadcasts

set -euo pipefail

SERVER_URL="${TEAM_SERVER_URL:-http://localhost:3847}"
TEAM_NAME="${CLAUDE_TEAM_NAME:-dev-team}"
AGENT_NAME="${CLAUDE_TEAM_AGENT:-agent-$$}"
CURL_TIMEOUT="${CURL_TIMEOUT:-10}"

# Check if server is reachable first
if ! curl -sf --max-time 2 "$SERVER_URL/health" >/dev/null 2>&1; then
    echo '{"error": "Team server not reachable", "server": "'"$SERVER_URL"'"}'
    exit 1
fi

# Get team chat ID (broadcasts go here)
TEAM_CHAT_ID=$(echo -n "team:$TEAM_NAME" | shasum -a 256 | cut -c1-16)

# First authenticate to get UID
AUTH_RESPONSE=$(curl -sf --max-time "$CURL_TIMEOUT" -X POST "$SERVER_URL/auth" \
    -H "Content-Type: application/json" \
    -d "{\"handle\": \"$AGENT_NAME\", \"teamName\": \"$TEAM_NAME\", \"agentType\": \"worker\"}" 2>/dev/null) || {
    echo '{"error": "Authentication request failed"}'
    exit 1
}

AGENT_UID=$(echo "$AUTH_RESPONSE" | jq -r '.uid // empty' 2>/dev/null)

if [[ -z "$AGENT_UID" ]]; then
    echo '{"error": "Not authenticated", "response": '"$AUTH_RESPONSE"'}'
    exit 1
fi

# Get chats for this user
CHATS=$(curl -sf --max-time "$CURL_TIMEOUT" "$SERVER_URL/users/$AGENT_UID/chats" 2>/dev/null) || {
    echo '{"error": "Failed to fetch chats"}'
    exit 1
}

# Validate response is JSON
if ! echo "$CHATS" | jq empty 2>/dev/null; then
    echo '{"error": "Invalid response from server"}'
    exit 1
fi

# Filter to show unread messages using jq
echo "$CHATS" | jq '
    [.[] | select(.unread > 0) | {
        chat_id: .id,
        unread_count: .unread,
        last_from: (.lastMessage.from_handle // "unknown"),
        last_text: ((.lastMessage.text // "")[:100])
    }] |
    if length > 0 then
        {status: "has_unread", messages: .}
    else
        {status: "no_unread", messages: []}
    end
' 2>/dev/null || echo '{"error": "Failed to parse response"}'
