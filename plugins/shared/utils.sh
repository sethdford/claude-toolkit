#!/bin/bash
#
# Shared Utilities for Claude Toolkit Plugins
#
# Source this file in your scripts:
#   source "${CLAUDE_PLUGIN_ROOT}/../shared/utils.sh"
#
# Or use absolute path:
#   SHARED_DIR="$(dirname "$(dirname "$0")")/shared"
#   source "$SHARED_DIR/utils.sh"

#######################################
# Error Handling
#######################################

# Print error message and exit
# Usage: error "Something went wrong"
error() {
    echo "ERROR: $1" >&2
    exit "${2:-1}"
}

# Print info message
# Usage: info "Processing..."
info() {
    local prefix="${TOOLKIT_LOG_PREFIX:-toolkit}"
    echo "[$prefix] $1" >&2
}

# Print warning message
# Usage: warn "This might be a problem"
warn() {
    local prefix="${TOOLKIT_LOG_PREFIX:-toolkit}"
    echo "[$prefix] WARNING: $1" >&2
}

# Print debug message (only if TOOLKIT_DEBUG is set)
# Usage: debug "Variable x = $x"
debug() {
    [[ -n "${TOOLKIT_DEBUG:-}" ]] && echo "[DEBUG] $1" >&2
}

#######################################
# Input Validation
#######################################

# Validate that a value is not empty
# Usage: validate_required "value" "Field name"
validate_required() {
    local value="$1"
    local name="${2:-Value}"
    [[ -n "$value" ]] || error "$name is required"
}

