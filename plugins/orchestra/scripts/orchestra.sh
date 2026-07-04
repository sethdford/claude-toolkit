#!/bin/bash
#
# Orchestra - Unified orchestration layer
#
# Combines:
# - DAG: Dependency management
# - Wave: Parallel execution with iteration
# - Team: Cross-terminal coordination
# - Signals: Inter-agent communication
#
# State file: .claude/orchestra-state.json
# {
#   "mode": "dag|wave|team|full",
#   "goal": "...",
#   "features": {
#     "dag": true,
#     "wave": true,
#     "team": false,
#     "signals": true
#   },
#   "dag_state": {...},
#   "wave_iteration": 1,
#   "team_name": "...",
#   ...
# }

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(dirname "$SCRIPT_DIR")"
TOOLKIT_ROOT="$(dirname "$PLUGIN_ROOT")"

# Other plugin scripts
DAG_SCRIPT="$TOOLKIT_ROOT/dag/scripts/dag-engine.sh"
SIGNAL_SCRIPT="$TOOLKIT_ROOT/wave/scripts/signal.sh"

STATE_FILE=".claude/orchestra-state.json"
OUTPUTS_DIR=".claude/orchestra-outputs"

#######################################
# Helpers
#######################################

error() {
    echo "ERROR: $1" >&2
    exit 1
}

info() {
    echo "[orchestra] $1"
}

ensure_state() {
    [[ -f "$STATE_FILE" ]] || error "No orchestra session. Run 'orchestra init' first."
}

has_feature() {
    local feature="$1"
    ensure_state
    jq -e --arg f "$feature" '.features[$f] == true' "$STATE_FILE" >/dev/null 2>&1
}

is_team_available() {
    curl -s --max-time 2 "${TEAM_SERVER_URL:-http://localhost:3847}/health" >/dev/null 2>&1
}

#######################################
# Initialization
#######################################

cmd_init() {
    local goal="$1"
    local mode="${2:-full}"

    [[ -n "$goal" ]] || error "Goal required: orchestra init 'Your goal' [mode]"

    mkdir -p .claude "$OUTPUTS_DIR"

    if [[ -f "$STATE_FILE" ]]; then
        error "Session already exists. Run 'orchestra clean' first."
    fi

    # Determine features based on mode
    local dag_enabled=false
    local wave_enabled=false
    local team_enabled=false
    local signals_enabled=true  # Always enable signals

    case "$mode" in
        dag)
            dag_enabled=true
            ;;
        wave)
            wave_enabled=true
            ;;
        team)
            team_enabled=true
            ;;
        full|all)
            dag_enabled=true
            wave_enabled=true
            signals_enabled=true
            # Only enable team if server is available
            if is_team_available; then
                team_enabled=true
            fi
            ;;
        *)
            error "Unknown mode: $mode. Use: dag, wave, team, or full"
            ;;
    esac

    local started_at
    started_at=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    jq -n \
        --arg goal "$goal" \
        --arg mode "$mode" \
        --arg started "$started_at" \
        --argjson dag "$dag_enabled" \
        --argjson wave "$wave_enabled" \
        --argjson team "$team_enabled" \
        --argjson signals "$signals_enabled" \
        '{
            goal: $goal,
            mode: $mode,
            started_at: $started,
            features: {
                dag: $dag,
                wave: $wave,
                team: $team,
                signals: $signals
            },
            wave_iteration: 0,
            team_name: null,
            tasks: {}
        }' > "$STATE_FILE"

    # Initialize sub-systems
    if [[ "$dag_enabled" == "true" ]] && [[ -x "$DAG_SCRIPT" ]]; then
        "$DAG_SCRIPT" init "$goal" 2>/dev/null || true
    fi

    if [[ "$signals_enabled" == "true" ]] && [[ -x "$SIGNAL_SCRIPT" ]]; then
        "$SIGNAL_SCRIPT" clear 2>/dev/null || true
    fi

    info "Initialized orchestra session"
    info "  Goal: $goal"
    info "  Mode: $mode"
    info "  Features:"
    [[ "$dag_enabled" == "true" ]] && info "    - DAG (dependency management)"
    [[ "$wave_enabled" == "true" ]] && info "    - Wave (parallel iteration)"
    [[ "$team_enabled" == "true" ]] && info "    - Team (cross-terminal)"
    [[ "$signals_enabled" == "true" ]] && info "    - Signals (inter-agent comms)"
}

