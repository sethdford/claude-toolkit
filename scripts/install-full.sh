#!/bin/bash
# Install Claude Toolkit Full
# Includes: all plugins + team coordination

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLKIT_DIR="$(dirname "$SCRIPT_DIR")"

echo "Installing Claude Toolkit Full..."
echo "=================================="

# Check for Claude Code
if ! command -v claude &> /dev/null; then
    echo "Error: Claude Code CLI not found. Please install it first."
    exit 1
fi

# Check for Python
if ! command -v python3 &> /dev/null; then
    echo "Error: Python 3 not found. Required for team server."
    exit 1
fi

# Install Standard first
"$SCRIPT_DIR/install-standard.sh"

echo ""
echo "Installing team coordination..."

# Install Team plugin
echo ""
echo "Installing Team plugin (multi-instance coordination)..."
claude plugin install "$TOOLKIT_DIR/plugins/team" 2>/dev/null || \
    echo "  Note: Plugin may already be installed or requires manual installation"

# Verify team server Python script exists
echo ""
echo "Verifying team server..."
if [ -f "$TOOLKIT_DIR/packages/team-server/src/server.py" ]; then
    echo "  Team server found at packages/team-server/src/server.py"
    chmod +x "$TOOLKIT_DIR/packages/team-server/src/server.py"
else
    echo "  Warning: Team server not found"
fi

echo ""
echo "=================================="
echo "Claude Toolkit Full installed!"
echo ""
echo "Additional commands:"
echo "  /team status        - Team status"
echo "  /team broadcast     - Send message to team"
echo "  /team tasks         - List tasks"
echo "  /team assign        - Assign task"
echo ""
echo "To use team features, start the team server:"
echo "  python3 $TOOLKIT_DIR/packages/team-server/src/server.py"
echo ""
echo "Then in separate terminals:"
echo "  CLAUDE_TEAM_ROLE=lead claude    # Terminal 1: Team Lead"
echo "  CLAUDE_TEAM_ROLE=worker claude  # Terminal 2: Worker"
