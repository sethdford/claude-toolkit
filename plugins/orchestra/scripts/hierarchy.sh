#!/bin/bash
#
# Hierarchy - Nested orchestration support
#
# Allows orchestrators to spawn sub-orchestrators for sub-problems.
# Each sub-orchestrator gets its own isolated state directory.
#
# Hierarchy structure:
# .claude/
#   hierarchy.json          # Root hierarchy tracking
#   orchestra-state.json    # Root orchestrator state
#   sub/
#     auth/                 # Sub-orchestrator for auth
#       orchestra-state.json
#       dag-state.json
#       outputs/
#     payments/             # Sub-orchestrator for payments
#       ...

set -euo pipefail

HIERARCHY_FILE=".claude/hierarchy.json"
SUB_DIR=".claude/sub"

#######################################
# Helpers
#######################################

error() {
    echo "ERROR: $1" >&2
    exit 1
}

info() {
    echo "[hierarchy] $1"
}

ensure_hierarchy() {
    if [[ ! -f "$HIERARCHY_FILE" ]]; then
        mkdir -p .claude
        jq -n '{
            root: {
                id: "root",
                goal: null,
                status: "active",
                created_at: (now | todate)
            },
            children: {}
        }' > "$HIERARCHY_FILE"
    fi
}

#######################################
# Commands
#######################################

cmd_create() {
    local sub_id="$1"
    local goal="$2"
    local parent="${3:-root}"

    ensure_hierarchy
    [[ -n "$sub_id" ]] || error "Sub-orchestrator ID required"
    [[ -n "$goal" ]] || error "Goal required"

    # Validate ID (alphanumeric and hyphens only)
    [[ "$sub_id" =~ ^[a-zA-Z0-9_-]+$ ]] || error "Invalid ID: use only alphanumeric, underscore, hyphen"

    # Check not exists
    local exists
    exists=$(jq -r --arg id "$sub_id" '.children[$id] // empty' "$HIERARCHY_FILE")
    [[ -z "$exists" ]] || error "Sub-orchestrator already exists: $sub_id"

    # Create directory
    local sub_path="$SUB_DIR/$sub_id"
    mkdir -p "$sub_path"

    # Register in hierarchy
    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    jq --arg id "$sub_id" \
       --arg goal "$goal" \
       --arg parent "$parent" \
       --arg path "$sub_path" \
       --arg created "$now" \
       '.children[$id] = {
            id: $id,
            goal: $goal,
            parent: $parent,
            path: $path,
            status: "pending",
            created_at: $created,
            started_at: null,
            completed_at: null,
            result: null
        }' "$HIERARCHY_FILE" > "${HIERARCHY_FILE}.tmp" && mv "${HIERARCHY_FILE}.tmp" "$HIERARCHY_FILE"

    # Initialize sub-orchestrator state
    local sub_state="$sub_path/orchestra-state.json"
    jq -n \
        --arg goal "$goal" \
        --arg parent "$parent" \
        --arg created "$now" \
        '{
            goal: $goal,
            mode: "full",
            parent: $parent,
            started_at: $created,
            features: {dag: true, wave: true, team: false, signals: true},
            wave_iteration: 0,
            tasks: {}
        }' > "$sub_state"

    info "Created sub-orchestrator: $sub_id"
    info "  Goal: $goal"
    info "  Path: $sub_path"
    info "  Parent: $parent"

    echo "$sub_path"
}

cmd_start() {
    local sub_id="$1"

    ensure_hierarchy
    [[ -n "$sub_id" ]] || error "Sub-orchestrator ID required"

    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    jq --arg id "$sub_id" --arg started "$now" \
       '.children[$id].status = "active" | .children[$id].started_at = $started' \
       "$HIERARCHY_FILE" > "${HIERARCHY_FILE}.tmp" && mv "${HIERARCHY_FILE}.tmp" "$HIERARCHY_FILE"

    info "Started: $sub_id"
}