#######################################
# Task Management (unified)
#######################################

cmd_add_task() {
    local task_id="$1"
    local task_name="$2"
    local depends_on="${3:-}"

    ensure_state
    [[ -n "$task_id" ]] || error "Task ID required"
    [[ -n "$task_name" ]] || error "Task name required"

    # Add to orchestra state
    local deps_array="[]"
    if [[ -n "$depends_on" ]]; then
        deps_array=$(echo "$depends_on" | jq -R 'split(",") | map(gsub("^\\s+|\\s+$"; ""))')
    fi

    jq --arg id "$task_id" \
       --arg name "$task_name" \
       --argjson deps "$deps_array" \
       '.tasks[$id] = {name: $name, status: "pending", depends_on: $deps}' \
       "$STATE_FILE" > "${STATE_FILE}.tmp" && mv "${STATE_FILE}.tmp" "$STATE_FILE"

    # Also add to DAG if enabled
    if has_feature "dag" && [[ -x "$DAG_SCRIPT" ]]; then
        "$DAG_SCRIPT" add "$task_id" "$task_name" "$depends_on" 2>/dev/null || true
    fi

    # Broadcast to team if enabled
    if has_feature "team" && is_team_available; then
        local msg="Task added: $task_id ($task_name)"
        curl -s -X POST "${TEAM_SERVER_URL:-http://localhost:3847}/broadcast" \
            -H "Content-Type: application/json" \
            -d "{\"message\": \"$msg\"}" >/dev/null 2>&1 || true
    fi

    info "Added task: $task_id"
}

cmd_ready() {
    ensure_state

    if has_feature "dag" && [[ -x "$DAG_SCRIPT" ]]; then
        "$DAG_SCRIPT" ready
    else
        # Simple ready check without DAG
        jq -r '.tasks | to_entries | map(select(.value.status == "pending" and (.value.depends_on | length) == 0)) | .[].key' "$STATE_FILE"
    fi
}

cmd_start_task() {
    local task_id="$1"

    ensure_state
    [[ -n "$task_id" ]] || error "Task ID required"

    jq --arg id "$task_id" \
       '.tasks[$id].status = "running" | .tasks[$id].started_at = (now | todate)' \
       "$STATE_FILE" > "${STATE_FILE}.tmp" && mv "${STATE_FILE}.tmp" "$STATE_FILE"

    if has_feature "dag" && [[ -x "$DAG_SCRIPT" ]]; then
        "$DAG_SCRIPT" start "$task_id" 2>/dev/null || true
    fi

    if has_feature "signals" && [[ -x "$SIGNAL_SCRIPT" ]]; then
        "$SIGNAL_SCRIPT" send "task-events" "{\"event\":\"started\",\"task\":\"$task_id\"}" 2>/dev/null || true
    fi

    info "Started: $task_id"
}

cmd_complete_task() {
    local task_id="$1"
    local result="${2:-success}"

    ensure_state
    [[ -n "$task_id" ]] || error "Task ID required"

    local status="completed"
    [[ "$result" == "failed" ]] && status="failed"

    jq --arg id "$task_id" \
       --arg status "$status" \
       '.tasks[$id].status = $status | .tasks[$id].completed_at = (now | todate)' \
       "$STATE_FILE" > "${STATE_FILE}.tmp" && mv "${STATE_FILE}.tmp" "$STATE_FILE"

    if has_feature "dag" && [[ -x "$DAG_SCRIPT" ]]; then
        "$DAG_SCRIPT" complete "$task_id" "$result" 2>/dev/null || true
    fi

    if has_feature "signals" && [[ -x "$SIGNAL_SCRIPT" ]]; then
        "$SIGNAL_SCRIPT" send "task-events" "{\"event\":\"completed\",\"task\":\"$task_id\",\"result\":\"$result\"}" 2>/dev/null || true
    fi

    if has_feature "team" && is_team_available; then
        local msg="Task $status: $task_id"
        curl -s -X POST "${TEAM_SERVER_URL:-http://localhost:3847}/broadcast" \
            -H "Content-Type: application/json" \
            -d "{\"message\": \"$msg\"}" >/dev/null 2>&1 || true
    fi

    info "Completed: $task_id ($status)"
}

