#!/bin/bash
# Simple file-based cross-terminal coordination
# No server required - just shared files

set -euo pipefail

# Source shared utilities
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARED_UTILS="${SCRIPT_DIR}/../../shared/utils.sh"
if [[ -f "$SHARED_UTILS" ]]; then
    source "$SHARED_UTILS"
else
    # Inline essential functions if shared utils not available
    error() { echo "ERROR: $1" >&2; exit "${2:-1}"; }
    info() { echo "[coordinator] $1" >&2; }
fi

COORD_DIR="$HOME/.claude-toolkit/coordination"
mkdir -p "$COORD_DIR"

AGENT_NAME="${CLAUDE_TEAM_AGENT:-$(hostname)-$$}"
TEAM_FILE="$COORD_DIR/team.json"
TASKS_FILE="$COORD_DIR/tasks.json"
MESSAGES_FILE="$COORD_DIR/messages.json"
LOCK_FILE="$COORD_DIR/.lock"

# Atomic JSON update with file locking
# Usage: json_update_safe FILE [JQ_ARGS...] FILTER
# Example: json_update_safe "$FILE" --arg name "foo" '.key = $name'
json_update_safe() {
    local file="$1"
    shift
    local tmp_file="${file}.tmp.$$"

    # Acquire lock
    exec 9>"$LOCK_FILE"
    flock -w 10 9 || { echo '{"error": "Failed to acquire lock"}'; return 1; }

    # Read, modify, write atomically
    # All remaining args are passed to jq
    if jq "$@" "$file" > "$tmp_file" 2>/dev/null; then
        mv "$tmp_file" "$file"
    else
        rm -f "$tmp_file"
        flock -u 9
        return 1
    fi

    # Release lock
    flock -u 9
}

# Initialize files if they don't exist (with locking)
init_files() {
    exec 9>"$LOCK_FILE"
    flock -w 10 9 || return 1

    [ -f "$TEAM_FILE" ] || echo '{"agents":{}}' > "$TEAM_FILE"
    [ -f "$TASKS_FILE" ] || echo '{"tasks":[]}' > "$TASKS_FILE"
    [ -f "$MESSAGES_FILE" ] || echo '{"messages":[]}' > "$MESSAGES_FILE"

    flock -u 9
}

# Register this agent
register() {
    init_files || return 1
    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    local role="${CLAUDE_TEAM_ROLE:-worker}"

    json_update_safe "$TEAM_FILE" \
        --arg name "$AGENT_NAME" --arg role "$role" --arg now "$now" \
        '.agents[$name] = {role: $role, last_seen: $now}' || return 1

    jq -n --arg name "$AGENT_NAME" '{registered: $name}'
}

# List online agents (seen in last 5 min)
status() {
    init_files || return 1

    # Cross-platform date: try macOS first, then GNU
    local cutoff
    if cutoff=$(date -u -v-5M +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null); then
        : # macOS succeeded
    elif cutoff=$(date -u -d "5 minutes ago" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null); then
        : # GNU succeeded
    else
        # Fallback: calculate manually
        local epoch=$(($(date +%s) - 300))
        cutoff=$(date -u -r "$epoch" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u +"%Y-%m-%dT%H:%M:%SZ")
    fi

    jq --arg cutoff "$cutoff" '
        .agents | to_entries |
        [.[] | select(.value.last_seen > $cutoff) | {name: .key, role: .value.role}] |
        {online: ., count: length}
    ' "$TEAM_FILE"
}

# Post a message
broadcast() {
    local message="${1:-}"
    [[ -n "$message" ]] || { echo '{"error": "Message required"}'; return 1; }

    init_files || return 1
    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    json_update_safe "$MESSAGES_FILE" \
        --arg from "$AGENT_NAME" --arg msg "$message" --arg time "$now" \
        '.messages += [{from: $from, message: $msg, time: $time}] | .messages = .messages[-100:]' || return 1

    jq -n '{sent: true}'
}

# Read messages
messages() {
    init_files || return 1
    jq '{messages: .messages[-10:]}' "$MESSAGES_FILE"
}

# Assign a task
assign() {
    local task="${1:-}"
    local to="${2:-}"
    [[ -n "$task" ]] || { echo '{"error": "Task description required"}'; return 1; }
    [[ -n "$to" ]] || { echo '{"error": "Assignee required"}'; return 1; }

    init_files || return 1
    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    local id="task-$(date +%s)-$$"

    json_update_safe "$TASKS_FILE" \
        --arg id "$id" --arg task "$task" --arg to "$to" \
        --arg from "$AGENT_NAME" --arg now "$now" \
        '.tasks += [{id: $id, task: $task, assigned_to: $to, from: $from, status: "open", created: $now}]' || return 1

    jq -n --arg id "$id" --arg to "$to" '{task_id: $id, assigned_to: $to}'
}

# List tasks
tasks() {
    init_files || return 1
    local filter="${1:-all}"

    case "$filter" in
        mine)
            jq --arg name "$AGENT_NAME" '{tasks: [.tasks[] | select(.assigned_to == $name)]}' "$TASKS_FILE"
            ;;
        open)
            jq '{tasks: [.tasks[] | select(.status == "open")]}' "$TASKS_FILE"
            ;;
        *)
            jq '{tasks: .tasks}' "$TASKS_FILE"
            ;;
    esac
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
