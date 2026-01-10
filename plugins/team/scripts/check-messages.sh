#!/bin/bash
# Check for new team messages and broadcasts

SERVER_URL="${TEAM_SERVER_URL:-http://localhost:3847}"
TEAM_NAME="${CLAUDE_TEAM_NAME:-dev-team}"
AGENT_NAME="${CLAUDE_TEAM_AGENT:-agent-$$}"

# Get team chat ID (broadcasts go here)
TEAM_CHAT_ID=$(echo -n "team:$TEAM_NAME" | shasum -a 256 | cut -c1-16)

# First authenticate to get UID
AUTH_RESPONSE=$(curl -s -X POST "$SERVER_URL/auth" \
    -H "Content-Type: application/json" \
    -d "{\"handle\": \"$AGENT_NAME\", \"teamName\": \"$TEAM_NAME\", \"agentType\": \"worker\"}")

AGENT_UID=$(echo "$AUTH_RESPONSE" | python3 -c "import sys, json; print(json.load(sys.stdin).get('uid', ''))" 2>/dev/null)

if [ -z "$AGENT_UID" ]; then
    echo '{"error": "Not authenticated"}'
    exit 1
fi

# Get chats for this user
CHATS=$(curl -s "$SERVER_URL/users/$AGENT_UID/chats")

# Filter to show unread messages
echo "$CHATS" | python3 << 'PYEOF'
import sys
import json

try:
    chats = json.load(sys.stdin)
    unread = []
    for chat in chats:
        if chat.get('unread', 0) > 0:
            last_msg = chat.get('lastMessage', {})
            unread.append({
                'chat_id': chat['id'],
                'unread_count': chat['unread'],
                'last_from': last_msg.get('from_handle', 'unknown'),
                'last_text': last_msg.get('text', '')[:100]
            })

    if unread:
        print(json.dumps({'status': 'has_unread', 'messages': unread}))
    else:
        print(json.dumps({'status': 'no_unread', 'messages': []}))
except Exception as e:
    print(json.dumps({'error': str(e)}))
PYEOF
