#!/bin/bash
#
# Signal System - Inter-agent communication for wave orchestration
#
# Signals are stored in .claude/signals/ as individual files.
# This enables communication between agents running in the same wave.
#
# Signal file format: .claude/signals/<channel>/<timestamp>-<sender>.json
# {
#   "sender": "agent-name",
#   "channel": "progress|discovery|claim|custom",
#   "timestamp": "2025-01-17T...",
#   "data": { ... }
# }

set -euo pipefail

SIGNALS_DIR=".claude/signals"

#######################################
# Helpers
#######################################

error() {
    echo "ERROR: $1" >&2
    exit 1
}

ensure_dirs() {
    mkdir -p "$SIGNALS_DIR"
}

get_timestamp() {
    # %N (nanoseconds) not available on macOS - use seconds + random suffix for uniqueness
    if date -u +"%Y%m%d%H%M%S%3N" 2>/dev/null | grep -qv 'N$'; then
        date -u +"%Y%m%d%H%M%S%3N"
    else
        # Fallback for macOS: use seconds + random
        echo "$(date -u +%Y%m%d%H%M%S)$(head -c 3 /dev/urandom | xxd -p | head -c 6)"
    fi
}

get_iso_timestamp() {
    date -u +"%Y-%m-%dT%H:%M:%SZ"
}

#######################################
# Commands
#######################################

# Send a signal to a channel
cmd_send() {
    local channel="$1"
    local data="$2"
    local sender="${SIGNAL_SENDER:-agent-$$}"

    [[ -n "$channel" ]] || error "Channel required"
    [[ -n "$data" ]] || error "Data required (JSON object)"

    ensure_dirs
    mkdir -p "$SIGNALS_DIR/$channel"

    local timestamp
    timestamp=$(get_timestamp)
    local iso_ts
    iso_ts=$(get_iso_timestamp)
    local signal_file="$SIGNALS_DIR/$channel/${timestamp}-${sender}.json"

    # Validate data is valid JSON
    echo "$data" | jq . >/dev/null 2>&1 || error "Data must be valid JSON"

    # Create signal with metadata
    jq -n \
        --arg sender "$sender" \
        --arg channel "$channel" \
        --arg ts "$iso_ts" \
        --argjson data "$data" \
        '{sender: $sender, channel: $channel, timestamp: $ts, data: $data}' \
        > "$signal_file"

    echo "Signal sent to $channel: $signal_file"
}

# Read signals from a channel
cmd_read() {
    local channel="$1"
    local since="${2:-}"
    local limit="${3:-50}"

    [[ -n "$channel" ]] || error "Channel required"

    ensure_dirs
    local channel_dir="$SIGNALS_DIR/$channel"

    if [[ ! -d "$channel_dir" ]]; then
        echo "[]"
        return 0
    fi

    local files
    if [[ -n "$since" ]]; then
        # Filter by timestamp prefix
        files=$(find "$channel_dir" -name "*.json" -newer "$since" 2>/dev/null | sort | tail -n "$limit")
    else
        files=$(find "$channel_dir" -name "*.json" 2>/dev/null | sort | tail -n "$limit")
    fi

    if [[ -z "$files" ]]; then
        echo "[]"
        return 0
    fi

    # Combine all signals into array
    echo "$files" | xargs cat 2>/dev/null | jq -s '.'
}

# Watch for new signals (blocking)
cmd_watch() {
    local channel="$1"
    local timeout="${2:-30}"

    [[ -n "$channel" ]] || error "Channel required"

    ensure_dirs
    mkdir -p "$SIGNALS_DIR/$channel"

    local channel_dir="$SIGNALS_DIR/$channel"
    local start_count
    start_count=$(find "$channel_dir" -name "*.json" 2>/dev/null | wc -l)

    local elapsed=0
    while [[ $elapsed -lt $timeout ]]; do
        local current_count
        current_count=$(find "$channel_dir" -name "*.json" 2>/dev/null | wc -l)

        if [[ $current_count -gt $start_count ]]; then
            # New signal(s) arrived
            find "$channel_dir" -name "*.json" 2>/dev/null | sort | tail -n $((current_count - start_count)) | xargs cat | jq -s '.'
            return 0
        fi

        sleep 1
        ((elapsed++))
    done

    echo "[]"  # Timeout, no new signals
}

# List all channels
cmd_channels() {
    ensure_dirs

    if [[ ! -d "$SIGNALS_DIR" ]]; then
        echo "[]"
        return 0
    fi

    find "$SIGNALS_DIR" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; 2>/dev/null | jq -R . | jq -s '.'
}

