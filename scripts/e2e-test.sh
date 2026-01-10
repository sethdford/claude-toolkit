#!/bin/bash
# E2E Test Suite for Claude Toolkit
# Validates all plugins, scripts, and integrations work correctly

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLKIT_DIR="$(dirname "$SCRIPT_DIR")"
TEST_PASSED=0
TEST_FAILED=0
TEST_RESULTS=()

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_pass() {
    echo -e "${GREEN}✓ PASS:${NC} $1"
    TEST_PASSED=$((TEST_PASSED + 1))
    TEST_RESULTS+=("PASS: $1")
}

log_fail() {
    echo -e "${RED}✗ FAIL:${NC} $1"
    TEST_FAILED=$((TEST_FAILED + 1))
    TEST_RESULTS+=("FAIL: $1")
}

log_info() {
    echo -e "${YELLOW}→${NC} $1"
}

log_section() {
    echo ""
    echo "═══════════════════════════════════════════════════════════════"
    echo " $1"
    echo "═══════════════════════════════════════════════════════════════"
}

# ============================================================================
# PREREQUISITES
# ============================================================================
log_section "PREREQUISITES"

if command -v claude &> /dev/null; then
    log_pass "Claude Code CLI is installed"
else
    log_fail "Claude Code CLI not found"
fi

if command -v python3 &> /dev/null; then
    log_pass "Python 3 is installed ($(python3 --version))"
else
    log_fail "Python 3 not found"
fi

if command -v bash &> /dev/null; then
    log_pass "Bash is available"
else
    log_fail "Bash not found"
fi

# ============================================================================
# PLUGIN STRUCTURE VALIDATION
# ============================================================================
log_section "PLUGIN STRUCTURE VALIDATION"

# Test each plugin has valid structure
PLUGINS=("tldr" "memory" "wave" "workflows" "team")

for plugin in "${PLUGINS[@]}"; do
    PLUGIN_DIR="$TOOLKIT_DIR/plugins/$plugin"

    # Check plugin.json exists
    if [ -f "$PLUGIN_DIR/.claude-plugin/plugin.json" ]; then
        log_pass "$plugin: plugin.json exists"
    else
        log_fail "$plugin: plugin.json missing"
        continue
    fi

    # Validate plugin.json is valid JSON
    if python3 -c "import json; json.load(open('$PLUGIN_DIR/.claude-plugin/plugin.json'))" 2>/dev/null; then
        log_pass "$plugin: plugin.json is valid JSON"
    else
        log_fail "$plugin: plugin.json is invalid JSON"
    fi

    # Check README exists
    if [ -f "$PLUGIN_DIR/README.md" ]; then
        log_pass "$plugin: README.md exists"
    else
        log_fail "$plugin: README.md missing"
    fi
done

# ============================================================================
# MEMORY PLUGIN TESTS
# ============================================================================
log_section "MEMORY PLUGIN TESTS"

MEMORY_SCRIPT="$TOOLKIT_DIR/plugins/memory/scripts/memory.sh"

if [ -x "$MEMORY_SCRIPT" ]; then
    log_pass "memory.sh is executable"
else
    chmod +x "$MEMORY_SCRIPT"
    log_info "Fixed memory.sh permissions"
fi

# Test init
if "$MEMORY_SCRIPT" init 2>/dev/null; then
    log_pass "Memory database initialized"
else
    log_fail "Memory database initialization failed"
fi

# Test store
TEST_KEY="e2e-test-$(date +%s)"
if "$MEMORY_SCRIPT" store --type "E2E_TEST" --content "E2E test value for $TEST_KEY" 2>/dev/null | grep -q "success"; then
    log_pass "Memory store works"
else
    log_fail "Memory store failed"
fi

# Test recall
RECALL_OUTPUT=$("$MEMORY_SCRIPT" recall --query "E2E test" 2>/dev/null)
if echo "$RECALL_OUTPUT" | grep -q "E2E"; then
    log_pass "Memory recall works"
else
    log_fail "Memory recall failed (may have no results)"
fi

# Test handoff
if "$MEMORY_SCRIPT" handoff --summary "E2E Test Session" 2>/dev/null | grep -q "success"; then
    log_pass "Memory handoff works"
else
    log_fail "Memory handoff failed"
fi

# Test list handoffs
if "$MEMORY_SCRIPT" handoff --list 2>/dev/null | grep -q "session"; then
    log_pass "Memory list-handoffs works"
