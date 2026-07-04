#!/bin/bash
#
# Approval Gates - Human-in-the-loop checkpoints
#
# Gates block execution until a human approves.
# Use for critical phases like deployment, data migration, etc.
#
# Gates file: .claude/approval-gates.json
# {
#   "gates": {
#     "deploy": {"status": "pending", "required_for": ["task-deploy"], ...},
#     "migrate": {"status": "approved", "approved_by": "user", "approved_at": "..."}
#   }
# }

set -euo pipefail

GATES_FILE=".claude/approval-gates.json"

#######################################
# Helpers
#######################################

error() {
    echo "ERROR: $1" >&2
    exit 1
}

info() {
    echo "[approval-gates] $1"
}

ensure_gates() {
    if [[ ! -f "$GATES_FILE" ]]; then
        mkdir -p .claude
        echo '{"gates": {}}' > "$GATES_FILE"
    fi
}

#######################################
# Commands
#######################################

cmd_create() {
    local gate_name="$1"
    local description="${2:-Approval required}"
    local required_for="${3:-}"

    ensure_gates
    [[ -n "$gate_name" ]] || error "Gate name required"

    local required_array="[]"
    if [[ -n "$required_for" ]]; then
        required_array=$(echo "$required_for" | jq -R 'split(",") | map(gsub("^\\s+|\\s+$"; ""))')
    fi

    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    jq --arg name "$gate_name" \
       --arg desc "$description" \
       --argjson required "$required_array" \
       --arg created "$now" \
       '.gates[$name] = {
            status: "pending",
            description: $desc,
            required_for: $required,
            created_at: $created,
            approved_by: null,
            approved_at: null,
            rejected_by: null,
            rejected_at: null,
            rejection_reason: null
        }' "$GATES_FILE" > "${GATES_FILE}.tmp" && mv "${GATES_FILE}.tmp" "$GATES_FILE"

    info "Gate created: $gate_name"
    info "  Description: $description"
    [[ -n "$required_for" ]] && info "  Required for: $required_for"

    # Also notify user
    echo ""
    echo "┌────────────────────────────────────────────────────────┐"
    echo "│  APPROVAL GATE: $gate_name"
    echo "│  $description"
    echo "│"
    echo "│  To approve: bash scripts/approval-gates.sh approve $gate_name"
    echo "│  To reject:  bash scripts/approval-gates.sh reject $gate_name \"reason\""
    echo "└────────────────────────────────────────────────────────┘"
}

cmd_approve() {
    local gate_name="$1"
    local approver="${2:-user}"

    ensure_gates
    [[ -n "$gate_name" ]] || error "Gate name required"

    local status
    status=$(jq -r --arg name "$gate_name" '.gates[$name].status // "not_found"' "$GATES_FILE")

    [[ "$status" != "not_found" ]] || error "Gate not found: $gate_name"
    [[ "$status" == "pending" ]] || error "Gate already processed: $gate_name (status: $status)"

    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    jq --arg name "$gate_name" \
       --arg approver "$approver" \
       --arg approved "$now" \
       '.gates[$name].status = "approved" |
        .gates[$name].approved_by = $approver |
        .gates[$name].approved_at = $approved' \
        "$GATES_FILE" > "${GATES_FILE}.tmp" && mv "${GATES_FILE}.tmp" "$GATES_FILE"

    info "Gate APPROVED: $gate_name (by $approver)"
}

cmd_reject() {
    local gate_name="$1"
    local reason="${2:-No reason provided}"
    local rejector="${3:-user}"

    ensure_gates
    [[ -n "$gate_name" ]] || error "Gate name required"

    local status
    status=$(jq -r --arg name "$gate_name" '.gates[$name].status // "not_found"' "$GATES_FILE")

    [[ "$status" != "not_found" ]] || error "Gate not found: $gate_name"
    [[ "$status" == "pending" ]] || error "Gate already processed: $gate_name (status: $status)"

    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    jq --arg name "$gate_name" \
       --arg rejector "$rejector" \
       --arg rejected "$now" \
       --arg reason "$reason" \
       '.gates[$name].status = "rejected" |
        .gates[$name].rejected_by = $rejector |
        .gates[$name].rejected_at = $rejected |
        .gates[$name].rejection_reason = $reason' \
        "$GATES_FILE" > "${GATES_FILE}.tmp" && mv "${GATES_FILE}.tmp" "$GATES_FILE"

    info "Gate REJECTED: $gate_name"
    info "  Reason: $reason"
}

cmd_check() {
    local gate_name="$1"

    ensure_gates
    [[ -n "$gate_name" ]] || error "Gate name required"

    local status
    status=$(jq -r --arg name "$gate_name" '.gates[$name].status // "not_found"' "$GATES_FILE")

    echo "$status"

    case "$status" in
        approved)
            return 0
            ;;
        pending)
            return 1
            ;;
        rejected)
            return 2
            ;;
        not_found)
            return 3
            ;;
    esac
}

