#!/bin/bash
# End-to-End Team Coordination Demo
# This script simulates multiple agents interacting through the MCP bridge

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BRIDGE="${SCRIPT_DIR}/../scripts/mcp-http-bridge.py"
SERVER_URL="http://localhost:3847"
TEAM_NAME="demo-team-$(date +%s)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

print_header() {
    echo ""
    echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}  $1${NC}"
    echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
}

print_agent() {
    local agent=$1
    local color=$2
    local action=$3
    echo -e "${color}[$agent]${NC} $action"
}

# Function to call MCP tool
call_mcp_tool() {
    local agent_name=$1
    local agent_role=$2
    local tool_name=$3
    local tool_args=$4

    echo "{\"jsonrpc\": \"2.0\", \"id\": 1, \"method\": \"tools/call\", \"params\": {\"name\": \"$tool_name\", \"arguments\": $tool_args}}" | \
        TEAM_SERVER_URL="$SERVER_URL" \
        TEAM_NAME="$TEAM_NAME" \
        AGENT_NAME="$agent_name" \
        AGENT_ROLE="$agent_role" \
        python3 "$BRIDGE" 2>/dev/null | \
        python3 -c "import sys,json; r=json.load(sys.stdin); print(r.get('result',{}).get('content',[{}])[0].get('text','Error'))"
}

# Function to connect agent (initialize MCP)
connect_agent() {
    local agent_name=$1
    local agent_role=$2

    echo "{\"jsonrpc\": \"2.0\", \"id\": 1, \"method\": \"initialize\", \"params\": {}}" | \
        TEAM_SERVER_URL="$SERVER_URL" \
        TEAM_NAME="$TEAM_NAME" \
        AGENT_NAME="$agent_name" \
        AGENT_ROLE="$agent_role" \
        python3 "$BRIDGE" 2>&1 | grep -q "protocolVersion" && echo "Connected" || echo "Failed"
}

echo ""
echo -e "${GREEN}╔═══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║          TEAM COORDINATION E2E DEMO                           ║${NC}"
echo -e "${GREEN}║          Team: $TEAM_NAME                        ║${NC}"
echo -e "${GREEN}╚═══════════════════════════════════════════════════════════════╝${NC}"

# ═══════════════════════════════════════════════════════════════
print_header "STEP 1: Alice (Team Lead) Connects"
# ═══════════════════════════════════════════════════════════════

print_agent "ALICE" "$YELLOW" "Connecting as team lead..."
result=$(connect_agent "alice" "lead")
print_agent "ALICE" "$YELLOW" "Status: $result"

print_agent "ALICE" "$YELLOW" "Checking team status..."
call_mcp_tool "alice" "lead" "team_status" "{}"

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "STEP 2: Bob (Worker) Connects"
# ═══════════════════════════════════════════════════════════════

print_agent "BOB" "$BLUE" "Connecting as worker..."
result=$(connect_agent "bob" "worker")
print_agent "BOB" "$BLUE" "Status: $result"

print_agent "BOB" "$BLUE" "Checking my tasks..."
call_mcp_tool "bob" "worker" "team_tasks" "{\"filter\": \"mine\"}"

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "STEP 3: Carol (Worker) Connects"
# ═══════════════════════════════════════════════════════════════

print_agent "CAROL" "$GREEN" "Connecting as worker..."
result=$(connect_agent "carol" "worker")
print_agent "CAROL" "$GREEN" "Status: $result"

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "STEP 4: Alice Broadcasts Sprint Kickoff"
# ═══════════════════════════════════════════════════════════════

print_agent "ALICE" "$YELLOW" "Broadcasting to team..."
call_mcp_tool "alice" "lead" "team_broadcast" "{\"message\": \"Sprint started! Check your assigned tasks.\"}"

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "STEP 5: Alice Assigns Tasks"
# ═══════════════════════════════════════════════════════════════

print_agent "ALICE" "$YELLOW" "Assigning authentication task to Bob..."
call_mcp_tool "alice" "lead" "team_assign" "{\"agent\": \"bob\", \"task\": \"Implement user authentication\", \"description\": \"Add JWT-based auth to the API\"}"

print_agent "ALICE" "$YELLOW" "Assigning testing task to Carol..."
call_mcp_tool "alice" "lead" "team_assign" "{\"agent\": \"carol\", \"task\": \"Write integration tests\", \"description\": \"Cover all API endpoints with tests\"}"

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "STEP 6: Bob Checks His Tasks"
# ═══════════════════════════════════════════════════════════════

print_agent "BOB" "$BLUE" "Checking my assigned tasks..."
call_mcp_tool "bob" "worker" "team_tasks" "{\"filter\": \"mine\"}"

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "STEP 7: Bob Claims a File"
# ═══════════════════════════════════════════════════════════════

print_agent "BOB" "$BLUE" "Claiming src/auth/handler.ts to prevent conflicts..."
call_mcp_tool "bob" "worker" "team_claim" "{\"file\": \"src/auth/handler.ts\"}"

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "STEP 8: Carol Checks Her Tasks"
# ═══════════════════════════════════════════════════════════════

print_agent "CAROL" "$GREEN" "Checking my assigned tasks..."
call_mcp_tool "carol" "worker" "team_tasks" "{\"filter\": \"mine\"}"

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "STEP 9: Bob Completes His Task"
# ═══════════════════════════════════════════════════════════════

print_agent "BOB" "$BLUE" "Getting task ID..."
# Get Bob's task ID
TASK_ID=$(curl -s "$SERVER_URL/teams/$TEAM_NAME/tasks" | python3 -c "
import sys, json
tasks = json.load(sys.stdin)
for t in tasks:
    if t.get('owner_handle') == 'bob' and 'authentication' in t.get('subject', '').lower():
        print(t['id'])
        break
" 2>/dev/null)

if [ -n "$TASK_ID" ]; then
    print_agent "BOB" "$BLUE" "Completing task: $TASK_ID"
    call_mcp_tool "bob" "worker" "team_complete" "{\"task_id\": \"$TASK_ID\"}"
else
    print_agent "BOB" "$BLUE" "No task found to complete"
fi

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "STEP 10: Bob Broadcasts Completion"
# ═══════════════════════════════════════════════════════════════

print_agent "BOB" "$BLUE" "Broadcasting completion to team..."
call_mcp_tool "bob" "worker" "team_broadcast" "{\"message\": \"Authentication module complete! Ready for review.\"}"

sleep 1

# ═══════════════════════════════════════════════════════════════
print_header "FINAL: Team Status"
# ═══════════════════════════════════════════════════════════════

print_agent "ALICE" "$YELLOW" "Checking final team status..."
call_mcp_tool "alice" "lead" "team_status" "{}"

echo ""
print_agent "ALICE" "$YELLOW" "Listing all tasks..."
call_mcp_tool "alice" "lead" "team_tasks" "{\"filter\": \"all\"}"

echo ""
echo -e "${GREEN}╔═══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║                    DEMO COMPLETE!                              ║${NC}"
echo -e "${GREEN}╚═══════════════════════════════════════════════════════════════╝${NC}"
echo ""
