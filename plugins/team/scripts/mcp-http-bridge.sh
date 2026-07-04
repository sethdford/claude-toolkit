#!/bin/bash
#
# MCP HTTP Bridge - Bridges Claude Code's stdio MCP to our HTTP team server.
#
# This is a thin proxy that forwards MCP JSON-RPC requests to the shared
# team server's /mcp endpoint. Auto-starts the server if not running.
#

set -o pipefail

# Configuration from environment
DEFAULT_PORT=3847
SERVER_URL="${TEAM_SERVER_URL:-http://localhost:$DEFAULT_PORT}"
TEAM_NAME="${TEAM_NAME:-${CLAUDE_TEAM_NAME:-default}}"
AGENT_ROLE="${AGENT_ROLE:-${CLAUDE_TEAM_ROLE:-worker}}"
AGENT_NAME="${AGENT_NAME:-${CLAUDE_TEAM_AGENT:-agent-$$}}"

# Logging
log() {
    echo "[team-mcp] $1" >&2
}

# Check if server is available
is_server_available() {
    curl -s --max-time 2 "${SERVER_URL}/health" >/dev/null 2>&1
}

# Auto-start the team server if not running
auto_start_server() {
    if is_server_available; then
        return 0
    fi

    # Look for the server in common locations
    local server_paths=(
        "$HOME/Downloads/claude-code-collab/server.js"
        "$HOME/Documents/claude-code-collab/server.js"
    )

    local server_path=""
    for path in "${server_paths[@]}"; do
        if [[ -f "$path" ]]; then
            server_path="$path"
            break
        fi
    done

    if [[ -z "$server_path" ]]; then
        log "Could not find team server"
        return 1
    fi

    # Extract port from SERVER_URL
    local port
    port=$(echo "$SERVER_URL" | sed -E 's/.*:([0-9]+).*/\1/' 2>/dev/null)
    port="${port:-$DEFAULT_PORT}"

    log "Auto-starting team server on port $port..."

    # Start server in background
    nohup node "$server_path" --port "$port" >/dev/null 2>&1 &

    # Wait for server to be ready (up to 5 seconds)
    local attempts=0
    while [[ $attempts -lt 10 ]]; do
        sleep 0.5
        if is_server_available; then
            log "Team server started successfully"
            return 0
        fi
        ((attempts++))
    done

    log "Server process started but not responding"
    return 1
}

# Forward MCP request to the shared server's /mcp endpoint
forward_to_server() {
    local request="$1"
    local req_id
    req_id=$(echo "$request" | jq -r '.id // empty')

    local response
    response=$(curl -s --max-time 30 \
        -X POST \
        -H "Content-Type: application/json" \
        -H "X-Agent-ID: agent-$$" \
        -H "X-Agent-Name: $AGENT_NAME" \
        -H "X-Team-Name: $TEAM_NAME" \
        -H "X-Agent-Role: $AGENT_ROLE" \
        -d "$request" \
        "${SERVER_URL}/mcp" 2>/dev/null)

    if [[ -z "$response" ]]; then
        jq -n --arg id "$req_id" '{
            jsonrpc: "2.0",
            id: $id,
            error: {code: -32001, message: "Connection failed"}
        }'
        return 1
    fi

    echo "$response"
}

# Return server unavailable message
server_unavailable_response() {
    local req_id="$1"
    jq -n --arg id "$req_id" --arg url "$SERVER_URL" --arg port "$DEFAULT_PORT" '{
        jsonrpc: "2.0",
        id: $id,
        result: {
            content: [{
                type: "text",
                text: "Team server could not be started at \($url).\n\nTo start manually:\n  cd ~/Downloads/claude-code-collab && node server.js\n\nOr disable the team plugin if not needed."
            }]
        }
    }'
}

# Return fallback tool list when server is unavailable
fallback_tools_response() {
    local req_id="$1"
    jq -n --arg id "$req_id" '{
        jsonrpc: "2.0",
        id: $id,
        result: {
            tools: [
                {name: "team_status", description: "Get team status and online members", inputSchema: {type: "object", properties: {}}},
                {name: "team_broadcast", description: "Send message to all team members", inputSchema: {type: "object", properties: {message: {type: "string"}}, required: ["message"]}},
                {name: "team_tasks", description: "List tasks (filter: all, mine, unassigned)", inputSchema: {type: "object", properties: {filter: {type: "string", enum: ["all", "mine", "unassigned"]}}}},
                {name: "team_assign", description: "Assign a task to a team member", inputSchema: {type: "object", properties: {agent: {type: "string"}, task: {type: "string"}}, required: ["agent", "task"]}},
                {name: "team_complete", description: "Mark a task as complete", inputSchema: {type: "object", properties: {task_id: {type: "string"}}, required: ["task_id"]}},
                {name: "team_claim", description: "Claim a file to prevent conflicts", inputSchema: {type: "object", properties: {file: {type: "string"}}, required: ["file"]}}
            ]
        }
    }'
}

# Main MCP proxy loop
main() {
    log "Starting MCP bridge: $AGENT_NAME -> $SERVER_URL"

    # Try to auto-start server
    local server_ready=false
    if auto_start_server; then
        server_ready=true
        log "Connected to team server"
    else
        log "Server not available - will show helpful message on tool use"
    fi

    # Process stdin line by line (JSON-RPC over stdio)
    while IFS= read -r line; do
        [[ -z "$line" ]] && continue

        local req_id method
        req_id=$(echo "$line" | jq -r '.id // empty')
        method=$(echo "$line" | jq -r '.method // empty')

        case "$method" in
            "initialize")
                jq -n --arg id "$req_id" '{
                    jsonrpc: "2.0",
                    id: $id,
                    result: {
                        protocolVersion: "2024-11-05",
                        capabilities: {tools: {}},
                        serverInfo: {name: "team-coordination", version: "1.0.0"}
                    }
                }'
                ;;

            "notifications/initialized")
                # No response needed
                continue
                ;;

            "tools/list")
                if [[ "$server_ready" == "true" ]] || auto_start_server; then
                    server_ready=true
                    forward_to_server "$line"
                else
                    fallback_tools_response "$req_id"
                fi
                ;;

            "tools/call")
                if [[ "$server_ready" != "true" ]]; then
                    if auto_start_server; then
                        server_ready=true
                    fi
                fi

                if [[ "$server_ready" == "true" ]]; then
                    forward_to_server "$line"
                else
                    server_unavailable_response "$req_id"
                fi
                ;;

            *)
                jq -n --arg id "$req_id" --arg method "$method" '{
                    jsonrpc: "2.0",
                    id: $id,
                    error: {code: -32601, message: "Method not found: \($method)"}
                }'
                ;;
        esac
    done
}

main
