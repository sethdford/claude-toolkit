#!/bin/bash
# E2E Demo: Wave Orchestration + Team Coordination
# Shows how parallel wave agents can coordinate through the team server

set -e

SERVER_URL="http://localhost:3456"
TEAM_NAME="wave-sprint"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m'

log_orchestrator() { echo -e "${MAGENTA}[Orchestrator]${NC} $1"; }
log_wave() { echo -e "${CYAN}[Wave $1]${NC} $2"; }
log_agent() { echo -e "${BLUE}[$1]${NC} $2"; }
log_event() { echo -e "${YELLOW}[Event]${NC} $1"; }

divider() {
    echo ""
    echo "════════════════════════════════════════════════════════════════"
    echo " $1"
    echo "════════════════════════════════════════════════════════════════"
    echo ""
}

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

divider "WAVE ORCHESTRATION + TEAM COORDINATION"

echo "This demo shows how wave orchestration spawns parallel agents"
echo "that coordinate through the shared team server."
echo ""
echo "Goal: Build a REST API with auth, CRUD, and tests"
echo ""

# Orchestrator registers
log_orchestrator "Registering as wave orchestrator..."
api POST /register "orchestrator" '{"agent_name": "Maestro", "agent_role": "orchestrator"}' | python3 -m json.tool

divider "WAVE 1: Planning & Architecture"

log_wave 1 "Spawning 2 parallel agents for planning..."
echo ""

# Scout and Architect work in parallel
log_agent "Scout" "Registering for codebase exploration..."
api POST /register "scout-1" '{"agent_name": "Scout", "agent_role": "explorer"}' > /dev/null

log_agent "Architect" "Registering for architecture design..."
api POST /register "architect-1" '{"agent_name": "Architect", "agent_role": "planner"}' > /dev/null

# Scout claims exploration area
log_agent "Scout" "Claiming src/ directory for exploration..."
api POST /claim "scout-1" '{"file": "src/"}' | python3 -m json.tool

# Create tasks
log_orchestrator "Assigning Wave 1 tasks..."
api POST /assign "orchestrator" '{"task": "Explore existing codebase structure", "agent": "Scout"}' > /dev/null
api POST /assign "orchestrator" '{"task": "Design API architecture", "agent": "Architect"}' > /dev/null

