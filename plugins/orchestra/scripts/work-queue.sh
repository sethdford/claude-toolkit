#!/bin/bash
#
# Work Queue - Shared task queue with work stealing
#
# Instead of static assignment, agents pull work from a shared queue.
# Fast agents automatically get more work.
#
# Queue file: .claude/work-queue.json
# {
#   "tasks": [
#     {"id": "t1", "name": "Task 1", "priority": 1, "status": "pending", ...},
#     {"id": "t2", "name": "Task 2", "priority": 2, "status": "claimed", "claimed_by": "agent-1", ...}
#   ],
#   "config": {
#     "max_retries": 3,
#     "claim_timeout_seconds": 300
#   }
# }

set -euo pipefail

QUEUE_FILE=".claude/work-queue.json"
LOCK_FILE=".claude/work-queue.lock"

#######################################
# Helpers
#######################################

error() {
    echo "ERROR: $1" >&2
    exit 1
}

info() {
    echo "[work-queue] $1"
}

# Simple file-based locking
acquire_lock() {
    local max_wait=10
    local waited=0
    while [[ -f "$LOCK_FILE" ]] && [[ $waited -lt $max_wait ]]; do
        sleep 0.1
        ((waited++)) || true
    done
    echo $$ > "$LOCK_FILE"
}

release_lock() {
    rm -f "$LOCK_FILE"
}

ensure_queue() {
    [[ -f "$QUEUE_FILE" ]] || error "No work queue. Run 'work-queue init' first."
}

now_epoch() {
    date +%s
}

#######################################
# Commands
#######################################

cmd_init() {
    local max_retries="${1:-3}"
    local claim_timeout="${2:-300}"

    mkdir -p .claude

    if [[ -f "$QUEUE_FILE" ]]; then
        error "Queue already exists. Run 'work-queue clean' first."
    fi

    jq -n \
        --argjson retries "$max_retries" \
        --argjson timeout "$claim_timeout" \
        '{
            tasks: [],
            config: {
                max_retries: $retries,
                claim_timeout_seconds: $timeout
            },
            created_at: (now | todate)
        }' > "$QUEUE_FILE"

    info "Work queue initialized (max_retries=$max_retries, claim_timeout=${claim_timeout}s)"
}

cmd_push() {
    local task_id="$1"
    local task_name="$2"
    local priority="${3:-5}"  # 1=highest, 10=lowest

    ensure_queue
    [[ -n "$task_id" ]] || error "Task ID required"
    [[ -n "$task_name" ]] || error "Task name required"

    acquire_lock
    trap release_lock EXIT

    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    jq --arg id "$task_id" \
       --arg name "$task_name" \
       --argjson priority "$priority" \
       --arg created "$now" \
       '.tasks += [{
            id: $id,
            name: $name,
            priority: $priority,
            status: "pending",
            retries: 0,
            created_at: $created,
            claimed_by: null,
            claimed_at: null
        }]' "$QUEUE_FILE" > "${QUEUE_FILE}.tmp" && mv "${QUEUE_FILE}.tmp" "$QUEUE_FILE"

    info "Pushed: $task_id (priority: $priority)"
}

cmd_claim() {
    local agent_id="${1:-agent-$$}"

    ensure_queue
    acquire_lock
    trap release_lock EXIT

    local now_ts
    now_ts=$(now_epoch)
    local claim_timeout
    claim_timeout=$(jq '.config.claim_timeout_seconds' "$QUEUE_FILE")

    # First, release any stale claims (timed out)
    jq --argjson now "$now_ts" --argjson timeout "$claim_timeout" '
        .tasks |= map(
            if .status == "claimed" and .claimed_at != null then
                if ($now - (.claimed_at | fromdateiso8601)) > $timeout then
                    .status = "pending" | .claimed_by = null | .claimed_at = null
                else
                    .
                end
            else
                .
            end
        )
    ' "$QUEUE_FILE" > "${QUEUE_FILE}.tmp" && mv "${QUEUE_FILE}.tmp" "$QUEUE_FILE"

    # Find highest priority pending task
    local task_id
    task_id=$(jq -r '
        [.tasks[] | select(.status == "pending")]
        | sort_by(.priority)
        | .[0].id // empty
    ' "$QUEUE_FILE")

    if [[ -z "$task_id" ]]; then
        echo ""  # No work available
        return 1
    fi

    # Claim it
    local now_iso
    now_iso=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    jq --arg id "$task_id" \
       --arg agent "$agent_id" \
       --arg claimed "$now_iso" \
       '.tasks |= map(
            if .id == $id then
                .status = "claimed" | .claimed_by = $agent | .claimed_at = $claimed
            else
                .
            end
        )' "$QUEUE_FILE" > "${QUEUE_FILE}.tmp" && mv "${QUEUE_FILE}.tmp" "$QUEUE_FILE"

    # Return the task
    jq -r --arg id "$task_id" '.tasks[] | select(.id == $id) | @json' "$QUEUE_FILE"
}