cmd_wait() {
    local gate_name="$1"
    local timeout="${2:-3600}"  # Default 1 hour
    local poll_interval="${3:-5}"

    ensure_gates
    [[ -n "$gate_name" ]] || error "Gate name required"

    local status
    status=$(jq -r --arg name "$gate_name" '.gates[$name].status // "not_found"' "$GATES_FILE")

    [[ "$status" != "not_found" ]] || error "Gate not found: $gate_name"

    if [[ "$status" == "approved" ]]; then
        info "Gate already approved: $gate_name"
        return 0
    fi

    if [[ "$status" == "rejected" ]]; then
        info "Gate already rejected: $gate_name"
        return 2
    fi

    info "Waiting for approval: $gate_name (timeout: ${timeout}s)"

    local elapsed=0
    while [[ $elapsed -lt $timeout ]]; do
        status=$(jq -r --arg name "$gate_name" '.gates[$name].status' "$GATES_FILE")

        if [[ "$status" == "approved" ]]; then
            info "Gate approved: $gate_name"
            return 0
        fi

        if [[ "$status" == "rejected" ]]; then
            local reason
            reason=$(jq -r --arg name "$gate_name" '.gates[$name].rejection_reason' "$GATES_FILE")
            info "Gate rejected: $gate_name"
            info "  Reason: $reason"
            return 2
        fi

        sleep "$poll_interval"
        elapsed=$((elapsed + poll_interval))
    done

    info "Timeout waiting for gate: $gate_name"
    return 1
}

cmd_can_proceed() {
    local task_id="$1"

    ensure_gates
    [[ -n "$task_id" ]] || error "Task ID required"

    # Check if any pending gate blocks this task
    local blocking_gates
    blocking_gates=$(jq -r --arg task "$task_id" '
        [.gates | to_entries[] |
         select(.value.status == "pending" and (.value.required_for | index($task) != null)) |
         .key] | .[]
    ' "$GATES_FILE")

    if [[ -n "$blocking_gates" ]]; then
        echo "blocked"
        echo "Blocked by gates: $blocking_gates" >&2
        return 1
    fi

    # Check for rejected gates
    local rejected_gates
    rejected_gates=$(jq -r --arg task "$task_id" '
        [.gates | to_entries[] |
         select(.value.status == "rejected" and (.value.required_for | index($task) != null)) |
         .key] | .[]
    ' "$GATES_FILE")

    if [[ -n "$rejected_gates" ]]; then
        echo "rejected"
        echo "Rejected gates: $rejected_gates" >&2
        return 2
    fi

    echo "approved"
    return 0
}

cmd_status() {
    ensure_gates

    echo "Approval Gates Status"
    echo "====================="
    echo ""

    jq -r '.gates | to_entries[] |
        "[\(.value.status | ascii_upcase)] \(.key)"
        + "\n  Description: \(.value.description)"
        + (if .value.required_for | length > 0 then "\n  Required for: \(.value.required_for | join(", "))" else "" end)
        + (if .value.status == "approved" then "\n  Approved by: \(.value.approved_by) at \(.value.approved_at)" else "" end)
        + (if .value.status == "rejected" then "\n  Rejected by: \(.value.rejected_by) - \(.value.rejection_reason)" else "" end)
        + "\n"
    ' "$GATES_FILE"
}

cmd_pending() {
    ensure_gates

    jq -r '[.gates | to_entries[] | select(.value.status == "pending") | .key] | .[]' "$GATES_FILE"
}

cmd_clean() {
    rm -f "$GATES_FILE"
    info "Approval gates cleaned"
}

#######################################
# Main
#######################################

main() {
    local cmd="${1:-help}"
    shift || true

    case "$cmd" in
        create)       cmd_create "$@" ;;
        approve)      cmd_approve "$@" ;;
        reject)       cmd_reject "$@" ;;
        check)        cmd_check "$@" ;;
        wait)         cmd_wait "$@" ;;
        can-proceed)  cmd_can_proceed "$@" ;;
        status)       cmd_status ;;
        pending)      cmd_pending ;;
        clean)        cmd_clean ;;
        help|--help|-h)
            cat << 'EOF'
Approval Gates - Human-in-the-loop checkpoints

COMMANDS:
  create NAME [desc] [tasks]   Create gate (tasks: comma-separated task IDs)
  approve NAME [approver]      Approve gate
  reject NAME [reason] [user]  Reject gate
  check NAME                   Check gate status (returns: approved|pending|rejected)
  wait NAME [timeout] [poll]   Wait for approval (default: 3600s timeout, 5s poll)
  can-proceed TASK_ID          Check if task can proceed (not blocked by gates)
  status                       Show all gates
  pending                      List pending gates
  clean                        Remove all gates

WORKFLOW EXAMPLE:
  # Create gates for critical phases
  approval-gates create deploy "Deploy to production?" "task-deploy"
  approval-gates create migrate "Run database migration?" "task-migrate"

  # Before executing task
  if approval-gates can-proceed task-deploy; then
      # Execute task
  else
      # Wait for approval
      approval-gates wait deploy 3600
  fi

  # User approves
  approval-gates approve deploy "admin"

GATE STATES:
  pending  - Waiting for human decision
  approved - Human approved, task can proceed
  rejected - Human rejected, task should not proceed

EOF
            ;;
        *)
            error "Unknown command: $cmd. Use --help for usage."
            ;;
    esac
}

main "$@"
