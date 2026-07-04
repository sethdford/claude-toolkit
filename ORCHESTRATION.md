# Claude Code Orchestration Guide

This toolkit provides multiple orchestration primitives that can be used independently or combined.

## Overview

| Plugin | Purpose | State | Best For |
|--------|---------|-------|----------|
| **dag** | Dependency management | `.claude/dag-state.json` | Tasks with prerequisites |
| **wave** | Parallel iteration | `.claude/wave-state.local.md` | Many independent tasks |
| **team** | Cross-terminal | HTTP server + SQLite | Multi-instance coordination |
| **orchestra** | Unified layer | `.claude/orchestra-state.json` | Complex workflows |

## Quick Comparison

### When to use DAG
```
Task A must complete before B and C can start.
B and C can run in parallel.
D waits for both B and C.
```
→ Use `/dag "goal"`

### When to use Wave
```
I have 10 independent exploration tasks.
Run them all in parallel.
Iterate if any fail.
```
→ Use `/wave "goal"`

### When to use Team
```
I have 3 terminal windows.
One should be the lead, others are workers.
They need to coordinate in real-time.
```
→ Use `/team` (requires team server)

### When to use Orchestra
```
I need dependencies AND parallelism AND signaling.
Maybe team coordination too.
Give me everything.
```
→ Use `/orchestra "goal" full`

## Feature Matrix

| Feature | DAG | Wave | Team | Orchestra |
|---------|-----|------|------|-----------|
| Task dependencies | ✅ | ❌ | ❌ | ✅ |
| Parallel execution | ✅ | ✅ | ✅ | ✅ |
| Iteration loop | ❌ | ✅ | ❌ | ✅ |
| Cross-terminal | ❌ | ❌ | ✅ | ✅ |
| Inter-agent signals | ❌ | ✅ | ✅ | ✅ |
| File conflict prevention | ❌ | ✅ | ✅ | ✅ |
| No external deps | ✅ | ✅ | ❌ | ✅* |

*Orchestra works without team server, just disables team features.

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                          User                                    │
│            /dag  /wave  /team  /orchestra                       │
└──────────────────────────┬──────────────────────────────────────┘
                           │
┌──────────────────────────┼──────────────────────────────────────┐
│                    Orchestra Layer                               │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌───────────────┐   │
│  │   DAG    │  │   Wave   │  │   Team   │  │   Signals     │   │
│  │  Engine  │  │   Loop   │  │  Server  │  │  (file-based) │   │
│  └────┬─────┘  └────┬─────┘  └────┬─────┘  └───────┬───────┘   │
│       │             │             │                │            │
│       └─────────────┼─────────────┼────────────────┘            │
│                     │             │                              │
│           .claude/  │             │ HTTP                        │
│           (files)   │             │                              │
└─────────────────────┼─────────────┼─────────────────────────────┘
                      │             │
                      │    ┌────────┴────────┐
                      │    │   Team Server   │
                      │    │ (Node.js/SQLite)│
                      │    └─────────────────┘
                      │
              ┌───────┴───────┐
              │ Worker Agents │
              │   (Task tool) │
              └───────────────┘
```

## Orchestration Patterns

### 1. Sequential Chain (DAG)
```bash
/dag "Refactor auth module"
dag add analyze "Analyze code"
dag add refactor "Refactor" analyze
dag add test "Test" refactor
dag add deploy "Deploy" test
```

### 2. Parallel Exploration (Wave)
```bash
/wave "Explore codebase architecture"
# Wave spawns multiple explore agents in parallel
# Results collected in .claude/wave-outputs/
```

### 3. Diamond Dependency (DAG)
```bash
dag add setup "Setup"
dag add frontend "Frontend" setup
dag add backend "Backend" setup
dag add integrate "Integrate" "frontend,backend"
```

### 4. Multi-Terminal Coordination (Team)
```bash
# Terminal 1 (Lead)
/team join my-project lead

# Terminal 2 (Worker)
/team join my-project worker

# Lead assigns tasks
team_assign worker-1 "Build auth routes"
```

### 5. Full Orchestration (Orchestra)
```bash
/orchestra "Build checkout feature" full
orchestra add design "Design flow"
orchestra add cart "Cart component" design
orchestra add payment "Payment flow" design
orchestra add inventory "Inventory check" design
orchestra add integrate "Integration" "cart,payment,inventory"
```

## Inter-Agent Communication

Agents can communicate during execution:

```bash
# Send progress update
SIGNAL_SENDER="my-task" bash .claude/plugins/wave/scripts/signal.sh \
    progress "my-task" 75 "Almost done"

