#!/bin/bash
# Pre-Compact Save Hook
#
# Automatically creates a handoff before context compaction to prevent losing work.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Create auto-handoff
"$SCRIPT_DIR/memory.sh" handoff \
    --summary "Auto-saved before context compaction" \
    --status "in_progress" \
    --session "${CLAUDE_SESSION_ID:-auto}"

# Return success to allow compaction to proceed
echo '{"message": "Session state auto-saved before compaction"}'
