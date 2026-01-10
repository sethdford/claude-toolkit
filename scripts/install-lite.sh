#!/bin/bash
# Install Claude Toolkit Lite
# Includes: tldr, memory plugins

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLKIT_DIR="$(dirname "$SCRIPT_DIR")"

echo "Installing Claude Toolkit Lite..."
echo "================================="

# Check for Claude Code
if ! command -v claude &> /dev/null; then
    echo "Error: Claude Code CLI not found. Please install it first."
    exit 1
fi

# Install TLDR plugin
echo ""
echo "Installing TLDR plugin (code analysis)..."
claude plugin install "$TOOLKIT_DIR/plugins/tldr" 2>/dev/null || \
    echo "  Note: Plugin may already be installed or requires manual installation"

# Install Memory plugin
echo ""
echo "Installing Memory plugin (cross-session learning)..."
claude plugin install "$TOOLKIT_DIR/plugins/memory" 2>/dev/null || \
    echo "  Note: Plugin may already be installed or requires manual installation"

# Initialize memory database
echo ""
echo "Initializing memory database..."
"$TOOLKIT_DIR/plugins/memory/scripts/memory.sh" init

echo ""
echo "================================="
echo "Claude Toolkit Lite installed!"
echo ""
echo "Available commands:"
echo "  /tldr <subcommand>  - Code analysis"
echo "  /remember <text>    - Store learnings"
echo "  /recall <query>     - Retrieve learnings"
echo "  /handoff <summary>  - Create session handoff"
echo "  /resume             - Resume from handoff"
echo ""
echo "Run 'claude' to start using the toolkit."
