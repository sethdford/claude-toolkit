#!/bin/bash
#
# DAG Engine Test Suite
#
# Run: ./test-dag.sh
# Expected: All tests pass with green output

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DAG_SCRIPT="${SCRIPT_DIR}/../scripts/dag-engine.sh"
TEST_DIR=$(mktemp -d)
PASSED=0
FAILED=0

# Cleanup on exit
trap 'rm -rf "$TEST_DIR"' EXIT

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test helper functions
pass() {
    echo -e "${GREEN}PASS${NC}: $1"
    PASSED=$((PASSED+1))
}

fail() {
    echo -e "${RED}FAIL${NC}: $1"
    echo "  Expected: $2"
    echo "  Got: $3"
    FAILED=$((FAILED+1))
}

info() {
    echo -e "${YELLOW}TEST${NC}: $1"
}

# Run dag command in test directory
dag() {
    (cd "$TEST_DIR" && bash "$DAG_SCRIPT" "$@")
}

#######################################
# Tests
#######################################

test_init() {
    info "Initialize DAG"
    local output
    output=$(dag init "Test goal" 2>&1)

    if [[ -f "$TEST_DIR/.claude/dag-state.json" ]]; then
        pass "DAG state file created"
    else
        fail "DAG state file not created" ".claude/dag-state.json exists" "file not found"
    fi

    local goal
    goal=$(jq -r '.goal' "$TEST_DIR/.claude/dag-state.json")
    if [[ "$goal" == "Test goal" ]]; then
        pass "Goal stored correctly"
    else
        fail "Goal not stored" "Test goal" "$goal"
    fi
}

test_add_task() {
    info "Add tasks with dependencies"

    dag add task-a "Task A" >/dev/null 2>&1
    dag add task-b "Task B" task-a >/dev/null 2>&1
    dag add task-c "Task C" task-a >/dev/null 2>&1
    dag add task-d "Task D" "task-b,task-c" >/dev/null 2>&1

    local count
    count=$(jq '.tasks | length' "$TEST_DIR/.claude/dag-state.json")
    if [[ "$count" == "4" ]]; then
        pass "All 4 tasks added"
    else
        fail "Task count incorrect" "4" "$count"
    fi

    # Check dependencies
    local task_d_deps
    task_d_deps=$(jq -r '.tasks["task-d"].depends_on | sort | join(",")' "$TEST_DIR/.claude/dag-state.json")
    if [[ "$task_d_deps" == "task-b,task-c" ]]; then
        pass "Dependencies set correctly for task-d"
    else
        fail "Dependencies incorrect" "task-b,task-c" "$task_d_deps"
    fi
}

test_ready_tasks() {
    info "Get ready tasks"

    local ready
    ready=$(dag ready)

    if [[ "$ready" == "task-a" ]]; then
        pass "Only task-a is ready (no dependencies)"
    else
        fail "Wrong ready tasks" "task-a" "$ready"
    fi
}

test_start_complete() {
    info "Start and complete tasks"

    dag start task-a >/dev/null 2>&1

    local status
    status=$(jq -r '.tasks["task-a"].status' "$TEST_DIR/.claude/dag-state.json")
    if [[ "$status" == "running" ]]; then
        pass "Task started"
    else
        fail "Task not started" "running" "$status"
    fi

    dag complete task-a >/dev/null 2>&1

    status=$(jq -r '.tasks["task-a"].status' "$TEST_DIR/.claude/dag-state.json")
    if [[ "$status" == "completed" ]]; then
        pass "Task completed"
    else
        fail "Task not completed" "completed" "$status"
    fi

    # Now task-b and task-c should be ready
    local ready
    ready=$(dag ready | sort | tr '\n' ',' | sed 's/,$//')
    if [[ "$ready" == "task-b,task-c" ]]; then
        pass "Dependent tasks now ready"
    else
        fail "Dependent tasks not ready" "task-b,task-c" "$ready"
    fi
}

test_diamond_dependency() {
    info "Diamond dependency pattern"

    # Complete b and c
    dag start task-b >/dev/null 2>&1
    dag complete task-b >/dev/null 2>&1
    dag start task-c >/dev/null 2>&1
    dag complete task-c >/dev/null 2>&1

    # Now d should be ready (both dependencies complete)
    local ready
    ready=$(dag ready)
    if [[ "$ready" == "task-d" ]]; then
        pass "Diamond dependency resolved - task-d ready"
    else
        fail "Diamond dependency not resolved" "task-d" "$ready"
    fi
}

test_all_complete() {
    info "Complete all tasks"

    dag start task-d >/dev/null 2>&1
    dag complete task-d >/dev/null 2>&1

    local all_done
    all_done=$(dag is-complete)
    if [[ "$all_done" == "true" ]]; then
        pass "All tasks complete"
    else
        fail "Not all complete" "true" "$all_done"
    fi
}

test_graph() {
    info "Generate graph"

    local graph
    graph=$(dag graph 2>&1 || true)

    if echo "$graph" | grep -q "task-a"; then
        pass "Graph contains tasks"
    else
        fail "Graph doesn't contain tasks" "task-a in output" "$graph"
    fi
}

test_clean() {
    info "Clean state"

    dag clean >/dev/null 2>&1

    if [[ ! -f "$TEST_DIR/.claude/dag-state.json" ]]; then
        pass "State file cleaned"
    else
        fail "State file not cleaned" "file removed" "file exists"
    fi
}

#######################################
# Run all tests
#######################################

echo ""
echo "========================="
echo "DAG Engine Test Suite"
echo "========================="
echo ""

test_init
test_add_task
test_ready_tasks
test_start_complete
test_diamond_dependency
test_all_complete
test_graph
test_clean

echo ""
echo "========================="
echo "Results: $PASSED passed, $FAILED failed"
echo "========================="

if [[ $FAILED -gt 0 ]]; then
    exit 1
fi
