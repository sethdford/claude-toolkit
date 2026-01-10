#!/bin/bash
# TLDR Read Enforcer - intercept large file reads and suggest TLDR analysis
#
# When Claude tries to read a large file, this hook suggests using TLDR first.
# This saves tokens by providing structured summaries instead of raw file content.

set -e

# Read the tool input from stdin
INPUT=$(cat)

# Extract file path
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path // empty')

if [ -z "$FILE_PATH" ]; then
    # No file path, allow the read
    echo '{"continue": true}'
    exit 0
fi

# Check if file exists
if [ ! -f "$FILE_PATH" ]; then
    echo '{"continue": true}'
    exit 0
fi

# Get file size in lines
LINE_COUNT=$(wc -l < "$FILE_PATH" 2>/dev/null || echo "0")

# Only intercept for large code files (>200 lines)
if [ "$LINE_COUNT" -lt 200 ]; then
    echo '{"continue": true}'
    exit 0
fi

# Check if it's a code file
EXT="${FILE_PATH##*.}"
case "$EXT" in
    py|ts|tsx|js|jsx|go|rs|java|kt|swift|c|cpp|h|hpp)
        # Code file - suggest TLDR
        ;;
    *)
        # Not a code file, allow read
        echo '{"continue": true}'
        exit 0
        ;;
esac

# Check if tldr is available
if ! command -v tldr &> /dev/null; then
    # TLDR not installed, allow read with suggestion
    echo '{"continue": true, "message": "Consider installing tldr-code for 95% token savings on large files"}'
    exit 0
fi

# Suggest using TLDR instead
cat << EOF
{
  "continue": true,
  "message": "**TLDR Suggestion:** This file has $LINE_COUNT lines. Consider using TLDR for 95% token savings:\n\n\`\`\`bash\ntldr structure \"$FILE_PATH\" --lang $EXT\ntldr context <function_name> --project $(dirname "$FILE_PATH")\n\`\`\`\n\nContinuing with full read..."
}
EOF
