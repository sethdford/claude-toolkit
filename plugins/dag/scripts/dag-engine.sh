#!/bin/bash
#
# DAG Engine - Manages task dependency graphs for orchestration
#
# State file format (.claude/dag-state.json):
# {
#   "goal": "Build auth system",
#   "started_at": "2025-01-17T...",
#   "tasks": {
#     "task-1": {"name": "Design API", "status": "completed", "depends_on": []},
#     "task-2": {"name": "Build models", "status": "running", "depends_on": ["task-1"]},
#     "task-3": {"name": "Build routes", "status": "ready", "depends_on": ["task-1"]},
#     "task-4": {"name": "Write tests", "status": "pending", "depends_on": ["task-2", "task-3"]}
#   }
# }
#
# Status transitions: pending -> ready -> running -> completed|failed
#

set -euo pipefail

DAG_STATE_FILE=".claude/dag-state.json"
DAG_OUTPUTS_DIR=".claude/dag-outputs"

#######################################
# Helpers
#######################################

error() {
    echo "ERROR: $1" >&2
    exit 1
}

ensure_state_exists() {
    [[ -f "$DAG_STATE_FILE" ]] || error "No active DAG. Run /dag init first."
}

#######################################
# Commands
#######################################

cmd_init() {
    local goal="$1"

    [[ -n "$goal" ]] || error "Goal required: dag-engine.sh init \"Your goal\""

    mkdir -p .claude "$DAG_OUTPUTS_DIR"

    if [[ -f "$DAG_STATE_FILE" ]]; then
        error "DAG already exists. Run /dag clean first or use /dag add to add tasks."
    fi

    local started_at
    started_at=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    jq -n \
        --arg goal "$goal" \
        --arg started "$started_at" \
        '{
            goal: $goal,
            started_at: $started,
            tasks: {}
        }' > "$DAG_STATE_FILE"

    echo "DAG initialized: $goal"
    echo "State file: $DAG_STATE_FILE"
}

cmd_add() {
    local task_id="$1"
    local task_name="$2"
    local depends_on="${3:-}"

    ensure_state_exists

    [[ -n "$task_id" ]] || error "Task ID required"
    [[ -n "$task_name" ]] || error "Task name required"

    # Parse dependencies (comma-separated)
    local deps_array="[]"
    if [[ -n "$depends_on" ]]; then
        deps_array=$(echo "$depends_on" | jq -R 'split(",") | map(gsub("^\\s+|\\s+$"; ""))')
    fi

    # Add task with initial status
    local initial_status="pending"
    if [[ "$deps_array" == "[]" ]]; then
        initial_status="ready"  # No deps = immediately ready
    fi

    jq --arg id "$task_id" \
       --arg name "$task_name" \
       --arg status "$initial_status" \
       --argjson deps "$deps_array" \
       '.tasks[$id] = {name: $name, status: $status, depends_on: $deps}' \
       "$DAG_STATE_FILE" > "${DAG_STATE_FILE}.tmp" && mv "${DAG_STATE_FILE}.tmp" "$DAG_STATE_FILE"

    echo "Added: $task_id ($task_name) [deps: ${depends_on:-none}] -> $initial_status"
}

cmd_start() {
    local task_id="$1"

    ensure_state_exists
    [[ -n "$task_id" ]] || error "Task ID required"

    local current_status
    current_status=$(jq -r --arg id "$task_id" '.tasks[$id].status // "unknown"' "$DAG_STATE_FILE")

    [[ "$current_status" == "ready" ]] || error "Task $task_id is not ready (status: $current_status)"

    jq --arg id "$task_id" \
       '.tasks[$id].status = "running" | .tasks[$id].started_at = (now | todate)' \
       "$DAG_STATE_FILE" > "${DAG_STATE_FILE}.tmp" && mv "${DAG_STATE_FILE}.tmp" "$DAG_STATE_FILE"

    echo "Started: $task_id"
}

cmd_complete() {
    local task_id="$1"
    local result="${2:-success}"

    ensure_state_exists
    [[ -n "$task_id" ]] || error "Task ID required"

    local status="completed"
    [[ "$result" == "failed" ]] && status="failed"

    jq --arg id "$task_id" \
       --arg status "$status" \
       '.tasks[$id].status = $status | .tasks[$id].completed_at = (now | todate)' \
       "$DAG_STATE_FILE" > "${DAG_STATE_FILE}.tmp" && mv "${DAG_STATE_FILE}.tmp" "$DAG_STATE_FILE"

    echo "Completed: $task_id ($status)"

    # Update newly ready tasks
    cmd_update_ready
}

