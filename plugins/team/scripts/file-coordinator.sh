#!/bin/bash
# Simple file-based cross-terminal coordination
# No server required - just shared files

COORD_DIR="$HOME/.claude-toolkit/coordination"
mkdir -p "$COORD_DIR"

AGENT_NAME="${CLAUDE_TEAM_AGENT:-$(hostname)-$$}"
TEAM_FILE="$COORD_DIR/team.json"
TASKS_FILE="$COORD_DIR/tasks.json"
MESSAGES_FILE="$COORD_DIR/messages.json"

# Initialize files if they don't exist
init_files() {
    [ -f "$TEAM_FILE" ] || echo '{"agents":{}}' > "$TEAM_FILE"
    [ -f "$TASKS_FILE" ] || echo '{"tasks":[]}' > "$TASKS_FILE"
    [ -f "$MESSAGES_FILE" ] || echo '{"messages":[]}' > "$MESSAGES_FILE"
}

# Register this agent
register() {
    init_files
    local now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    python3 << EOF
import json
with open("$TEAM_FILE", "r+") as f:
    data = json.load(f)
    data["agents"]["$AGENT_NAME"] = {
        "role": "${CLAUDE_TEAM_ROLE:-worker}",
        "last_seen": "$now"
    }
    f.seek(0)
    json.dump(data, f, indent=2)
    f.truncate()
print(json.dumps({"registered": "$AGENT_NAME"}))
EOF
}

# List online agents (seen in last 5 min)
status() {
    init_files
    python3 << 'EOF'
import json
from datetime import datetime, timedelta

with open("$TEAM_FILE") as f:
    data = json.load(f)

cutoff = datetime.utcnow() - timedelta(minutes=5)
online = []
for name, info in data.get("agents", {}).items():
    try:
        last_seen = datetime.fromisoformat(info["last_seen"].replace("Z", "+00:00"))
        if last_seen.replace(tzinfo=None) > cutoff:
            online.append({"name": name, "role": info["role"]})
    except:
        pass

print(json.dumps({"online": online, "count": len(online)}, indent=2))
EOF
}

# Post a message
broadcast() {
    local message="$1"
    local now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    python3 << EOF
import json
with open("$MESSAGES_FILE", "r+") as f:
    data = json.load(f)
    data["messages"].append({
        "from": "$AGENT_NAME",
        "message": """$message""",
        "time": "$now"
    })
    # Keep last 100 messages
    data["messages"] = data["messages"][-100:]
    f.seek(0)
    json.dump(data, f, indent=2)
    f.truncate()
print(json.dumps({"sent": True}))
EOF
}

# Read messages
messages() {
    init_files
    python3 << 'EOF'
import json
with open("$MESSAGES_FILE") as f:
    data = json.load(f)
# Last 10 messages
recent = data.get("messages", [])[-10:]
print(json.dumps({"messages": recent}, indent=2))
EOF
}

# Assign a task
assign() {
    local task="$1"
    local to="$2"
    local now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    local id="task-$(date +%s)"
    python3 << EOF
import json
with open("$TASKS_FILE", "r+") as f:
    data = json.load(f)
    data["tasks"].append({
        "id": "$id",
        "task": """$task""",
        "assigned_to": "$to",
        "from": "$AGENT_NAME",
        "status": "open",
        "created": "$now"
    })
    f.seek(0)
    json.dump(data, f, indent=2)
    f.truncate()
print(json.dumps({"task_id": "$id", "assigned_to": "$to"}))
EOF
}

# List tasks
tasks() {
    local filter="${1:-all}"
    python3 << EOF
import json
with open("$TASKS_FILE") as f:
    data = json.load(f)
tasks = data.get("tasks", [])
if "$filter" == "mine":
    tasks = [t for t in tasks if t.get("assigned_to") == "$AGENT_NAME"]
elif "$filter" == "open":
    tasks = [t for t in tasks if t.get("status") == "open"]
print(json.dumps({"tasks": tasks}, indent=2))
EOF
}

# Main
case "$1" in
    register) register ;;
    status) status ;;
    broadcast) broadcast "$2" ;;
    messages) messages ;;
    assign) assign "$2" "$3" ;;
    tasks) tasks "$2" ;;
    *) echo "Usage: $0 {register|status|broadcast|messages|assign|tasks}" ;;
esac
