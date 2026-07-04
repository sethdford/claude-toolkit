#!/bin/bash
#
# Scheduler - Time-based task scheduling with deadlines
#
# Features:
# - Task deadlines (fail if not completed in time)
# - Delayed start (don't run until after X)
# - Execution timeouts (kill if running too long)
# - Schedule awareness for orchestrator
#
# Schedule file: .claude/schedule.json

set -euo pipefail

SCHEDULE_FILE=".claude/schedule.json"

#######################################
# Helpers
#######################################

error() {
    echo "ERROR: $1" >&2
    exit 1
}

info() {
    echo "[scheduler] $1"
}

now_epoch() {
    date +%s
}

now_iso() {
    date -u +"%Y-%m-%dT%H:%M:%SZ"
}

# Cross-platform: Convert epoch to ISO timestamp
epoch_to_iso() {
    local epoch="$1"
    # Try macOS first, then GNU Linux
    date -u -r "$epoch" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || \
    date -u -d "@$epoch" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || \
    echo "1970-01-01T00:00:00Z"
}

# Cross-platform: Convert ISO to epoch
iso_to_epoch() {
    local iso="$1"
    # Try macOS first, then GNU Linux
    date -j -f "%Y-%m-%dT%H:%M:%SZ" "$iso" +%s 2>/dev/null || \
    date -j -f "%Y-%m-%dT%H:%M:%S" "${iso%Z}" +%s 2>/dev/null || \
    date -d "$iso" +%s 2>/dev/null || \
    echo "0"
}

ensure_schedule() {
    if [[ ! -f "$SCHEDULE_FILE" ]]; then
        mkdir -p .claude
        jq -n '{tasks: {}, config: {default_timeout_seconds: 300}}' > "$SCHEDULE_FILE"
    fi
}

parse_duration() {
    local duration="$1"
    local seconds=0

    # Parse formats like: 30s, 5m, 1h, 1h30m, etc.
    if [[ "$duration" =~ ^([0-9]+)$ ]]; then
        seconds=$duration
    elif [[ "$duration" =~ ^([0-9]+)s$ ]]; then
        seconds=${BASH_REMATCH[1]}
    elif [[ "$duration" =~ ^([0-9]+)m$ ]]; then
        seconds=$((BASH_REMATCH[1] * 60))
    elif [[ "$duration" =~ ^([0-9]+)h$ ]]; then
        seconds=$((BASH_REMATCH[1] * 3600))
    elif [[ "$duration" =~ ^([0-9]+)h([0-9]+)m$ ]]; then
        seconds=$((BASH_REMATCH[1] * 3600 + BASH_REMATCH[2] * 60))
    else
        error "Invalid duration format: $duration (use: 30s, 5m, 1h, 1h30m)"
    fi

    echo "$seconds"
}

#######################################
# Commands
#######################################

cmd_set_deadline() {
    local task_id="$1"
    local deadline="$2"

    ensure_schedule
    [[ -n "$task_id" ]] || error "Task ID required"
    [[ -n "$deadline" ]] || error "Deadline required (duration like '30m' or ISO timestamp)"

    local deadline_epoch deadline_iso

    # Check if it's a duration or timestamp
    if [[ "$deadline" =~ ^[0-9]+[smh] ]] || [[ "$deadline" =~ ^[0-9]+$ ]]; then
        local seconds
        seconds=$(parse_duration "$deadline")
        deadline_epoch=$(($(now_epoch) + seconds))
        deadline_iso=$(epoch_to_iso "$deadline_epoch")
    else
        # Assume ISO timestamp
        deadline_iso="$deadline"
        deadline_epoch=$(iso_to_epoch "$deadline")
    fi

    jq --arg id "$task_id" \
       --arg deadline "$deadline_iso" \
       --argjson epoch "$deadline_epoch" \
       '.tasks[$id] = (.tasks[$id] // {}) | .tasks[$id].deadline = $deadline | .tasks[$id].deadline_epoch = $epoch' \
       "$SCHEDULE_FILE" > "${SCHEDULE_FILE}.tmp" && mv "${SCHEDULE_FILE}.tmp" "$SCHEDULE_FILE"

    info "Deadline set: $task_id must complete by $deadline_iso"
}

cmd_set_timeout() {
    local task_id="$1"
    local timeout="$2"

    ensure_schedule
    [[ -n "$task_id" ]] || error "Task ID required"
    [[ -n "$timeout" ]] || error "Timeout required (duration like '5m')"

    local seconds
    seconds=$(parse_duration "$timeout")

    jq --arg id "$task_id" \
       --argjson timeout "$seconds" \
       '.tasks[$id] = (.tasks[$id] // {}) | .tasks[$id].timeout_seconds = $timeout' \
       "$SCHEDULE_FILE" > "${SCHEDULE_FILE}.tmp" && mv "${SCHEDULE_FILE}.tmp" "$SCHEDULE_FILE"

    info "Timeout set: $task_id will be killed after ${seconds}s"
}

