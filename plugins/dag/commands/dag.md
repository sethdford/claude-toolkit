---
name: dag
description: Start DAG-based task orchestration with dependency management
allowed_tools:
  - Bash
  - Task
  - Read
  - Write
  - Glob
arguments:
  - name: goal
    description: The goal to accomplish with dependency-aware orchestration
    required: false
  - name: subcommand
    description: "Subcommand: status, graph, clean, or goal text"
    required: false
---

# DAG Orchestration

You've been asked to manage DAG (Directed Acyclic Graph) orchestration.

## Handle Subcommands

First, check if this is a subcommand:

{{#if (eq args.goal "status")}}
Run: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh status`
{{else if (eq args.goal "graph")}}
Run: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh graph`
{{else if (eq args.goal "clean")}}
Run: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh clean`
{{else if (eq args.goal "help")}}
Show the user how DAG orchestration works:
- `/dag "goal"` - Start a new DAG orchestration
- `/dag status` - Show current DAG status
- `/dag graph` - Display the task dependency graph
- `/dag clean` - Remove DAG state and start fresh
{{else if args.goal}}

## Initialize DAG Orchestration

Goal: **{{args.goal}}**

### Step 1: Plan the Dependency Graph

Before initializing, think through:
1. What tasks are needed to achieve this goal?
2. What are the dependencies between tasks?
3. What can run in parallel?
4. What's the critical path?

### Step 2: Initialize and Add Tasks

```bash
# Initialize
bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh init "{{args.goal}}"

# Add tasks (examples)
bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh add task-1 "First task"
bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh add task-2 "Second task" task-1
bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh add task-3 "Third task" task-1
bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh add task-4 "Final task" "task-2,task-3"
```

### Step 3: Execute Ready Tasks

1. Get ready tasks: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh ready`
2. For each ready task:
   - Mark running: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh start <id>`
   - Spawn a background agent with Task tool
3. When agent completes:
   - Mark complete: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh complete <id>`
4. Repeat until `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh is-complete` returns true

### Agent Spawning Pattern

For each ready task, spawn a worker:

```python
Task(
    subagent_type="general-purpose",
    description="Execute <task-name>",
    prompt="""CONTEXT: You are a WORKER agent in a DAG orchestration.

RULES:
- Complete ONLY this specific task
- Write results to .claude/dag-outputs/<task-id>.md
- Do NOT spawn sub-agents

TASK: <task description>
""",
    model="sonnet",  # or haiku for simple, opus for complex
    run_in_background=True
)
```

### Step 4: Monitor Progress

- Check status: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh status`
- View graph: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/dag-engine.sh graph`

{{else}}

## No Goal Provided

Usage:
- `/dag "Build feature X with proper dependencies"` - Start orchestration
- `/dag status` - Check current DAG status
- `/dag graph` - View dependency graph
- `/dag clean` - Clear DAG state

Example:
```
/dag "Build REST API: design schema, then models and routes in parallel, then tests"
```

{{/if}}