else
    log_fail "Memory list-handoffs failed"
fi

# ============================================================================
# WAVE PLUGIN TESTS
# ============================================================================
log_section "WAVE PLUGIN TESTS"

WAVE_PREFLIGHT="$TOOLKIT_DIR/plugins/wave/scripts/preflight-check.sh"

if [ -x "$WAVE_PREFLIGHT" ]; then
    log_pass "wave preflight-check.sh is executable"
else
    chmod +x "$WAVE_PREFLIGHT"
    log_info "Fixed wave preflight-check.sh permissions"
fi

# Run preflight check
if "$WAVE_PREFLIGHT" 2>/dev/null | grep -q "PREFLIGHT PASSED"; then
    log_pass "Wave preflight check passes"
else
    log_fail "Wave preflight check failed"
fi

# Validate wave orchestrator agent
if [ -f "$TOOLKIT_DIR/plugins/wave/agents/wave-orchestrator.md" ]; then
    if head -10 "$TOOLKIT_DIR/plugins/wave/agents/wave-orchestrator.md" | grep -q "name:"; then
        log_pass "Wave orchestrator agent has valid frontmatter"
    else
        log_fail "Wave orchestrator agent missing frontmatter"
    fi
else
    log_fail "Wave orchestrator agent file missing"
fi

# Check hooks configuration
if [ -f "$TOOLKIT_DIR/plugins/wave/hooks/hooks.json" ]; then
    if python3 -c "import json; json.load(open('$TOOLKIT_DIR/plugins/wave/hooks/hooks.json'))" 2>/dev/null; then
        log_pass "Wave hooks.json is valid"
    else
        log_fail "Wave hooks.json is invalid"
    fi
else
    log_fail "Wave hooks.json missing"
fi

# ============================================================================
# WORKFLOWS PLUGIN TESTS
# ============================================================================
log_section "WORKFLOWS PLUGIN TESTS"

AGENTS_DIR="$TOOLKIT_DIR/plugins/workflows/agents"
COMMANDS_DIR="$TOOLKIT_DIR/plugins/workflows/commands"