cmd_update_ready() {
    ensure_state_exists

    # Find tasks whose dependencies are all completed
    jq '
        .tasks as $all |
        .tasks | to_entries | map(
            if .value.status == "pending" then
                .value.depends_on as $deps |
                if ($deps | all(. as $d | $all[$d].status == "completed")) then
                    .key
                else
                    empty
                end
            else
                empty
            end
        )
    ' "$DAG_STATE_FILE" | jq -r '.[]' | while read -r task_id; do
        [[ -n "$task_id" ]] || continue
        jq --arg id "$task_id" '.tasks[$id].status = "ready"' \
            "$DAG_STATE_FILE" > "${DAG_STATE_FILE}.tmp" && mv "${DAG_STATE_FILE}.tmp" "$DAG_STATE_FILE"
        echo "Now ready: $task_id"
    done
}

cmd_ready() {
    ensure_state_exists

    jq -r '.tasks | to_entries | map(select(.value.status == "ready")) | .[].key' "$DAG_STATE_FILE"
}

cmd_status() {
    ensure_state_exists

    local goal completed total running ready pending failed
    goal=$(jq -r '.goal' "$DAG_STATE_FILE")
    total=$(jq '.tasks | length' "$DAG_STATE_FILE")
    completed=$(jq '[.tasks[] | select(.status == "completed")] | length' "$DAG_STATE_FILE")
    running=$(jq '[.tasks[] | select(.status == "running")] | length' "$DAG_STATE_FILE")
    ready=$(jq '[.tasks[] | select(.status == "ready")] | length' "$DAG_STATE_FILE")
    pending=$(jq '[.tasks[] | select(.status == "pending")] | length' "$DAG_STATE_FILE")
    failed=$(jq '[.tasks[] | select(.status == "failed")] | length' "$DAG_STATE_FILE")

    echo "DAG Status"
    echo "=========="
    echo "Goal: $goal"
    echo ""
    echo "Progress: $completed/$total completed"
    echo "  - Completed: $completed"
    echo "  - Running:   $running"
    echo "  - Ready:     $ready"
    echo "  - Pending:   $pending"
    echo "  - Failed:    $failed"
    echo ""
    echo "Ready to run:"
    cmd_ready | sed 's/^/  - /'
}

cmd_graph() {
    ensure_state_exists

    echo "Task Dependency Graph"
    echo "====================="
    echo ""

    jq -r '
        .tasks | to_entries | sort_by(.key) | .[] |
        "\(.key) [\(.value.status)] - \(.value.name)" +
        if (.value.depends_on | length) > 0 then
            "\n  depends on: " + (.value.depends_on | join(", "))
        else
            ""
        end
    ' "$DAG_STATE_FILE"
}

cmd_json() {
    ensure_state_exists
    cat "$DAG_STATE_FILE"
}

cmd_clean() {
    rm -f "$DAG_STATE_FILE"
    rm -rf "$DAG_OUTPUTS_DIR"
    echo "DAG state cleaned"
}

cmd_is_complete() {
    ensure_state_exists

    local incomplete
    incomplete=$(jq '[.tasks[] | select(.status != "completed" and .status != "failed")] | length' "$DAG_STATE_FILE")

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
        init)      cmd_init "$@" ;;
        add)       cmd_add "$@" ;;
        start)     cmd_start "$@" ;;
        complete)  cmd_complete "$@" ;;
        ready)     cmd_ready ;;
        status)    cmd_status ;;
        graph)     cmd_graph ;;
        json)      cmd_json ;;
        clean)     cmd_clean ;;
        is-complete) cmd_is_complete ;;
        update-ready) cmd_update_ready ;;
        help|--help|-h)
            cat << 'EOF'
DAG Engine - Dependency-aware task orchestration

COMMANDS:
  init "goal"           Initialize a new DAG with a goal
  add ID "name" [deps]  Add task with optional comma-separated dependencies
  start ID              Mark task as running
  complete ID [result]  Mark task completed (result: success|failed)
  ready                 List tasks ready to run
  status                Show overall DAG status
  graph                 Display task graph
  json                  Output raw JSON state
  clean                 Remove DAG state
  is-complete           Check if all tasks are done

EXAMPLES:
  dag-engine.sh init "Build REST API"
  dag-engine.sh add task-1 "Design API schema"
  dag-engine.sh add task-2 "Build models" task-1
  dag-engine.sh add task-3 "Build routes" task-1
  dag-engine.sh add task-4 "Write tests" "task-2,task-3"
  dag-engine.sh ready       # Shows: task-1
  dag-engine.sh start task-1
  dag-engine.sh complete task-1
  dag-engine.sh ready       # Shows: task-2, task-3

EOF
            ;;
        *)
            error "Unknown command: $cmd. Use --help for usage."
            ;;
    esac
}

main "$@"
