#!/bin/bash
# Memory Plugin - SQLite-based cross-session memory
#
# Commands:
#   store --type TYPE --content CONTENT [--session SESSION]
#   recall --query QUERY [--limit N]
#   handoff --summary SUMMARY [--session SESSION]
#   handoff --list
#   handoff --get ID
#   init

set -euo pipefail

# Source shared utilities
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARED_UTILS="${SCRIPT_DIR}/../../shared/utils.sh"
if [[ -f "$SHARED_UTILS" ]]; then
    source "$SHARED_UTILS"
else
    # Inline essential functions if shared utils not available
    sql_escape() { printf '%s' "${1//\'/\'\'}"; }
    sql_literal() { printf "'%s'" "$(sql_escape "$1")"; }
fi

# Database location
DB_DIR="${HOME}/.claude-toolkit"
DB_FILE="${DB_DIR}/memory.db"

# Ensure database exists
init_db() {
    mkdir -p "$DB_DIR"

    if [ ! -f "$DB_FILE" ]; then
        sqlite3 "$DB_FILE" << 'EOF'
CREATE TABLE IF NOT EXISTS learnings (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL,
    content TEXT NOT NULL,
    context TEXT,
    confidence TEXT DEFAULT 'medium',
    session_id TEXT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS handoffs (
    id TEXT PRIMARY KEY,
    session_name TEXT,
    status TEXT DEFAULT 'in_progress',
    summary TEXT,
    content TEXT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_learnings_type ON learnings(type);
CREATE INDEX IF NOT EXISTS idx_learnings_created ON learnings(created_at);
CREATE INDEX IF NOT EXISTS idx_handoffs_created ON handoffs(created_at);
EOF
        echo "Memory database initialized at $DB_FILE"
    fi
}

# Generate a unique ID
generate_id() {
    local prefix=$1
    echo "${prefix}-$(date +%Y%m%d-%H%M%S)-$(head -c 4 /dev/urandom | xxd -p)"
}

# Store a learning
store_learning() {
    local type="WORKING_SOLUTION"
    local content=""
    local session=""
    local confidence="medium"

    while [[ $# -gt 0 ]]; do
        case $1 in
            --type) type="$2"; shift 2 ;;
            --content) content="$2"; shift 2 ;;
            --session) session="$2"; shift 2 ;;
            --confidence) confidence="$2"; shift 2 ;;
            *) shift ;;
        esac
    done

    if [ -z "$content" ]; then
        echo '{"error": "Content is required"}'
        exit 1
    fi

    init_db

    local id
    id=$(generate_id "learn")

    # Use parameterized values with proper SQL escaping
    sqlite3 "$DB_FILE" "INSERT INTO learnings (id, type, content, session_id, confidence) VALUES ($(sql_literal "$id"), $(sql_literal "$type"), $(sql_literal "$content"), $(sql_literal "$session"), $(sql_literal "$confidence"));"

    echo "{\"success\": true, \"id\": \"$id\", \"type\": \"$type\"}"
}

# Recall learnings
recall_learnings() {
    local query=""
    local limit=5

    while [[ $# -gt 0 ]]; do
        case $1 in
            --query) query="$2"; shift 2 ;;
            --limit) limit="$2"; shift 2 ;;
            *) shift ;;
        esac
    done

    init_db

    # Search using LIKE for now (semantic search would require embeddings)
    local search_terms
    search_terms=$(echo "$query" | tr ' ' '%')

    # Escape for LIKE pattern and wrap in quotes
    local escaped_pattern
    escaped_pattern=$(sql_escape "%${search_terms}%")

    # Validate limit is numeric
    if ! [[ "$limit" =~ ^[0-9]+$ ]]; then
        limit=5
    fi

    sqlite3 -json "$DB_FILE" "SELECT id, type, content, confidence, created_at FROM learnings WHERE content LIKE '${escaped_pattern}' OR type LIKE '${escaped_pattern}' ORDER BY created_at DESC LIMIT ${limit};"
}

# Create handoff
create_handoff() {
    local summary=""
    local session=""
    local status="in_progress"

    while [[ $# -gt 0 ]]; do
        case $1 in
            --summary) summary="$2"; shift 2 ;;
            --session) session="$2"; shift 2 ;;
            --status) status="$2"; shift 2 ;;
            *) shift ;;
        esac
    done

    if [ -z "$summary" ]; then
        echo '{"error": "Summary is required"}'
        exit 1
    fi

    init_db

    local id
    id=$(generate_id "handoff")
    local session_name="${session:-session-$(date +%Y%m%d)}"

    # Use parameterized values with proper SQL escaping
    sqlite3 "$DB_FILE" "INSERT INTO handoffs (id, session_name, status, summary) VALUES ($(sql_literal "$id"), $(sql_literal "$session_name"), $(sql_literal "$status"), $(sql_literal "$summary"));"

    echo "{\"success\": true, \"id\": \"$id\", \"session_name\": \"$session_name\"}"
}

# List handoffs
list_handoffs() {
    init_db

    sqlite3 -json "$DB_FILE" << 'EOF'
SELECT id, session_name, status, summary, created_at
FROM handoffs
ORDER BY created_at DESC
LIMIT 20;
EOF
}

# Get specific handoff
get_handoff() {
    local id="$1"

    init_db

    if [ -z "$id" ]; then
        # Get most recent
        sqlite3 -json "$DB_FILE" "SELECT id, session_name, status, summary, content, created_at FROM handoffs ORDER BY created_at DESC LIMIT 1;"
    else
        # Escape for LIKE pattern
        local escaped_pattern
        escaped_pattern=$(sql_escape "%${id}%")

        sqlite3 -json "$DB_FILE" "SELECT id, session_name, status, summary, content, created_at FROM handoffs WHERE id LIKE '${escaped_pattern}' OR session_name LIKE '${escaped_pattern}' ORDER BY created_at DESC LIMIT 1;"
    fi
}

# Main command router
case "${1:-}" in
    store)
        shift
        store_learning "$@"
        ;;
    recall)
        shift
        recall_learnings "$@"
        ;;
    handoff)
        shift
        case "${1:-}" in
            --list)
                list_handoffs
                ;;
            --get)
                shift
                get_handoff "$@"
                ;;
            *)
                create_handoff "$@"
                ;;
        esac
        ;;
    init)
        init_db
        ;;
    *)
        echo "Usage: memory.sh {store|recall|handoff|init} [options]"
        exit 1
        ;;
esac