cmd_complete() {
    local sub_id="$1"
    local result="${2:-success}"

    ensure_hierarchy
    [[ -n "$sub_id" ]] || error "Sub-orchestrator ID required"

    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    local status="completed"
    [[ "$result" == "failed" ]] && status="failed"

    jq --arg id "$sub_id" \
       --arg status "$status" \
       --arg result "$result" \
       --arg completed "$now" \
       '.children[$id].status = $status | .children[$id].result = $result | .children[$id].completed_at = $completed' \
       "$HIERARCHY_FILE" > "${HIERARCHY_FILE}.tmp" && mv "${HIERARCHY_FILE}.tmp" "$HIERARCHY_FILE"

    info "Completed: $sub_id ($result)"
}

cmd_get_path() {
    local sub_id="$1"

    ensure_hierarchy
    [[ -n "$sub_id" ]] || error "Sub-orchestrator ID required"

    jq -r --arg id "$sub_id" '.children[$id].path // empty' "$HIERARCHY_FILE"
}

cmd_list() {
    local filter="${1:-all}"

    ensure_hierarchy

    case "$filter" in
        active)
            jq -r '[.children | to_entries[] | select(.value.status == "active") | .key] | .[]' "$HIERARCHY_FILE"
            ;;
        pending)
            jq -r '[.children | to_entries[] | select(.value.status == "pending") | .key] | .[]' "$HIERARCHY_FILE"
            ;;
        completed)
            jq -r '[.children | to_entries[] | select(.value.status == "completed") | .key] | .[]' "$HIERARCHY_FILE"
            ;;
        failed)
            jq -r '[.children | to_entries[] | select(.value.status == "failed") | .key] | .[]' "$HIERARCHY_FILE"
            ;;
        all|*)
            jq -r '[.children | keys[]] | .[]' "$HIERARCHY_FILE"
            ;;
    esac
}

cmd_status() {
    ensure_hierarchy

    echo "Orchestration Hierarchy"
    echo "======================="
    echo ""

    # Root info
    local root_goal
    root_goal=$(jq -r '.root.goal // "Not set"' "$HIERARCHY_FILE")
    echo "Root: $root_goal"
    echo ""

    # Children
    local child_count
    child_count=$(jq '.children | length' "$HIERARCHY_FILE")

    if [[ "$child_count" -eq 0 ]]; then
        echo "No sub-orchestrators"
        return 0
    fi

    echo "Sub-orchestrators:"
    jq -r '
        .children | to_entries | sort_by(.value.created_at) | .[] |
        "  [\(.value.status | ascii_upcase | .[0:4])] \(.key)"
        + "\n    Goal: \(.value.goal)"
        + "\n    Path: \(.value.path)"
        + (if .value.result then "\n    Result: \(.value.result)" else "" end)
    ' "$HIERARCHY_FILE"
}

cmd_tree() {
    ensure_hierarchy

    echo "Hierarchy Tree"
    echo "=============="
    echo ""
    echo "root"

    jq -r '
        .children | to_entries | sort_by(.value.created_at) | .[] |
        "├── \(.key) [\(.value.status)]"
        + "\n│   └── \(.value.goal)"
    ' "$HIERARCHY_FILE"
}

cmd_aggregate() {
    ensure_hierarchy

    local total completed failed active pending
    total=$(jq '.children | length' "$HIERARCHY_FILE")
    completed=$(jq '[.children[] | select(.status == "completed")] | length' "$HIERARCHY_FILE")
    failed=$(jq '[.children[] | select(.status == "failed")] | length' "$HIERARCHY_FILE")
    active=$(jq '[.children[] | select(.status == "active")] | length' "$HIERARCHY_FILE")
    pending=$(jq '[.children[] | select(.status == "pending")] | length' "$HIERARCHY_FILE")

    jq -n \
        --argjson total "$total" \
        --argjson completed "$completed" \
        --argjson failed "$failed" \
        --argjson active "$active" \
        --argjson pending "$pending" \
        '{
            total: $total,
            completed: $completed,
            failed: $failed,
            active: $active,
            pending: $pending,
            all_done: ($pending == 0 and $active == 0),
            success_rate: (if $total > 0 then ($completed / $total * 100 | floor) else 0 end)
        }'
}