cmd_set_delay() {
    local task_id="$1"
    local delay="$2"

    ensure_schedule
    [[ -n "$task_id" ]] || error "Task ID required"
    [[ -n "$delay" ]] || error "Delay required (duration like '10m')"

    local seconds
    seconds=$(parse_duration "$delay")
    local start_after=$(($(now_epoch) + seconds))
    local start_iso
    start_iso=$(epoch_to_iso "$start_after")

    jq --arg id "$task_id" \
       --arg start "$start_iso" \
       --argjson epoch "$start_after" \
       '.tasks[$id] = (.tasks[$id] // {}) | .tasks[$id].start_after = $start | .tasks[$id].start_after_epoch = $epoch' \
       "$SCHEDULE_FILE" > "${SCHEDULE_FILE}.tmp" && mv "${SCHEDULE_FILE}.tmp" "$SCHEDULE_FILE"

    info "Delay set: $task_id won't start until $start_iso"
}

cmd_mark_started() {
    local task_id="$1"

    ensure_schedule
    [[ -n "$task_id" ]] || error "Task ID required"

    local now
    now=$(now_iso)
    local now_e
    now_e=$(now_epoch)

    jq --arg id "$task_id" \
       --arg started "$now" \
       --argjson epoch "$now_e" \
       '.tasks[$id] = (.tasks[$id] // {}) | .tasks[$id].started_at = $started | .tasks[$id].started_epoch = $epoch' \
       "$SCHEDULE_FILE" > "${SCHEDULE_FILE}.tmp" && mv "${SCHEDULE_FILE}.tmp" "$SCHEDULE_FILE"

    info "Started: $task_id at $now"
}

cmd_mark_completed() {
    local task_id="$1"

    ensure_schedule
    [[ -n "$task_id" ]] || error "Task ID required"

    local now
    now=$(now_iso)

    jq --arg id "$task_id" \
       --arg completed "$now" \
       '.tasks[$id] = (.tasks[$id] // {}) | .tasks[$id].completed_at = $completed' \
       "$SCHEDULE_FILE" > "${SCHEDULE_FILE}.tmp" && mv "${SCHEDULE_FILE}.tmp" "$SCHEDULE_FILE"

    info "Completed: $task_id at $now"
}

cmd_can_start() {
    local task_id="$1"

    ensure_schedule
    [[ -n "$task_id" ]] || error "Task ID required"

    local start_after
    start_after=$(jq -r --arg id "$task_id" '.tasks[$id].start_after_epoch // 0' "$SCHEDULE_FILE")

    local now_e
    now_e=$(now_epoch)

    if [[ $now_e -ge $start_after ]]; then
        echo "yes"
        return 0
    else
        local remaining=$((start_after - now_e))
        echo "no"
        info "Task $task_id cannot start for ${remaining}s" >&2
        return 1
    fi
}

cmd_check_deadline() {
    local task_id="$1"

    ensure_schedule
    [[ -n "$task_id" ]] || error "Task ID required"

    local deadline_epoch
    deadline_epoch=$(jq -r --arg id "$task_id" '.tasks[$id].deadline_epoch // 0' "$SCHEDULE_FILE")

    if [[ "$deadline_epoch" == "0" ]]; then
        echo "no_deadline"
        return 0
    fi

    local now_e
    now_e=$(now_epoch)

    if [[ $now_e -gt $deadline_epoch ]]; then
        local overdue=$((now_e - deadline_epoch))
        echo "overdue"
        info "Task $task_id is ${overdue}s past deadline" >&2
        return 1
    else
        local remaining=$((deadline_epoch - now_e))
        echo "ok"
        info "Task $task_id has ${remaining}s until deadline" >&2
        return 0
    fi
}

cmd_check_timeout() {
    local task_id="$1"

    ensure_schedule
    [[ -n "$task_id" ]] || error "Task ID required"

    local started_epoch timeout
    started_epoch=$(jq -r --arg id "$task_id" '.tasks[$id].started_epoch // 0' "$SCHEDULE_FILE")
    timeout=$(jq -r --arg id "$task_id" '.tasks[$id].timeout_seconds // .config.default_timeout_seconds' "$SCHEDULE_FILE")

    if [[ "$started_epoch" == "0" ]]; then
        echo "not_started"
        return 0
    fi

    local now_e
    now_e=$(now_epoch)
    local elapsed=$((now_e - started_epoch))

    if [[ $elapsed -gt $timeout ]]; then
        echo "timed_out"
        info "Task $task_id has exceeded timeout (${elapsed}s > ${timeout}s)" >&2
        return 1
    else
        local remaining=$((timeout - elapsed))
        echo "ok"
        return 0
    fi
}

