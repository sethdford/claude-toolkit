# Orchestra - Unified Claude Code Orchestration

Orchestra combines multiple orchestration primitives into a single, coherent system for coordinating Claude Code instances.

## Features

| Feature | Description | Use Case |
|---------|-------------|----------|
| **DAG** | Dependency-aware task execution | Tasks with prerequisites |
| **Wave** | Parallel agent iteration | Maximum parallelism |
| **Team** | Cross-terminal coordination | Multi-instance collaboration |
| **Signals** | Inter-agent communication | Real-time coordination |

## Quick Start

```bash
# Start an orchestration session
/orchestra "Build a REST API with auth, models, routes, and tests"

# Add tasks with dependencies
$SCRIPT add design "Design API schema"
$SCRIPT add models "Create models" design
$SCRIPT add routes "Build routes" design
$SCRIPT add tests "Write tests" "models,routes"

# Execute
$SCRIPT ready       # → design (no deps)
$SCRIPT start design
# spawn agent...
$SCRIPT complete design
$SCRIPT ready       # → models, routes (deps satisfied)
```

## Modes

Choose your orchestration mode based on your needs:

### DAG Mode (`/orchestra "goal" dag`)
For workflows with complex dependencies:
```
A → B → D
  ↘   ↗
    C
```

### Wave Mode (`/orchestra "goal" wave`)
For parallel iteration without dependencies:
```
Wave 1: [A, B, C] → Wave 2: [D, E] → Complete
```

### Team Mode (`/orchestra "goal" team`)
For coordinating across multiple terminals:
```
Terminal 1 (Lead) ← HTTP → Terminal 2 (Worker)
                  ← HTTP → Terminal 3 (Worker)
```

### Full Mode (`/orchestra "goal"` or `/orchestra "goal" full`)
All features enabled - dependencies, parallelism, team coordination, and signaling.

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                        Orchestra                              │
│  ┌─────────┐  ┌─────────┐  ┌─────────┐  ┌─────────────────┐ │
│  │   DAG   │  │  Wave   │  │  Team   │  │    Signals      │ │
│  │ Engine  │  │  Loop   │  │ Server  │  │  (file-based)   │ │
│  └────┬────┘  └────┬────┘  └────┬────┘  └────────┬────────┘ │
│       └────────────┴────────────┴────────────────┘          │
│                           │                                   │
│              .claude/orchestra-state.json                    │
└─────────────────────────────────────────────────────────────┘
```

## Commands

| Command | Description |
|---------|-------------|
| `/orchestra "goal" [mode]` | Initialize new session |
| `/orchestra status` | Show current status |
| `/orchestra clean` | Clear all state |

## Script Reference

```bash
SCRIPT="${CLAUDE_PLUGIN_ROOT}/scripts/orchestra.sh"

# Initialization
$SCRIPT init "goal" [mode]    # Start session
$SCRIPT clean                  # Clear state

# Task Management
$SCRIPT add ID "name" [deps]   # Add task
$SCRIPT ready                  # List ready tasks
$SCRIPT start ID               # Mark running
$SCRIPT complete ID [result]   # Mark done

# Wave
$SCRIPT next-wave              # Increment wave
$SCRIPT wave-status            # Show wave info

# Team
$SCRIPT team-join NAME [AGENT] # Join team
$SCRIPT broadcast MESSAGE      # Send to team

# Signals
$SCRIPT signal CHANNEL DATA    # Send signal
$SCRIPT signals [CHANNEL]      # Read signals

# Status
$SCRIPT status                 # Full status
$SCRIPT json                   # Raw JSON
$SCRIPT is-complete            # Check if done
```

## Patterns

### Diamond Dependency
```bash
$SCRIPT add a "Start"
$SCRIPT add b "Path B" a
$SCRIPT add c "Path C" a
$SCRIPT add d "Finish" "b,c"
```
Result: A runs first, B and C run in parallel, D waits for both.

### Fan-Out / Fan-In
```bash
# Fan out from A
$SCRIPT add a "Setup"
$SCRIPT add b "Worker 1" a
$SCRIPT add c "Worker 2" a
$SCRIPT add d "Worker 3" a

# Fan in to E
$SCRIPT add e "Combine" "b,c,d"
```

### Progressive Waves
```bash
$SCRIPT next-wave  # Wave 1
# spawn agents for all ready tasks

$SCRIPT next-wave  # Wave 2
# spawn agents for newly ready tasks
```

## Inter-Agent Signaling

Agents can communicate during execution:

```bash
# Worker sends progress
SIGNAL_SENDER="my-task" bash .claude/plugins/wave/scripts/signal.sh \
    progress "my-task" 50 "Halfway done"

# Worker shares discovery
SIGNAL_SENDER="my-task" bash .claude/plugins/wave/scripts/signal.sh \
    discovery "auth-location" "Found in /src/auth/"

# Worker claims file
SIGNAL_SENDER="my-task" bash .claude/plugins/wave/scripts/signal.sh \
    claim "src/config.ts"
```

Orchestrator reads signals:
```bash
$SCRIPT signals progress     # Read progress updates
$SCRIPT signals discovery    # Read discoveries
$SCRIPT signals              # Get stats
```

## Team Coordination

For multi-terminal workflows:

```bash
# Terminal 1 (Lead)
$SCRIPT init "Big project" team
$SCRIPT team-join "project-alpha" "orchestrator"

# Terminal 2 (Worker)
# Uses team plugin to connect
TEAM_NAME=project-alpha AGENT_NAME=worker-1 ...

# Lead broadcasts
$SCRIPT broadcast "Starting phase 2"
```

## Examples

### Example 1: Simple Sequential
```bash
/orchestra "Refactor auth module" dag
$SCRIPT add analyze "Analyze current code"
$SCRIPT add refactor "Refactor code" analyze
$SCRIPT add test "Run tests" refactor
```

### Example 2: Parallel Exploration
```bash
/orchestra "Explore codebase" wave
$SCRIPT add frontend "Explore frontend"
$SCRIPT add backend "Explore backend"
$SCRIPT add infra "Explore infrastructure"
# All run in parallel (no deps)
```

### Example 3: Full Workflow
```bash
/orchestra "Build checkout feature" full

# Design phase
$SCRIPT add design "Design checkout flow"

# Implementation (parallel after design)
$SCRIPT add cart "Build cart component" design
$SCRIPT add payment "Build payment flow" design
$SCRIPT add inventory "Build inventory check" design

# Integration (after all impl)
$SCRIPT add integrate "Integration tests" "cart,payment,inventory"

# Deploy (after integration)
$SCRIPT add deploy "Deploy to staging" integrate
```

## Related Plugins

- **dag** - Standalone DAG orchestration
- **wave** - Standalone wave orchestration with signals
- **team** - Standalone team coordination

Orchestra is the unified layer that combines all three.

## Requirements

- `jq` >= 1.6 (JSON processor)
- Bash >= 3.2 (macOS default works)