# Validate that a value doesn't exceed max length
# Usage: validate_max_length "value" 255 "Field name"
validate_max_length() {
    local value="$1"
    local max_len="$2"
    local name="${3:-Value}"
    [[ ${#value} -le $max_len ]] || error "$name exceeds maximum length of $max_len characters"
}

# Validate that a value matches a pattern
# Usage: validate_pattern "value" "^[a-z]+$" "Field name"
validate_pattern() {
    local value="$1"
    local pattern="$2"
    local name="${3:-Value}"
    [[ "$value" =~ $pattern ]] || error "$name has invalid format"
}

# Validate alphanumeric with hyphens/underscores
# Usage: validate_identifier "my-id"
validate_identifier() {
    local value="$1"
    local name="${2:-Identifier}"
    validate_pattern "$value" "^[a-zA-Z0-9_-]+$" "$name"
}

#######################################
# SQL Escaping (for SQLite)
#######################################

# Escape a value for safe SQL insertion
# Handles single quotes and special characters
# Usage: escaped=$(sql_escape "$user_input")
sql_escape() {
    local value="$1"
    # Replace single quotes with two single quotes
    # This is the standard SQL escape for single quotes
    printf '%s' "${value//\'/\'\'}"
}

# Create a safe SQL string literal
# Usage: sqlite3 "$db" "INSERT INTO t VALUES ($(sql_literal "$value"))"
sql_literal() {
    local value="$1"
    printf "'%s'" "$(sql_escape "$value")"
}

#######################################
# Date/Time Utilities (Platform Agnostic)
#######################################

# Get current Unix epoch timestamp
# Usage: ts=$(now_epoch)
now_epoch() {
    date +%s
}

# Get current ISO 8601 timestamp
# Usage: ts=$(now_iso)
now_iso() {
    date -u +"%Y-%m-%dT%H:%M:%SZ"
}

# Convert epoch to ISO timestamp (cross-platform)
# Usage: iso=$(epoch_to_iso 1705520000)
epoch_to_iso() {
    local epoch="$1"
    if [[ "$OSTYPE" == "darwin"* ]]; then
        date -u -r "$epoch" +"%Y-%m-%dT%H:%M:%SZ"
    else
        date -u -d "@$epoch" +"%Y-%m-%dT%H:%M:%SZ"
    fi
}

# Convert ISO to epoch (cross-platform)
# Usage: epoch=$(iso_to_epoch "2024-01-17T12:00:00Z")
iso_to_epoch() {
    local iso="$1"
    if [[ "$OSTYPE" == "darwin"* ]]; then
        date -j -f "%Y-%m-%dT%H:%M:%SZ" "$iso" +%s 2>/dev/null || \
        date -j -f "%Y-%m-%dT%H:%M:%S" "${iso%Z}" +%s 2>/dev/null || \
        echo "0"
    else
        date -d "$iso" +%s 2>/dev/null || echo "0"
    fi
}

# Get timestamp N minutes ago (cross-platform)
# Usage: cutoff=$(minutes_ago 5)
minutes_ago() {
    local minutes="$1"
    local epoch=$(($(now_epoch) - (minutes * 60)))
    epoch_to_iso "$epoch"
}

# Parse duration string (30s, 5m, 1h, 1h30m) to seconds
# Usage: secs=$(parse_duration "5m")
parse_duration() {
    local duration="$1"
    local seconds=0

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
# File Locking
#######################################

# Acquire exclusive file lock
# Usage: acquire_lock "/path/to/file.lock" 10
# Returns lock file descriptor in LOCK_FD variable
acquire_lock() {
    local lock_file="$1"
    local timeout="${2:-10}"
    local waited=0

    # Create lock file if it doesn't exist
    touch "$lock_file" 2>/dev/null || true

    # Try to acquire lock
    exec 9>"$lock_file"
    while ! flock -n 9 2>/dev/null; do
        if [[ $waited -ge $timeout ]]; then
            error "Timeout acquiring lock: $lock_file"
        fi
        sleep 0.1
        waited=$((waited + 1))
    done

    LOCK_FD=9
}

# Release file lock
# Usage: release_lock
release_lock() {
    [[ -n "${LOCK_FD:-}" ]] && flock -u "$LOCK_FD" 2>/dev/null || true
}

# Run a command with file locking
# Usage: with_lock "/path/to/file.lock" command args...
with_lock() {
    local lock_file="$1"
    shift

    acquire_lock "$lock_file"
    local result=0
    "$@" || result=$?
    release_lock
    return $result
}

#######################################
# JSON Utilities
#######################################

# Safely update a JSON file (read-modify-write with atomic rename)
# Usage: json_update "file.json" '.key = "value"'
json_update() {
    local file="$1"
    local jq_filter="$2"

    if [[ ! -f "$file" ]]; then
        error "File not found: $file"
    fi

    local tmp_file="${file}.tmp.$$"
    if jq "$jq_filter" "$file" > "$tmp_file"; then
        mv "$tmp_file" "$file"
    else
        rm -f "$tmp_file"
        error "Failed to update JSON: $file"
    fi
}

# Safely update JSON file with locking
# Usage: json_update_locked "file.json" '.key = "value"'
json_update_locked() {
    local file="$1"
    local jq_filter="$2"
    local lock_file="${file}.lock"

    with_lock "$lock_file" json_update "$file" "$jq_filter"
}

# Initialize JSON file if it doesn't exist
# Usage: json_init "file.json" '{"key": "default"}'
json_init() {
    local file="$1"
    local default="$2"

    if [[ ! -f "$file" ]]; then
        echo "$default" > "$file"
    fi
}

#######################################
# Network Utilities
#######################################

# Default timeout for HTTP requests
CURL_TIMEOUT="${CURL_TIMEOUT:-10}"

# Make HTTP GET request with error handling
# Usage: response=$(http_get "http://localhost:3847/health")
http_get() {
    local url="$1"
    local timeout="${2:-$CURL_TIMEOUT}"

    curl -sf --max-time "$timeout" "$url" || {
        debug "HTTP GET failed: $url"
        return 1
    }
}

# Make HTTP POST request with error handling
# Usage: response=$(http_post "http://localhost:3847/api" '{"key":"value"}')
http_post() {
    local url="$1"
    local data="$2"
    local timeout="${3:-$CURL_TIMEOUT}"

    curl -sf --max-time "$timeout" \
        -X POST \
        -H "Content-Type: application/json" \
        -d "$data" \
        "$url" || {
        debug "HTTP POST failed: $url"
        return 1
    }
}

# Check if a URL is reachable
# Usage: if is_reachable "http://localhost:3847"; then ...
is_reachable() {
    local url="$1"
    local timeout="${2:-2}"

    curl -sf --max-time "$timeout" "$url" >/dev/null 2>&1
}

#######################################
# ID Generation
#######################################

# Generate a unique ID with prefix
# Usage: id=$(generate_id "task")  # Returns: task-20240117-143022-a1b2c3d4
generate_id() {
    local prefix="${1:-id}"
    local timestamp
    timestamp=$(date +%Y%m%d-%H%M%S)
    local random
    random=$(head -c 4 /dev/urandom | xxd -p 2>/dev/null || echo "$$$$")
    echo "${prefix}-${timestamp}-${random}"
}

# Generate short random string
# Usage: token=$(random_string 8)
random_string() {
    local length="${1:-8}"
    head -c "$length" /dev/urandom | xxd -p | head -c "$length"
}

#######################################
# Path Utilities
#######################################

# Get the directory of the calling script
# Usage: SCRIPT_DIR=$(script_dir)
script_dir() {
    cd "$(dirname "${BASH_SOURCE[1]}")" && pwd
}

# Get the plugin root directory (parent of scripts/)
# Usage: PLUGIN_ROOT=$(plugin_root)
plugin_root() {
    cd "$(dirname "${BASH_SOURCE[1]}")/.." && pwd
}

# Ensure a directory exists
# Usage: ensure_dir "/path/to/dir"
ensure_dir() {
    local dir="$1"
    mkdir -p "$dir" || error "Cannot create directory: $dir"
}

#######################################
# Cleanup Handling
#######################################

# Register cleanup function to run on exit
# Usage: on_exit "rm -f /tmp/myfile"
_CLEANUP_COMMANDS=()
on_exit() {
    _CLEANUP_COMMANDS+=("$1")
}

_run_cleanup() {
    for cmd in "${_CLEANUP_COMMANDS[@]}"; do
        eval "$cmd" 2>/dev/null || true
    done
}

trap _run_cleanup EXIT

#######################################
# Export functions for subshells
#######################################

export -f error info warn debug 2>/dev/null || true
export -f validate_required validate_max_length validate_pattern validate_identifier 2>/dev/null || true
export -f sql_escape sql_literal 2>/dev/null || true
export -f now_epoch now_iso epoch_to_iso iso_to_epoch minutes_ago parse_duration 2>/dev/null || true
export -f generate_id random_string 2>/dev/null || true
