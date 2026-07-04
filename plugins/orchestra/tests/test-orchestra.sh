#!/bin/bash
#
# Orchestra Plugin Test Suite
#
# Run: ./test-orchestra.sh
# Expected: All tests pass with green output

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="${SCRIPT_DIR}/../scripts"
TEST_DIR=$(mktemp -d)
PASSED=0
FAILED=0

# Cleanup on exit
trap 'rm -rf "$TEST_DIR"' EXIT

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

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

# Run script in test directory
run() {
    local script="$1"
    shift
    (cd "$TEST_DIR" && bash "$SCRIPTS/$script" "$@")
}

#######################################
# Work Queue Tests
#######################################

test_work_queue_init() {
    info "Work Queue: Initialize"

    run work-queue.sh init 3 120 >/dev/null 2>&1

    if [[ -f "$TEST_DIR/.claude/work-queue.json" ]]; then
        pass "Work queue created"
    else
        fail "Work queue not created" "file exists" "file missing"
    fi
}

test_work_queue_push_claim() {
    info "Work Queue: Push and claim"

    run work-queue.sh push task-1 "High priority" 1 >/dev/null 2>&1
    run work-queue.sh push task-2 "Medium priority" 5 >/dev/null 2>&1
    run work-queue.sh push task-3 "Low priority" 10 >/dev/null 2>&1

    local count
    count=$(jq '[.tasks[] | select(.status == "pending")] | length' "$TEST_DIR/.claude/work-queue.json")
    if [[ "$count" == "3" ]]; then
        pass "3 tasks pushed"
    else
        fail "Wrong task count" "3" "$count"
    fi

    # Claim should get highest priority (task-1)
    local claimed
    claimed=$(run work-queue.sh claim worker-1)
    local claimed_id
    claimed_id=$(echo "$claimed" | jq -r '.id')
    if [[ "$claimed_id" == "task-1" ]]; then
        pass "Highest priority claimed first"
    else
        fail "Wrong task claimed" "task-1" "$claimed_id"
    fi
}

test_work_queue_complete() {
    info "Work Queue: Complete task"

    run work-queue.sh complete task-1 success >/dev/null 2>&1

    local status
    status=$(jq -r '.tasks[] | select(.id=="task-1") | .status' "$TEST_DIR/.claude/work-queue.json")
    if [[ "$status" == "completed" ]]; then
        pass "Task marked completed"
    else
        fail "Task not completed" "completed" "$status"
    fi
}

test_work_queue_retry() {
    info "Work Queue: Retry on failure"

    # Claim task-2
    run work-queue.sh claim worker-2 >/dev/null 2>&1

    # Fail it
    run work-queue.sh complete task-2 failed >/dev/null 2>&1

    # Should be back in pending with retry count
    local status retry
    status=$(jq -r '.tasks[] | select(.id=="task-2") | .status' "$TEST_DIR/.claude/work-queue.json")
    retry=$(jq -r '.tasks[] | select(.id=="task-2") | .retries' "$TEST_DIR/.claude/work-queue.json")

    if [[ "$status" == "pending" && "$retry" == "1" ]]; then
        pass "Failed task returned to queue with retry count"
    else
        fail "Retry failed" "pending,1" "$status,$retry"
    fi
}

#######################################
# Hierarchy Tests
#######################################

test_hierarchy_create() {
    info "Hierarchy: Create sub-orchestrators"

    run hierarchy.sh create auth "Build authentication" >/dev/null 2>&1
    run hierarchy.sh create payments "Build payments" >/dev/null 2>&1

    if [[ -d "$TEST_DIR/.claude/sub/auth" && -d "$TEST_DIR/.claude/sub/payments" ]]; then
        pass "Sub-orchestrator directories created"
    else
        fail "Directories not created" "auth, payments dirs" "missing"
    fi
}

test_hierarchy_lifecycle() {
    info "Hierarchy: Lifecycle (start, complete)"

    run hierarchy.sh start auth >/dev/null 2>&1

    local status
    status=$(jq -r '.children["auth"].status' "$TEST_DIR/.claude/hierarchy.json")
    if [[ "$status" == "active" ]]; then
        pass "Sub-orchestrator started"
    else
        fail "Sub-orchestrator not started" "active" "$status"
    fi

    run hierarchy.sh complete auth success >/dev/null 2>&1

    status=$(jq -r '.children["auth"].status' "$TEST_DIR/.claude/hierarchy.json")
    if [[ "$status" == "completed" ]]; then
        pass "Sub-orchestrator completed"
    else
        fail "Sub-orchestrator not completed" "completed" "$status"
    fi
}