cmd_complete() {
    local task_id="$1"
    local result="${2:-success}"

    ensure_queue
    [[ -n "$task_id" ]] || error "Task ID required"

    acquire_lock
    trap release_lock EXIT

    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    if [[ "$result" == "success" ]]; then
        jq --arg id "$task_id" --arg completed "$now" \
           '.tasks |= map(
                if .id == $id then
                    .status = "completed" | .completed_at = $completed
                else
                    .
                end
            )' "$QUEUE_FILE" > "${QUEUE_FILE}.tmp" && mv "${QUEUE_FILE}.tmp" "$QUEUE_FILE"
        info "Completed: $task_id"
    else
        # Check if we should retry
        local max_retries retries
        max_retries=$(jq '.config.max_retries' "$QUEUE_FILE")
        retries=$(jq -r --arg id "$task_id" '.tasks[] | select(.id == $id) | .retries' "$QUEUE_FILE")

        if [[ $retries -lt $max_retries ]]; then
            jq --arg id "$task_id" \
               '.tasks |= map(
                    if .id == $id then
                        .status = "pending" | .claimed_by = null | .claimed_at = null | .retries += 1
                    else
                        .
                    end
                )' "$QUEUE_FILE" > "${QUEUE_FILE}.tmp" && mv "${QUEUE_FILE}.tmp" "$QUEUE_FILE"
            info "Failed: $task_id (will retry, attempt $((retries + 1))/$max_retries)"
        else
            jq --arg id "$task_id" --arg failed "$now" \
               '.tasks |= map(
                    if .id == $id then
                        .status = "failed" | .failed_at = $failed
                    else
                        .
                    end
                )' "$QUEUE_FILE" > "${QUEUE_FILE}.tmp" && mv "${QUEUE_FILE}.tmp" "$QUEUE_FILE"
            info "Failed permanently: $task_id (max retries exceeded)"
        fi
    fi
}

cmd_release() {
    local task_id="$1"

    ensure_queue
    [[ -n "$task_id" ]] || error "Task ID required"

    acquire_lock
    trap release_lock EXIT

    jq --arg id "$task_id" \
       '.tasks |= map(
            if .id == $id and .status == "claimed" then
                .status = "pending" | .claimed_by = null | .claimed_at = null
            else
                .
            end
        )' "$QUEUE_FILE" > "${QUEUE_FILE}.tmp" && mv "${QUEUE_FILE}.tmp" "$QUEUE_FILE"

    info "Released: $task_id"
}

cmd_status() {
    ensure_queue

    local total pending claimed completed failed
    total=$(jq '.tasks | length' "$QUEUE_FILE")
    pending=$(jq '[.tasks[] | select(.status == "pending")] | length' "$QUEUE_FILE")
    claimed=$(jq '[.tasks[] | select(.status == "claimed")] | length' "$QUEUE_FILE")
    completed=$(jq '[.tasks[] | select(.status == "completed")] | length' "$QUEUE_FILE")
    failed=$(jq '[.tasks[] | select(.status == "failed")] | length' "$QUEUE_FILE")

    echo "Work Queue Status"
    echo "================="
    echo "Total: $total tasks"
    echo "  Pending:   $pending"
    echo "  Claimed:   $claimed"
    echo "  Completed: $completed"
    echo "  Failed:    $failed"
    echo ""
    echo "Claimed by:"
    jq -r '.tasks[] | select(.status == "claimed") | "  \(.id) -> \(.claimed_by)"' "$QUEUE_FILE"
}

cmd_list() {
    local filter="${1:-all}"

    ensure_queue

    case "$filter" in
        pending)
            jq '[.tasks[] | select(.status == "pending")]' "$QUEUE_FILE"
            ;;
        claimed)
            jq '[.tasks[] | select(.status == "claimed")]' "$QUEUE_FILE"
            ;;
        completed)
            jq '[.tasks[] | select(.status == "completed")]' "$QUEUE_FILE"
            ;;
        failed)
            jq '[.tasks[] | select(.status == "failed")]' "$QUEUE_FILE"
            ;;
        all|*)
            jq '.tasks' "$QUEUE_FILE"
            ;;
    esac
}

cmd_is_empty() {
    ensure_queue

    local pending
    pending=$(jq '[.tasks[] | select(.status == "pending" or .status == "claimed")] | length' "$QUEUE_FILE")

    if [[ "$pending" -eq 0 ]]; then
        echo "true"
        return 0
    else
        echo "false"
        return 1
    fi
}

cmd_clean() {
    rm -f "$QUEUE_FILE" "$LOCK_FILE"
    info "Work queue cleaned"
}

#######################################
# Main
#######################################

main() {
    local cmd="${1:-help}"
    shift || true

    case "$cmd" in
        init)      cmd_init "$@" ;;
        push)      cmd_push "$@" ;;
        claim)     cmd_claim "$@" ;;
        complete)  cmd_complete "$@" ;;
        release)   cmd_release "$@" ;;
        status)    cmd_status ;;
        list)      cmd_list "$@" ;;
        is-empty)  cmd_is_empty ;;
        clean)     cmd_clean ;;
        help|--help|-h)
            cat << 'EOF'
Work Queue - Shared task queue with work stealing

COMMANDS:
  init [max_retries] [timeout]  Initialize queue (default: 3 retries, 300s timeout)
  push ID "name" [priority]     Add task (priority: 1=high, 10=low, default=5)
  claim [agent_id]              Claim next available task (work stealing)
  complete ID [result]          Mark task done (result: success|failed)
  release ID                    Release claimed task back to queue
  status                        Show queue status
  list [filter]                 List tasks (filter: pending|claimed|completed|failed|all)
  is-empty                      Check if queue is done
  clean                         Remove queue

WORK STEALING PATTERN:
  # Worker loop
  while true; do
      task=$(work-queue claim worker-$$)
      if [[ -z "$task" ]]; then
          break  # No more work
      fi
      # Execute task...
      work-queue complete "$task_id" success
  done

FEATURES:
  - Priority ordering (lower number = higher priority)
  - Automatic retry on failure (up to max_retries)
  - Claim timeout (stale claims released automatically)
  - File-based locking for concurrent access

EOF
            ;;
        *)
            error "Unknown command: $cmd. Use --help for usage."
            ;;
    esac
}

main "$@"
