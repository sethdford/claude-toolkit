#!/bin/bash
# Wrapper script that expands environment variables before calling the MCP bridge

set -euo pipefail

# Resolve script directory reliably (works even with symlinks)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BRIDGE_SCRIPT="${SCRIPT_DIR}/mcp-http-bridge.sh"

# Export environment with defaults
export TEAM_SERVER_URL="${TEAM_SERVER_URL:-http://localhost:3847}"
export TEAM_NAME="${CLAUDE_TEAM_NAME:-dev-team}"
export AGENT_ROLE="${CLAUDE_TEAM_ROLE:-worker}"
export AGENT_NAME="${CLAUDE_TEAM_AGENT:-agent-$$}"

# Verify bridge script exists
if [[ ! -f "$BRIDGE_SCRIPT" ]]; then
    echo '{"error": "MCP bridge script not found", "path": "'"$BRIDGE_SCRIPT"'"}' >&2
    exit 1
fi

# Verify bridge script is executable
if [[ ! -x "$BRIDGE_SCRIPT" ]]; then
    chmod +x "$BRIDGE_SCRIPT" 2>/dev/null || {
        echo '{"error": "MCP bridge script not executable"}' >&2
        exit 1
    }
fi

exec "$BRIDGE_SCRIPT"
