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

set -e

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

    local id=$(generate_id "learn")

    sqlite3 "$DB_FILE" << EOF
INSERT INTO learnings (id, type, content, session_id, confidence)
VALUES ('$id', '$type', '$(echo "$content" | sed "s/'/''/g")', '$session', '$confidence');
EOF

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
    local search_terms=$(echo "$query" | tr ' ' '%')

    sqlite3 -json "$DB_FILE" << EOF
SELECT id, type, content, confidence, created_at
FROM learnings
WHERE content LIKE '%${search_terms}%'
   OR type LIKE '%${search_terms}%'
ORDER BY created_at DESC
LIMIT $limit;
EOF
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

    local id=$(generate_id "handoff")
    local session_name="${session:-session-$(date +%Y%m%d)}"

    sqlite3 "$DB_FILE" << EOF
INSERT INTO handoffs (id, session_name, status, summary)
VALUES ('$id', '$session_name', '$status', '$(echo "$summary" | sed "s/'/''/g")');
EOF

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
        sqlite3 -json "$DB_FILE" << 'EOF'
SELECT id, session_name, status, summary, content, created_at
FROM handoffs
ORDER BY created_at DESC
LIMIT 1;
EOF
    else
        sqlite3 -json "$DB_FILE" << EOF
SELECT id, session_name, status, summary, content, created_at
FROM handoffs
WHERE id LIKE '%${id}%' OR session_name LIKE '%${id}%'
ORDER BY created_at DESC
LIMIT 1;
EOF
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