cmd_overdue() {
    ensure_schedule

    local now_e
    now_e=$(now_epoch)

    jq -r --argjson now "$now_e" '
        .tasks | to_entries[] |
        select(.value.deadline_epoch != null and .value.deadline_epoch < $now and .value.completed_at == null) |
        .key
    ' "$SCHEDULE_FILE"
}

cmd_ready() {
    ensure_schedule

    local now_e
    now_e=$(now_epoch)

    jq -r --argjson now "$now_e" '
        .tasks | to_entries[] |
        select(
            (.value.start_after_epoch == null or .value.start_after_epoch <= $now) and
            .value.started_at == null
        ) |
        .key
    ' "$SCHEDULE_FILE"
}

cmd_status() {
    ensure_schedule

    local now_e
    now_e=$(now_epoch)

    echo "Scheduler Status"
    echo "================"
    echo "Current time: $(now_iso)"
    echo ""

    jq -r --argjson now "$now_e" '
        .tasks | to_entries | sort_by(.value.deadline_epoch // 9999999999) | .[] |
        "\(.key):" +
        (if .value.started_at then "\n  Started: \(.value.started_at)" else "" end) +
        (if .value.completed_at then "\n  Completed: \(.value.completed_at)" else "" end) +
        (if .value.deadline then
            "\n  Deadline: \(.value.deadline)" +
            (if .value.deadline_epoch < $now and .value.completed_at == null then " [OVERDUE]" else "" end)
        else "" end) +
        (if .value.start_after and .value.started_at == null then
            "\n  Start after: \(.value.start_after)" +
            (if .value.start_after_epoch > $now then " [WAITING]" else " [READY]" end)
        else "" end) +
        (if .value.timeout_seconds then "\n  Timeout: \(.value.timeout_seconds)s" else "" end) +
        "\n"
    ' "$SCHEDULE_FILE"
}

cmd_clean() {
    rm -f "$SCHEDULE_FILE"
    info "Schedule cleaned"
}

#######################################
# Main
#######################################

main() {
    local cmd="${1:-help}"
    shift || true

    case "$cmd" in
        deadline)        cmd_set_deadline "$@" ;;
        timeout)         cmd_set_timeout "$@" ;;
        delay)           cmd_set_delay "$@" ;;
        start|started)   cmd_mark_started "$@" ;;
        complete|done)   cmd_mark_completed "$@" ;;
        can-start)       cmd_can_start "$@" ;;
        check-deadline)  cmd_check_deadline "$@" ;;
        check-timeout)   cmd_check_timeout "$@" ;;
        overdue)         cmd_overdue ;;
        ready)           cmd_ready ;;
        status)          cmd_status ;;
        clean)           cmd_clean ;;
        help|--help|-h)
            cat << 'EOF'
Scheduler - Time-based task scheduling

TIME FORMATS:
  30s     - 30 seconds
  5m      - 5 minutes
  1h      - 1 hour
  1h30m   - 1 hour 30 minutes
  ISO     - 2025-01-17T12:00:00Z

COMMANDS:
  deadline TASK DURATION   Set task deadline (e.g., "30m" or ISO timestamp)
  timeout TASK DURATION    Set execution timeout (kill if exceeded)
  delay TASK DURATION      Don't start task until duration passes
  started TASK             Mark task as started (records time)
  done TASK                Mark task as completed
  can-start TASK           Check if task can start (delay passed?)
  check-deadline TASK      Check if task is past deadline
  check-timeout TASK       Check if running task exceeded timeout
  overdue                  List all overdue tasks
  ready                    List tasks ready to start (delay passed)
  status                   Show full schedule
  clean                    Clear schedule

EXAMPLE:
  # Set up scheduled task
  scheduler deadline task-1 30m
  scheduler timeout task-1 5m
  scheduler delay task-2 10m  # Don't start task-2 for 10 minutes

  # Before starting
  if scheduler can-start task-1; then
      scheduler started task-1
      # Run task...
      scheduler done task-1
  fi

  # Monitor
  scheduler check-deadline task-1
  scheduler check-timeout task-1
  scheduler overdue  # List late tasks

EOF
            ;;
        *)
            error "Unknown command: $cmd. Use --help for usage."
            ;;
    esac
}

main "$@"
