#!/bin/bash
# Wrapper script that expands environment variables before calling the Python bridge

export TEAM_SERVER_URL="${TEAM_SERVER_URL:-http://localhost:3847}"
export TEAM_NAME="${CLAUDE_TEAM_NAME:-dev-team}"
export AGENT_ROLE="${CLAUDE_TEAM_ROLE:-worker}"
export AGENT_NAME="${CLAUDE_TEAM_AGENT:-agent-$$}"

exec python3 "$(dirname "$0")/mcp-http-bridge.py"