test_hierarchy_aggregate() {
    info "Hierarchy: Aggregate status"

    local agg
    agg=$(run hierarchy.sh aggregate)

    local completed
    completed=$(echo "$agg" | jq -r '.completed')
    if [[ "$completed" == "1" ]]; then
        pass "Aggregation shows 1 completed"
    else
        fail "Wrong aggregation" "1" "$completed"
    fi
}

#######################################
# Approval Gates Tests
#######################################

test_approval_create() {
    info "Approval Gates: Create gate"

    run approval-gates.sh create deploy "Approve deployment?" task-deploy >/dev/null 2>&1

    if [[ -f "$TEST_DIR/.claude/approval-gates.json" ]]; then
        local status
        status=$(jq -r '.gates["deploy"].status' "$TEST_DIR/.claude/approval-gates.json")
        if [[ "$status" == "pending" ]]; then
            pass "Gate created in pending state"
        else
            fail "Gate wrong status" "pending" "$status"
        fi
    else
        fail "Gates file not created" "file exists" "missing"
    fi
}

test_approval_approve() {
    info "Approval Gates: Approve"

    run approval-gates.sh approve deploy "admin" >/dev/null 2>&1

    local status
    status=$(jq -r '.gates["deploy"].status' "$TEST_DIR/.claude/approval-gates.json")
    if [[ "$status" == "approved" ]]; then
        pass "Gate approved"
    else
        fail "Gate not approved" "approved" "$status"
    fi
}

test_approval_can_proceed() {
    info "Approval Gates: Can proceed"

    local can
    can=$(run approval-gates.sh can-proceed task-deploy)

    if [[ "$can" == "approved" ]]; then
        pass "Can proceed after approval"
    else
        fail "Cannot proceed" "approved" "$can"
    fi
}

#######################################
# Scheduler Tests
#######################################

test_scheduler_deadline() {
    info "Scheduler: Set deadline"

    run scheduler.sh deadline test-task 5m >/dev/null 2>&1

    if [[ -f "$TEST_DIR/.claude/schedule.json" ]]; then
        local has_deadline
        has_deadline=$(jq -r '.tasks["test-task"].deadline_epoch // 0' "$TEST_DIR/.claude/schedule.json")
        if [[ "$has_deadline" -gt 0 ]]; then
            pass "Deadline set"
        else
            fail "Deadline not set" ">0" "$has_deadline"
        fi
    else
        fail "Schedule file not created" "file exists" "missing"
    fi
}

test_scheduler_timeout() {
    info "Scheduler: Set timeout"

    run scheduler.sh timeout test-task 2m >/dev/null 2>&1

    local timeout
    timeout=$(jq -r '.tasks["test-task"].timeout_seconds' "$TEST_DIR/.claude/schedule.json")
    if [[ "$timeout" == "120" ]]; then
        pass "Timeout set to 120s"
    else
        fail "Timeout wrong" "120" "$timeout"
    fi
}

test_scheduler_started() {
    info "Scheduler: Mark started"

    run scheduler.sh started test-task >/dev/null 2>&1

    local started
    started=$(jq -r '.tasks["test-task"].started_at // empty' "$TEST_DIR/.claude/schedule.json")
    if [[ -n "$started" ]]; then
        pass "Start time recorded"
    else
        fail "Start time not recorded" "timestamp" "empty"
    fi
}

test_scheduler_check() {
    info "Scheduler: Check deadline (should be OK)"

    local result
    result=$(run scheduler.sh check-deadline test-task 2>&1 || true)

    if echo "$result" | grep -q "ok"; then
        pass "Deadline check OK"
    else
        fail "Deadline check wrong" "ok" "$result"
    fi
}

#######################################
# Run all tests
#######################################

echo ""
echo "=============================="
echo "Orchestra Plugin Test Suite"
echo "=============================="
echo ""

echo "--- Work Queue ---"
test_work_queue_init
test_work_queue_push_claim
test_work_queue_complete
test_work_queue_retry

echo ""
echo "--- Hierarchy ---"
test_hierarchy_create
test_hierarchy_lifecycle
test_hierarchy_aggregate

echo ""
echo "--- Approval Gates ---"
test_approval_create
test_approval_approve
test_approval_can_proceed

echo ""
echo "--- Scheduler ---"
test_scheduler_deadline
test_scheduler_timeout
test_scheduler_started
test_scheduler_check

echo ""
echo "=============================="
echo "Results: $PASSED passed, $FAILED failed"
echo "=============================="

if [[ $FAILED -gt 0 ]]; then
    exit 1
fi