#######################################
# Wave Management
#######################################

cmd_next_wave() {
    ensure_state

    if ! has_feature "wave"; then
        error "Wave feature not enabled"
    fi

    local iteration
    iteration=$(jq '.wave_iteration' "$STATE_FILE")
    iteration=$((iteration + 1))

    jq --argjson iter "$iteration" '.wave_iteration = $iter' \
       "$STATE_FILE" > "${STATE_FILE}.tmp" && mv "${STATE_FILE}.tmp" "$STATE_FILE"

    if has_feature "signals" && [[ -x "$SIGNAL_SCRIPT" ]]; then
        "$SIGNAL_SCRIPT" send "wave-events" "{\"event\":\"wave-start\",\"iteration\":$iteration}" 2>/dev/null || true
    fi

    info "Starting wave $iteration"
    echo "$iteration"
}

cmd_wave_status() {
    ensure_state

    local iteration
    iteration=$(jq '.wave_iteration' "$STATE_FILE")
    info "Current wave: $iteration"
}

#######################################
# Team Integration
#######################################

cmd_team_join() {
    local team_name="$1"
    local agent_name="${2:-orchestrator}"

    ensure_state
    [[ -n "$team_name" ]] || error "Team name required"

    if ! is_team_available; then
        error "Team server not available at ${TEAM_SERVER_URL:-http://localhost:3847}"
    fi

    jq --arg team "$team_name" '.team_name = $team' \
       "$STATE_FILE" > "${STATE_FILE}.tmp" && mv "${STATE_FILE}.tmp" "$STATE_FILE"

    # Register with team server
    curl -s -X POST "${TEAM_SERVER_URL:-http://localhost:3847}/agents" \
        -H "Content-Type: application/json" \
        -d "{\"name\": \"$agent_name\", \"team\": \"$team_name\", \"role\": \"lead\"}" >/dev/null 2>&1

    info "Joined team: $team_name as $agent_name"
}

cmd_team_broadcast() {
    local message="$1"

    ensure_state
    [[ -n "$message" ]] || error "Message required"

    if ! is_team_available; then
        error "Team server not available"
    fi

    curl -s -X POST "${TEAM_SERVER_URL:-http://localhost:3847}/broadcast" \
        -H "Content-Type: application/json" \
        -d "{\"message\": \"$message\"}" >/dev/null 2>&1

    info "Broadcast: $message"
}

#######################################
# Signal Shortcuts
#######################################

cmd_signal() {
    local channel="$1"
    shift
    local data="$*"

    ensure_state

    if ! has_feature "signals" || [[ ! -x "$SIGNAL_SCRIPT" ]]; then
        error "Signals not available"
    fi

    "$SIGNAL_SCRIPT" send "$channel" "$data"
}

cmd_signals() {
    local channel="${1:-}"

    ensure_state

    if ! has_feature "signals" || [[ ! -x "$SIGNAL_SCRIPT" ]]; then
        error "Signals not available"
    fi

    if [[ -n "$channel" ]]; then
        "$SIGNAL_SCRIPT" read "$channel"
    else
        "$SIGNAL_SCRIPT" stats
    fi
}

#######################################
# Status & Info
#######################################

