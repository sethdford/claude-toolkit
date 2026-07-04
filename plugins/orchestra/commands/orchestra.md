---
name: orchestra
description: Unified orchestration - combines DAG dependencies, wave parallelism, team coordination, and inter-agent signaling
allowed_tools:
  - Bash
  - Task
  - Read
  - Write
  - Glob
arguments:
  - name: subcommand
    description: "Subcommand or goal: status, clean, or goal text"
    required: false
  - name: mode
    description: "Mode: dag, wave, team, or full (default: full)"
    required: false
---

# Orchestra - Unified Orchestration

{{#if (eq args.subcommand "status")}}
Show orchestra status:
```bash
bash ${CLAUDE_PLUGIN_ROOT}/scripts/orchestra.sh status
```
{{else if (eq args.subcommand "clean")}}
Clean orchestra state:
```bash
bash ${CLAUDE_PLUGIN_ROOT}/scripts/orchestra.sh clean
```
{{else if (eq args.subcommand "help")}}
## Orchestra Help

**Unified orchestration** combining:
- **DAG**: Dependency management (tasks run when prerequisites complete)
- **Wave**: Parallel iteration (spawn multiple agents at once)
- **Team**: Cross-terminal coordination (sync multiple Claude instances)
- **Signals**: Inter-agent communication (share progress/discoveries)

### Commands
- `/orchestra "goal"` - Start new session (full mode)
- `/orchestra "goal" dag` - Dependency management only
- `/orchestra "goal" wave` - Parallel iteration only
- `/orchestra status` - Show current status
- `/orchestra clean` - Clear all state

### Example
```
/orchestra "Build REST API with auth, routes, and tests"
```
{{else if args.subcommand}}

## Initialize Orchestra Session

**Goal:** {{args.subcommand}}
**Mode:** {{#if args.mode}}{{args.mode}}{{else}}full{{/if}}

### Step 1: Initialize

```bash
bash ${CLAUDE_PLUGIN_ROOT}/scripts/orchestra.sh init "{{args.subcommand}}" {{#if args.mode}}{{args.mode}}{{else}}full{{/if}}
```

### Step 2: Plan Task Graph

Think through:
1. What tasks are needed?
2. What dependencies exist between tasks?
3. What can run in parallel?

### Step 3: Add Tasks

```bash
SCRIPT="${CLAUDE_PLUGIN_ROOT}/scripts/orchestra.sh"

# Example task graph for a feature:
$SCRIPT add design "Design API schema"
$SCRIPT add models "Create data models" design
$SCRIPT add routes "Build API routes" design
$SCRIPT add tests "Write tests" "models,routes"
```

### Step 4: Execute

Loop until complete:
1. Get ready tasks: `$SCRIPT ready`
2. Mark as running: `$SCRIPT start <task-id>`
3. Spawn worker agents (with Task tool, run_in_background=True)
4. When agents complete: `$SCRIPT complete <task-id>`
5. Check progress: `$SCRIPT status`

### Worker Agent Template

```python
Task(
    subagent_type="general-purpose",
    description="Execute <task-name>",
    prompt="""CONTEXT: You are a WORKER in an orchestrated workflow.

RULES:
- Complete ONLY this task
- Write results to .claude/orchestra-outputs/<task-id>.md
- Do NOT spawn sub-agents

TASK: <description>
""",
    model="sonnet",
    run_in_background=True
)
```

### Step 5: Complete

When `$SCRIPT is-complete` returns true, report final status.

{{else}}

## Orchestra - Unified Orchestration

No goal provided. Usage:

```
/orchestra "Your goal here"           # Full mode (all features)
/orchestra "Your goal" dag            # Dependencies only
/orchestra "Your goal" wave           # Parallel iteration only
/orchestra "Your goal" team           # Cross-terminal only
/orchestra status                     # Show current status
/orchestra clean                      # Clear state
```

### Available Modes

| Mode | Features | Best For |
|------|----------|----------|
| `dag` | Dependency management | Sequential with branching |
| `wave` | Parallel iteration | Many independent tasks |
| `team` | Cross-terminal | Multi-instance coordination |
| `full` | All of the above | Complex workflows |

### Example

```
/orchestra "Build e-commerce checkout with validation, payment, inventory, and confirmation"
```

This will:
1. Initialize with all features enabled
2. Guide you through adding tasks with dependencies
3. Execute with maximum parallelism while respecting dependencies
4. Use signals for inter-agent coordination

{{/if}}
