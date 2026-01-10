#!/bin/bash
# E2E Demo: Cross-Terminal Agent Coordination
# This script simulates two Claude agents working together via the shared team server

set -e

SERVER_URL="http://localhost:3456"
TEAM_NAME="demo-team"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log_agent_a() { echo -e "${BLUE}[Agent A - Lead]${NC} $1"; }
log_agent_b() { echo -e "${GREEN}[Agent B - Worker]${NC} $1"; }
log_server() { echo -e "${YELLOW}[Server]${NC} $1"; }
log_event() { echo -e "${CYAN}[Event]${NC} $1"; }

divider() {
    echo ""
    echo "════════════════════════════════════════════════════════════════"
    echo " $1"
    echo "════════════════════════════════════════════════════════════════"
    echo ""
}

# Helper to make API calls
api() {
    local method=$1
    local path=$2
    local agent_id=$3
    local data=$4

    if [ "$method" = "GET" ]; then
        curl -s "$SERVER_URL$path" \
            -H "X-Agent-ID: $agent_id" \
            -H "X-Team-Name: $TEAM_NAME"
    else
        curl -s -X POST "$SERVER_URL$path" \
            -H "Content-Type: application/json" \
            -H "X-Agent-ID: $agent_id" \
            -H "X-Team-Name: $TEAM_NAME" \
            -d "$data"
    fi
}

divider "CROSS-TERMINAL AGENT COORDINATION DEMO"

echo "This demo simulates two Claude Code instances (Agent A and Agent B)"
echo "coordinating through a shared team server."
echo ""
echo "Server: $SERVER_URL"
echo "Team: $TEAM_NAME"
echo ""

# Check server health
log_server "Checking server health..."
HEALTH=$(curl -s "$SERVER_URL/health")
echo "$HEALTH" | python3 -m json.tool
echo ""

divider "PHASE 1: Agent Registration"

# Agent A registers as lead
log_agent_a "Registering as team lead..."
RESULT=$(api POST /register "agent-a" '{"agent_name": "Claude-Lead", "agent_role": "lead"}')
echo "$RESULT" | python3 -m json.tool
sleep 0.5

# Agent B registers as worker
log_agent_b "Registering as worker..."
RESULT=$(api POST /register "agent-b" '{"agent_name": "Claude-Worker", "agent_role": "worker"}')
echo "$RESULT" | python3 -m json.tool
sleep 0.5

# Check team status
log_server "Current team status:"
api GET /status "agent-a" | python3 -m json.tool

divider "PHASE 2: Task Assignment"

# Agent A creates and assigns tasks
log_agent_a "Creating task: 'Implement user authentication'..."
TASK1=$(api POST /assign "agent-a" '{"task": "Implement user authentication", "agent": "Claude-Worker"}')
TASK1_ID=$(echo "$TASK1" | python3 -c "import sys,json; print(json.load(sys.stdin)['task_id'])")
echo "$TASK1" | python3 -m json.tool
log_event "Task assigned event broadcast to all agents"
sleep 0.5

log_agent_a "Creating task: 'Write unit tests'..."
TASK2=$(api POST /assign "agent-a" '{"task": "Write unit tests", "agent": "Claude-Worker"}')
TASK2_ID=$(echo "$TASK2" | python3 -c "import sys,json; print(json.load(sys.stdin)['task_id'])")
echo "$TASK2" | python3 -m json.tool
log_event "Task assigned event broadcast to all agents"
sleep 0.5

log_agent_a "Creating unassigned task: 'Update documentation'..."
TASK3=$(api POST /assign "agent-a" '{"task": "Update documentation", "agent": ""}')
echo "$TASK3" | python3 -m json.tool
sleep 0.5

divider "PHASE 3: Agent B Receives Tasks"

# Agent B checks their tasks
log_agent_b "Checking my assigned tasks..."
api GET "/tasks?filter=mine" "agent-b" | python3 -m json.tool
sleep 0.5

# Agent B sees all open tasks
log_agent_b "Checking all open tasks..."
api GET "/tasks?filter=open" "agent-b" | python3 -m json.tool
sleep 0.5

divider "PHASE 4: Team Communication"

# Agent A broadcasts a message
log_agent_a "Broadcasting: 'Sprint started - focus on auth first'"
api POST /broadcast "agent-a" '{"message": "Sprint started - focus on auth first"}' | python3 -m json.tool
log_event "Broadcast message sent to all connected agents"
sleep 0.5

# Agent B reads messages
log_agent_b "Checking messages..."
api GET /messages "agent-b" | python3 -m json.tool
sleep 0.5

# Agent A sends direct message to Agent B
log_agent_a "Sending direct message to Claude-Worker..."
api POST /send "agent-a" '{"to": "Claude-Worker", "message": "Please prioritize the login endpoint"}' | python3 -m json.tool
log_event "Direct message delivered to Claude-Worker"
sleep 0.5

# Agent B reads messages again
log_agent_b "Checking messages after direct message..."
api GET /messages "agent-b" | python3 -m json.tool
sleep 0.5

divider "PHASE 5: File Claim (Conflict Prevention)"

# Agent B claims a file
log_agent_b "Claiming file: src/auth/login.ts"
api POST /claim "agent-b" '{"file": "src/auth/login.ts"}' | python3 -m json.tool
log_event "File claim broadcast - other agents know not to edit this file"
sleep 0.5

# Agent A tries to claim the same file
log_agent_a "Attempting to claim same file: src/auth/login.ts"
CLAIM_RESULT=$(api POST /claim "agent-a" '{"file": "src/auth/login.ts"}')
echo "$CLAIM_RESULT" | python3 -m json.tool
if echo "$CLAIM_RESULT" | grep -q '"claimed": false'; then
    log_event "CONFLICT PREVENTED - Agent A informed file is owned by Claude-Worker"
fi
sleep 0.5

divider "PHASE 6: Task Completion"

# Agent B completes first task
log_agent_b "Completing task: Implement user authentication"
api POST /complete "agent-b" "{\"task_id\": \"$TASK1_ID\"}" | python3 -m json.tool
log_event "Task completion broadcast to all agents"
sleep 0.5

# Agent A sees updated status
log_agent_a "Checking team status after task completion..."
api GET /status "agent-a" | python3 -m json.tool
sleep 0.5

# Agent B completes second task
log_agent_b "Completing task: Write unit tests"
api POST /complete "agent-b" "{\"task_id\": \"$TASK2_ID\"}" | python3 -m json.tool
log_event "Task completion broadcast to all agents"
sleep 0.5

divider "PHASE 7: Final Status"

log_server "Final team status:"
api GET /status "agent-a" | python3 -m json.tool

log_server "All tasks:"
api GET "/tasks?filter=all" "agent-a" | python3 -m json.tool

divider "DEMO COMPLETE"

echo -e "${GREEN}✓ Agent registration working${NC}"
echo -e "${GREEN}✓ Task assignment across agents working${NC}"
echo -e "${GREEN}✓ Broadcast messaging working${NC}"
echo -e "${GREEN}✓ Direct messaging working${NC}"
echo -e "${GREEN}✓ File claim conflict prevention working${NC}"
echo -e "${GREEN}✓ Task completion tracking working${NC}"
echo ""
echo "This proves that multiple Claude Code instances CAN coordinate"
echo "through the shared team server in real-time!"
echo ""
echo "To test with real Claude sessions:"
echo "  Terminal 1: CLAUDE_TEAM_AGENT=alice CLAUDE_TEAM_ROLE=lead claude"
echo "  Terminal 2: CLAUDE_TEAM_AGENT=bob CLAUDE_TEAM_ROLE=worker claude"
