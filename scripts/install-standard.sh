#!/bin/bash
# Install Claude Toolkit Standard
# Includes: tldr, memory, wave, workflows plugins

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLKIT_DIR="$(dirname "$SCRIPT_DIR")"

echo "Installing Claude Toolkit Standard..."
echo "====================================="

# Check for Claude Code
if ! command -v claude &> /dev/null; then
    echo "Error: Claude Code CLI not found. Please install it first."
    exit 1
fi

# Install Lite first
"$SCRIPT_DIR/install-lite.sh"

echo ""
echo "Installing additional plugins..."

# Install Wave plugin
echo ""
echo "Installing Wave plugin (parallel orchestration)..."
claude plugin install "$TOOLKIT_DIR/plugins/wave" 2>/dev/null || \
    echo "  Note: Plugin may already be installed or requires manual installation"

# Install Workflows plugin
echo ""
echo "Installing Workflows plugin (development workflows)..."
claude plugin install "$TOOLKIT_DIR/plugins/workflows" 2>/dev/null || \
    echo "  Note: Plugin may already be installed or requires manual installation"

echo ""
echo "====================================="
echo "Claude Toolkit Standard installed!"
echo ""
echo "Additional commands:"
echo "  /wave <goal>        - Parallel task orchestration"
echo "  /workflow           - Interactive workflow router"
echo "  /fix <description>  - Debug and fix issues"
echo "  /build <description> - Build features"
echo "  /explore            - Understand codebase"
echo "  /review             - Code review"
echo ""
echo "Run 'claude' to start using the toolkit."