cmd_is_complete() {
    ensure_hierarchy

    local incomplete
    incomplete=$(jq '[.children[] | select(.status == "pending" or .status == "active")] | length' "$HIERARCHY_FILE")

    if [[ "$incomplete" -eq 0 ]]; then
        echo "true"
        return 0
    else
        echo "false"
        return 1
    fi
}

cmd_run_in() {
    local sub_id="$1"
    shift
    local command="$*"

    ensure_hierarchy
    [[ -n "$sub_id" ]] || error "Sub-orchestrator ID required"
    [[ -n "$command" ]] || error "Command required"

    local sub_path
    sub_path=$(cmd_get_path "$sub_id")
    [[ -n "$sub_path" ]] || error "Sub-orchestrator not found: $sub_id"

    # Run command in sub context
    (cd "$sub_path" && eval "$command")
}

cmd_clean() {
    local sub_id="${1:-}"

    ensure_hierarchy

    if [[ -n "$sub_id" ]]; then
        local sub_path
        sub_path=$(cmd_get_path "$sub_id")
        if [[ -n "$sub_path" ]] && [[ -d "$sub_path" ]]; then
            rm -rf "$sub_path"
        fi
        jq --arg id "$sub_id" 'del(.children[$id])' "$HIERARCHY_FILE" > "${HIERARCHY_FILE}.tmp" && mv "${HIERARCHY_FILE}.tmp" "$HIERARCHY_FILE"
        info "Cleaned sub-orchestrator: $sub_id"
    else
        rm -rf "$SUB_DIR" "$HIERARCHY_FILE"
        info "Cleaned entire hierarchy"
    fi
}

#######################################
# Main
#######################################

main() {
    local cmd="${1:-help}"
    shift || true

    case "$cmd" in
        create)       cmd_create "$@" ;;
        start)        cmd_start "$@" ;;
        complete)     cmd_complete "$@" ;;
        get-path)     cmd_get_path "$@" ;;
        list)         cmd_list "$@" ;;
        status)       cmd_status ;;
        tree)         cmd_tree ;;
        aggregate)    cmd_aggregate ;;
        is-complete)  cmd_is_complete ;;
        run-in)       cmd_run_in "$@" ;;
        clean)        cmd_clean "$@" ;;
        help|--help|-h)
            cat << 'EOF'
Hierarchy - Nested orchestration support

COMMANDS:
  create ID "goal" [parent]   Create sub-orchestrator
  start ID                    Mark sub-orchestrator as active
  complete ID [result]        Mark sub-orchestrator done (success|failed)
  get-path ID                 Get sub-orchestrator directory path
  list [filter]               List sub-orchestrators (filter: active|pending|completed|failed|all)
  status                      Show hierarchy status
  tree                        Display hierarchy tree
  aggregate                   Get aggregate statistics
  is-complete                 Check if all sub-orchestrators done
  run-in ID "command"         Run command in sub-orchestrator context
  clean [ID]                  Clean sub-orchestrator or entire hierarchy

HIERARCHICAL PATTERN:
  # Root orchestrator breaks problem into sub-problems
  hierarchy create auth "Implement authentication"
  hierarchy create payments "Implement payments"
  hierarchy create ui "Build user interface"

  # Each sub-orchestrator works independently
  hierarchy start auth
  Task(...spawn agent for auth sub-orchestrator...)

  # When sub-orchestrator completes
  hierarchy complete auth success

  # Aggregate results
  hierarchy aggregate
  hierarchy is-complete

SUB-ORCHESTRATOR ISOLATION:
  Each sub-orchestrator gets its own directory:
  .claude/sub/auth/
    orchestra-state.json
    dag-state.json
    wave-outputs/
    signals/

  Use run-in to execute commands in sub context:
  hierarchy run-in auth "orchestra status"

EOF
            ;;
        *)
            error "Unknown command: $cmd. Use --help for usage."
            ;;
    esac
}

main "$@"