# Share a discovery
SIGNAL_SENDER="my-task" bash .claude/plugins/wave/scripts/signal.sh \
    discovery "config-location" "Config is in /src/config.ts"

# Claim a file (prevent conflicts)
SIGNAL_SENDER="my-task" bash .claude/plugins/wave/scripts/signal.sh \
    claim "src/api/routes.ts"

# Check if claimed
bash .claude/plugins/wave/scripts/signal.sh is-claimed "src/api/routes.ts"
```

## Best Practices

### 1. Choose the Right Tool
- Simple dependencies → DAG
- Pure parallelism → Wave
- Multi-terminal → Team
- Everything → Orchestra

### 2. Keep Tasks Focused
- Each task should do ONE thing
- 5-10 minute tasks are ideal
- Too granular = overhead
- Too large = no parallelism benefit

### 3. Use Signals for Coordination
- Claim files before editing
- Share discoveries across agents
- Report progress for visibility

### 4. Handle Failures
- Failed tasks block dependents (DAG)
- Retry with clearer instructions
- Don't ignore failures

### 5. Clean Up State
- `/dag clean` after completion
- `/wave-clean` after waves
- `/orchestra clean` to reset

## Troubleshooting

### "Task not ready"
Dependencies haven't completed. Check `dag status` or `orchestra status`.

### "Team server not available"
Start the team server: `cd ~/Downloads/claude-code-collab && node server.js`

### "Agents failing"
1. Check agent output files in `.claude/*/outputs/`
2. Ensure tools are approved
3. Simplify task scope

### "State file corrupted"
Run the appropriate clean command and restart.

## Advanced Features

The orchestra plugin includes enterprise-grade orchestration features:

### Work Stealing Queue
Agents pull work dynamically - fast agents get more work automatically.

```bash
# Initialize queue with retry settings
bash scripts/work-queue.sh init 3 300  # 3 retries, 300s claim timeout

# Push tasks with priorities (1=highest)
bash scripts/work-queue.sh push task-1 "High priority" 1
bash scripts/work-queue.sh push task-2 "Normal priority" 5

# Worker claims next available task
task=$(bash scripts/work-queue.sh claim worker-1)

# Complete task (auto-retries on failure)
bash scripts/work-queue.sh complete task-1 success
```

### Hierarchical Orchestration
Break large problems into sub-orchestrators with isolated state.

```bash
# Create sub-orchestrators
bash scripts/hierarchy.sh create auth "Build authentication"
bash scripts/hierarchy.sh create payments "Build payments"

# Each gets isolated directory
# .claude/sub/auth/orchestra-state.json

# Track progress
bash scripts/hierarchy.sh aggregate
bash scripts/hierarchy.sh tree
```

### Human Approval Gates
Block execution until human approval for critical phases.

```bash
# Create gate
bash scripts/approval-gates.sh create deploy "Deploy to prod?" "task-deploy"

# Check if task can proceed
bash scripts/approval-gates.sh can-proceed task-deploy

# User approves
bash scripts/approval-gates.sh approve deploy "admin"

# Or rejects
bash scripts/approval-gates.sh reject deploy "Tests failing"
```

### Time-Based Scheduling
Deadlines, timeouts, and delayed starts.

```bash
# Set deadline (30 minutes from now)
bash scripts/scheduler.sh deadline task-1 30m

# Set execution timeout (kill if running >5 minutes)
bash scripts/scheduler.sh timeout task-1 5m

# Delay start (wait 10 minutes before starting)
bash scripts/scheduler.sh delay task-2 10m

# Check deadline
bash scripts/scheduler.sh check-deadline task-1

# List overdue tasks
bash scripts/scheduler.sh overdue
```

### Automatic Retry
Work queue includes automatic retry with configurable limits.

```bash
# Configure retries during init
bash scripts/work-queue.sh init 5 600  # 5 retries max

# Failed tasks auto-return to queue
bash scripts/work-queue.sh complete task-1 failed
# Task will be available for retry until max_retries exceeded
```

## Advanced Agents

| Agent | Purpose | Features |
|-------|---------|----------|
| **conductor** | Basic unified orchestration | DAG + Wave + Signals |
| **maestro** | Enterprise orchestration | All features + work stealing + hierarchy + gates + scheduling |

Use `maestro` for complex enterprise workflows with approval gates, deadlines, and hierarchical decomposition.