# Clear signals (optionally by channel)
cmd_clear() {
    local channel="${1:-}"

    if [[ -n "$channel" ]]; then
        rm -rf "$SIGNALS_DIR/$channel"
        echo "Cleared channel: $channel"
    else
        rm -rf "$SIGNALS_DIR"
        mkdir -p "$SIGNALS_DIR"
        echo "Cleared all signals"
    fi
}

# Get signal stats
cmd_stats() {
    ensure_dirs

    local total=0
    local channels=()

    for dir in "$SIGNALS_DIR"/*/; do
        [[ -d "$dir" ]] || continue
        local name
        name=$(basename "$dir")
        local count
        count=$(find "$dir" -name "*.json" 2>/dev/null | wc -l | tr -d ' ')
        channels+=("{\"channel\":\"$name\",\"count\":$count}")
        total=$((total + count))
    done

    local channels_json="[]"
    if [[ ${#channels[@]} -gt 0 ]]; then
        channels_json=$(printf '%s\n' "${channels[@]}" | jq -s '.')
    fi

    jq -n --argjson total "$total" --argjson channels "$channels_json" \
        '{total_signals: $total, channels: $channels}'
}

#######################################
# Convenience signals
#######################################

# Send a progress update
cmd_progress() {
    local task="$1"
    local percent="$2"
    local message="${3:-}"

    [[ -n "$task" ]] || error "Task name required"
    [[ -n "$percent" ]] || error "Percent required (0-100)"

    local data
    data=$(jq -n \
        --arg task "$task" \
        --argjson percent "$percent" \
        --arg msg "$message" \
        '{task: $task, percent: $percent, message: $msg}')

    cmd_send "progress" "$data"
}

# Send a discovery (found something useful)
cmd_discovery() {
    local topic="$1"
    local content="$2"

    [[ -n "$topic" ]] || error "Topic required"
    [[ -n "$content" ]] || error "Content required"

    local data
    data=$(jq -n \
        --arg topic "$topic" \
        --arg content "$content" \
        '{topic: $topic, content: $content}')

    cmd_send "discovery" "$data"
}

# Claim a resource (file, etc)
cmd_claim() {
    local resource="$1"

    [[ -n "$resource" ]] || error "Resource path required"

    local sender="${SIGNAL_SENDER:-agent-$$}"
    local data
    data=$(jq -n \
        --arg resource "$resource" \
        --arg agent "$sender" \
        '{resource: $resource, claimed_by: $agent}')

    cmd_send "claims" "$data"
    echo "Claimed: $resource"
}

# Check if a resource is claimed
cmd_is_claimed() {
    local resource="$1"

    [[ -n "$resource" ]] || error "Resource path required"

    local claims
    claims=$(cmd_read "claims")

    local claimer
    claimer=$(echo "$claims" | jq -r --arg r "$resource" \
        '[.[] | select(.data.resource == $r)] | last | .data.claimed_by // empty')

    if [[ -n "$claimer" ]]; then
        echo "$claimer"
        return 0
    else
        echo ""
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
        send)       cmd_send "$@" ;;
        read)       cmd_read "$@" ;;
        watch)      cmd_watch "$@" ;;
        channels)   cmd_channels ;;
        clear)      cmd_clear "$@" ;;
        stats)      cmd_stats ;;
        progress)   cmd_progress "$@" ;;
        discovery)  cmd_discovery "$@" ;;
        claim)      cmd_claim "$@" ;;
        is-claimed) cmd_is_claimed "$@" ;;
        help|--help|-h)
            cat << 'EOF'
Signal System - Inter-agent communication

BASIC COMMANDS:
  send <channel> <json>   Send signal to channel
  read <channel> [since]  Read signals from channel
  watch <channel> [timeout]  Wait for new signals (blocking)
  channels                List all channels
  clear [channel]         Clear signals
  stats                   Get signal statistics

CONVENIENCE COMMANDS:
  progress <task> <percent> [message]  Send progress update
  discovery <topic> <content>          Share a discovery
  claim <resource>                     Claim a resource
  is-claimed <resource>                Check if resource is claimed

ENVIRONMENT:
  SIGNAL_SENDER   Set the sender name (default: agent-$$)

EXAMPLES:
  # Basic signaling
  signal.sh send mychannel '{"key": "value"}'
  signal.sh read mychannel

  # Progress tracking
  SIGNAL_SENDER=worker-1 signal.sh progress "build-api" 50 "Routes done"

  # Discovery sharing
  signal.sh discovery "auth-location" "Auth code is in /src/auth/"

  # Resource claiming
  signal.sh claim "src/config.ts"
  signal.sh is-claimed "src/config.ts"

EOF
            ;;
        *)
            error "Unknown command: $cmd. Use --help for usage."
            ;;
    esac
}

main "$@"