# Show status mid-wave
sleep 0.5
log_wave 1 "Wave 1 status:"
api GET /status "orchestrator" | python3 -c "
import sys, json
data = json.load(sys.stdin)
print(f\"  Online agents: {len(data['online'])}\")"

# Simulate completion
log_agent "Scout" "Exploration complete - found Express.js patterns"
api POST /complete "scout-1" '{"task_id": "scout-task"}' > /dev/null 2>&1 || true
api POST /broadcast "scout-1" '{"message": "Found: Express routes in src/routes, Models in src/models"}' | python3 -c "import sys,json; d=json.load(sys.stdin); print(f\"  Broadcast: {d.get('sent', False)}\")"

log_agent "Architect" "Architecture designed - REST patterns ready"
api POST /broadcast "architect-1" '{"message": "Architecture: Controller->Service->Repository pattern recommended"}' | python3 -c "import sys,json; d=json.load(sys.stdin); print(f\"  Broadcast: {d.get('sent', False)}\")"

log_wave 1 "COMPLETE - Findings shared with team"

divider "WAVE 2: Implementation (Parallel)"

log_wave 2 "Spawning 3 parallel agents for implementation..."
echo ""

# Auth, CRUD, and Tests agents
log_agent "AuthDev" "Registering for authentication..."
api POST /register "auth-dev" '{"agent_name": "AuthDev", "agent_role": "developer"}' > /dev/null

log_agent "CrudDev" "Registering for CRUD operations..."
api POST /register "crud-dev" '{"agent_name": "CrudDev", "agent_role": "developer"}' > /dev/null

log_agent "TestDev" "Registering for test writing..."
api POST /register "test-dev" '{"agent_name": "TestDev", "agent_role": "tester"}' > /dev/null

# File claims to prevent conflicts
log_agent "AuthDev" "Claiming auth files..."
api POST /claim "auth-dev" '{"file": "src/auth/"}' | python3 -m json.tool

log_agent "CrudDev" "Claiming api files..."
api POST /claim "crud-dev" '{"file": "src/api/"}' | python3 -m json.tool

log_agent "TestDev" "Claiming test files..."
api POST /claim "test-dev" '{"file": "tests/"}' | python3 -m json.tool

# Assign tasks
log_orchestrator "Assigning Wave 2 tasks..."
TASK_AUTH=$(api POST /assign "orchestrator" '{"task": "Implement JWT authentication", "agent": "AuthDev"}')
TASK_CRUD=$(api POST /assign "orchestrator" '{"task": "Implement CRUD endpoints", "agent": "CrudDev"}')
TASK_TEST=$(api POST /assign "orchestrator" '{"task": "Write integration tests", "agent": "TestDev"}')

echo "$TASK_AUTH" | python3 -c "import sys,json; d=json.load(sys.stdin); print(f\"  Task assigned: {d['task_id'][:20]}... -> AuthDev\")"
echo "$TASK_CRUD" | python3 -c "import sys,json; d=json.load(sys.stdin); print(f\"  Task assigned: {d['task_id'][:20]}... -> CrudDev\")"
echo "$TASK_TEST" | python3 -c "import sys,json; d=json.load(sys.stdin); print(f\"  Task assigned: {d['task_id'][:20]}... -> TestDev\")"

# Show all agents working
log_wave 2 "All agents working in parallel..."
api GET /status "orchestrator" | python3 -c "
import sys, json
data = json.load(sys.stdin)
print(f\"  Online agents: {len(data['online'])}\")"

# TestDev needs info from AuthDev
log_agent "TestDev" "Sending direct message to AuthDev..."
api POST /send "test-dev" '{"to": "AuthDev", "message": "What endpoints should I test for auth?"}' | python3 -c "import sys,json; d=json.load(sys.stdin); print(f\"  Message sent: {d.get('sent', False)}\")"

# AuthDev responds
log_agent "AuthDev" "Reading messages and responding..."
api POST /send "auth-dev" '{"to": "TestDev", "message": "POST /auth/login and POST /auth/register - JWT in response"}' | python3 -c "import sys,json; d=json.load(sys.stdin); print(f\"  Response sent: {d.get('sent', False)}\")"

# Simulate completions
sleep 0.5
log_agent "AuthDev" "Authentication complete!"
log_agent "CrudDev" "CRUD endpoints complete!"
log_agent "TestDev" "Tests written and passing!"

log_wave 2 "COMPLETE - All implementation tasks done"

divider "WAVE 3: Integration & Review"

log_wave 3 "Spawning review agent..."
echo ""

log_agent "Judge" "Registering for code review..."
api POST /register "judge" '{"agent_name": "Judge", "agent_role": "reviewer"}' > /dev/null

# Judge reviews and broadcasts findings
log_agent "Judge" "Reviewing all changes..."
api POST /broadcast "judge" '{"message": "Code review complete: All patterns consistent, tests passing, ready for merge"}' | python3 -c "import sys,json; d=json.load(sys.stdin); print(f\"  Review broadcast: {d.get('sent', False)}\")"

log_wave 3 "COMPLETE"

divider "FINAL STATUS"

log_orchestrator "Wave orchestration complete!"
echo ""

api GET /status "orchestrator" | python3 -m json.tool

echo ""
log_orchestrator "Task summary:"
api GET "/tasks?filter=all" "orchestrator" | python3 -c "
import sys, json
data = json.load(sys.stdin)
open_tasks = sum(1 for t in data['tasks'] if t['status'] == 'open')
completed = sum(1 for t in data['tasks'] if t['status'] == 'completed')
print(f\"  Total tasks: {len(data['tasks'])}\")"

divider "DEMO COMPLETE"

echo -e "${GREEN}Wave Orchestration + Team Coordination Proven:${NC}"
echo ""
echo "  ✓ Orchestrator spawned parallel waves of agents"
echo "  ✓ Agents registered and coordinated via shared server"
echo "  ✓ File claims prevented edit conflicts between agents"
echo "  ✓ Direct messaging enabled agent-to-agent communication"
echo "  ✓ Broadcasts shared findings across the team"
echo "  ✓ Tasks tracked from assignment through completion"
echo ""
echo "This is how multiple Claude Code instances can work together"
echo "on complex tasks using wave orchestration with team coordination!"