# Count agents
AGENT_COUNT=$(ls "$AGENTS_DIR"/*.md 2>/dev/null | wc -l | tr -d ' ')
if [ "$AGENT_COUNT" -eq 10 ]; then
    log_pass "Workflows has 10 agents"
else
    log_fail "Expected 10 agents, found $AGENT_COUNT"
fi

# Validate each agent has frontmatter
for agent in "$AGENTS_DIR"/*.md; do
    AGENT_NAME=$(basename "$agent" .md)
    if head -10 "$agent" | grep -q "^name:"; then
        log_pass "Agent $AGENT_NAME has valid frontmatter"
    else
        log_fail "Agent $AGENT_NAME missing frontmatter"
    fi
done

# Count commands
CMD_COUNT=$(ls "$COMMANDS_DIR"/*.md 2>/dev/null | wc -l | tr -d ' ')
if [ "$CMD_COUNT" -eq 5 ]; then
    log_pass "Workflows has 5 commands"
else
    log_fail "Expected 5 commands, found $CMD_COUNT"
fi

# ============================================================================
# TEAM SERVER TESTS
# ============================================================================
log_section "TEAM SERVER TESTS"

TEAM_SERVER="$TOOLKIT_DIR/packages/team-server/src/server.py"

if [ -f "$TEAM_SERVER" ]; then
    log_pass "Team server exists"
else
    log_fail "Team server missing"
fi

if [ -x "$TEAM_SERVER" ]; then
    log_pass "Team server is executable"
else
    chmod +x "$TEAM_SERVER"
    log_info "Fixed team server permissions"
fi

# Test server Python syntax
if python3 -m py_compile "$TEAM_SERVER" 2>/dev/null; then
    log_pass "Team server Python syntax valid"
else
    log_fail "Team server has syntax errors"
fi

# Test server imports work
if python3 -c "import json, sqlite3, sys, time, random, string, pathlib" 2>/dev/null; then
    log_pass "Team server dependencies available"
else
    log_fail "Team server missing dependencies"
fi

# ============================================================================
# INSTALL SCRIPTS VALIDATION
# ============================================================================
log_section "INSTALL SCRIPTS VALIDATION"

for script in install-lite.sh install-standard.sh install-full.sh; do
    SCRIPT_PATH="$TOOLKIT_DIR/scripts/$script"

    if [ -f "$SCRIPT_PATH" ]; then
        log_pass "$script exists"
    else
        log_fail "$script missing"
        continue
    fi

    if [ -x "$SCRIPT_PATH" ]; then
        log_pass "$script is executable"
    else
        log_fail "$script not executable"
    fi

    # Check for set -e (fail on error)
    if grep -q "set -e" "$SCRIPT_PATH"; then
        log_pass "$script has error handling (set -e)"
    else
        log_fail "$script missing error handling"
    fi
done

# ============================================================================
# TLDR PLUGIN TESTS
# ============================================================================
log_section "TLDR PLUGIN TESTS"

TLDR_ENFORCER="$TOOLKIT_DIR/plugins/tldr/scripts/tldr-read-enforcer.sh"

if [ -f "$TLDR_ENFORCER" ]; then
    log_pass "TLDR read enforcer exists"
else
    log_fail "TLDR read enforcer missing"
fi

if [ -f "$TOOLKIT_DIR/plugins/tldr/hooks/hooks.json" ]; then
    if python3 -c "import json; json.load(open('$TOOLKIT_DIR/plugins/tldr/hooks/hooks.json'))" 2>/dev/null; then
        log_pass "TLDR hooks.json is valid"
    else
        log_fail "TLDR hooks.json is invalid"
    fi
else
    log_fail "TLDR hooks.json missing"
fi

# ============================================================================
# INTEGRATION TESTS
# ============================================================================
log_section "INTEGRATION TESTS"

# Test that all commands reference existing components
log_info "Checking command references..."

for cmd in "$TOOLKIT_DIR"/plugins/*/commands/*.md; do
    CMD_NAME=$(basename "$cmd" .md)
    PLUGIN_NAME=$(basename "$(dirname "$(dirname "$cmd")")")

    # Check command has frontmatter
    if head -5 "$cmd" | grep -q "^---"; then
        log_pass "Command $PLUGIN_NAME/$CMD_NAME has frontmatter"
    else
        log_fail "Command $PLUGIN_NAME/$CMD_NAME missing frontmatter"
    fi
done

# Verify plugin.json references are valid
log_info "Validating plugin.json component references..."

for plugin in "${PLUGINS[@]}"; do
    PLUGIN_JSON="$TOOLKIT_DIR/plugins/$plugin/.claude-plugin/plugin.json"

    if [ ! -f "$PLUGIN_JSON" ]; then
        continue
    fi

    # Extract and verify command paths
    COMMANDS=$(python3 -c "
import json
data = json.load(open('$PLUGIN_JSON'))
for cmd in data.get('commands', []):
    print(cmd.get('path', ''))
" 2>/dev/null)

    for cmd_path in $COMMANDS; do
        FULL_PATH="$TOOLKIT_DIR/plugins/$plugin/$cmd_path"
        if [ -f "$FULL_PATH" ]; then
            log_pass "Reference valid: $plugin/$cmd_path"
        else
            log_fail "Missing file: $plugin/$cmd_path"
        fi
    done
done

# ============================================================================
# SUMMARY
# ============================================================================
log_section "TEST SUMMARY"

TOTAL=$((TEST_PASSED + TEST_FAILED))
PERCENT=$((TEST_PASSED * 100 / TOTAL))

echo ""
echo "Total Tests:  $TOTAL"
echo -e "Passed:       ${GREEN}$TEST_PASSED${NC}"
echo -e "Failed:       ${RED}$TEST_FAILED${NC}"
echo "Pass Rate:    $PERCENT%"
echo ""

if [ $TEST_FAILED -eq 0 ]; then
    echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
    echo -e "${GREEN}  ALL TESTS PASSED! Claude Toolkit is ready for use.${NC}"
    echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
    exit 0
else
    echo -e "${RED}═══════════════════════════════════════════════════════════════${NC}"
    echo -e "${RED}  SOME TESTS FAILED. Please review the issues above.${NC}"
    echo -e "${RED}═══════════════════════════════════════════════════════════════${NC}"
    echo ""
    echo "Failed tests:"
    for result in "${TEST_RESULTS[@]}"; do
        if [[ $result == FAIL* ]]; then
            echo "  - ${result#FAIL: }"
        fi
    done
    exit 1
fi