cmd_status() {
    ensure_state

    local goal mode iteration
    goal=$(jq -r '.goal' "$STATE_FILE")
    mode=$(jq -r '.mode' "$STATE_FILE")
    iteration=$(jq '.wave_iteration' "$STATE_FILE")

    local total completed running pending failed
    total=$(jq '.tasks | length' "$STATE_FILE")
    completed=$(jq '[.tasks[] | select(.status == "completed")] | length' "$STATE_FILE")
    running=$(jq '[.tasks[] | select(.status == "running")] | length' "$STATE_FILE")
    pending=$(jq '[.tasks[] | select(.status == "pending")] | length' "$STATE_FILE")
    failed=$(jq '[.tasks[] | select(.status == "failed")] | length' "$STATE_FILE")

    echo ""
    echo "Orchestra Status"
    echo "================"
    echo ""
    echo "Goal: $goal"
    echo "Mode: $mode"
    echo ""
    echo "Features:"
    has_feature "dag" && echo "  [x] DAG" || echo "  [ ] DAG"
    has_feature "wave" && echo "  [x] Wave (iteration: $iteration)" || echo "  [ ] Wave"
    has_feature "team" && echo "  [x] Team" || echo "  [ ] Team"
    has_feature "signals" && echo "  [x] Signals" || echo "  [ ] Signals"
    echo ""
    echo "Tasks: $completed/$total completed"
    echo "  Completed: $completed"
    echo "  Running:   $running"
    echo "  Pending:   $pending"
    echo "  Failed:    $failed"
    echo ""
    echo "Ready to run:"
    cmd_ready 2>/dev/null | sed 's/^/  - /' || echo "  (none)"
}

cmd_json() {
    ensure_state
    cat "$STATE_FILE"
}

cmd_clean() {
    rm -f "$STATE_FILE"
    rm -rf "$OUTPUTS_DIR"
    rm -rf .claude/dag-state.json .claude/dag-outputs
    rm -rf .claude/wave-state.local.md .claude/wave-outputs
    rm -rf .claude/signals

    info "Cleaned all orchestra state"
}

cmd_is_complete() {
    ensure_state

    local incomplete
    incomplete=$(jq '[.tasks[] | select(.status != "completed" and .status != "failed")] | length' "$STATE_FILE")

    if [[ "$incomplete" -eq 0 ]]; then
        echo "true"
        return 0
    else
        echo "false"
        return 1
    fi
}

#######################################
# Main
#######################################

main() {
    local cmd="${1:-help}"
    shift || true

    case "$cmd" in
        # Initialization
        init)           cmd_init "$@" ;;
        clean)          cmd_clean ;;

        # Task management
        add|add-task)   cmd_add_task "$@" ;;
        ready)          cmd_ready ;;
        start)          cmd_start_task "$@" ;;
        complete)       cmd_complete_task "$@" ;;

        # Wave
        next-wave)      cmd_next_wave ;;
        wave-status)    cmd_wave_status ;;

        # Team
        team-join)      cmd_team_join "$@" ;;
        broadcast)      cmd_team_broadcast "$@" ;;

        # Signals
        signal)         cmd_signal "$@" ;;
        signals)        cmd_signals "$@" ;;

        # Status
        status)         cmd_status ;;
        json)           cmd_json ;;
        is-complete)    cmd_is_complete ;;

        help|--help|-h)
            cat << 'EOF'
Orchestra - Unified orchestration layer

MODES:
  dag   - Dependency management only
  wave  - Parallel iteration only
  team  - Cross-terminal coordination only
  full  - All features enabled (default)

COMMANDS:
  init "goal" [mode]     Start new session
  clean                  Remove all state

TASK MANAGEMENT:
  add ID "name" [deps]   Add task (deps: comma-separated)
  ready                  List ready tasks
  start ID               Mark task as running
  complete ID [result]   Mark task done (result: success|failed)

WAVE:
  next-wave              Start next wave iteration
  wave-status            Show wave info

TEAM:
  team-join NAME [AGENT] Join team as agent
  broadcast MESSAGE      Send message to team

SIGNALS:
  signal CHANNEL DATA    Send signal
  signals [CHANNEL]      Read signals or stats

STATUS:
  status                 Show overall status
  json                   Raw JSON state
  is-complete            Check if done

EXAMPLES:
  orchestra init "Build REST API" full
  orchestra add auth "Implement auth"
  orchestra add routes "Build routes" auth
  orchestra start auth
  orchestra complete auth
  orchestra status

EOF
            ;;
        *)
            error "Unknown command: $cmd. Use --help for usage."
            ;;
    esac
}

main "$@"
