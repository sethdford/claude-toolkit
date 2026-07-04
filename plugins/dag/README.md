# DAG - Dependency-Aware Task Orchestration

Execute tasks with proper dependency ordering while maximizing parallelism.

## Quick Start

```bash
# Initialize
/dag "Build REST API"

# Or via script directly
bash scripts/dag-engine.sh init "Build REST API"

# Add tasks with dependencies
bash scripts/dag-engine.sh add design "Design schema"
bash scripts/dag-engine.sh add models "Build models" design
bash scripts/dag-engine.sh add routes "Build routes" design
bash scripts/dag-engine.sh add tests "Write tests" "models,routes"

# Check what's ready
bash scripts/dag-engine.sh ready  # → design

# Execute
bash scripts/dag-engine.sh start design
# ... spawn agent ...
bash scripts/dag-engine.sh complete design

bash scripts/dag-engine.sh ready  # → models, routes (parallel!)
```

## Dependency Patterns

### Chain
```
A → B → C → D
```
```bash
dag add a "Step A"
dag add b "Step B" a
dag add c "Step C" b
dag add d "Step D" c
```

### Diamond
```
    ┌→ B ──┐
A ──┤      ├→ D
    └→ C ──┘
```
```bash
dag add a "Start"
dag add b "Path B" a
dag add c "Path C" a
dag add d "Finish" "b,c"
```

### Fan-Out
```
    ┌→ B
A ──┼→ C
    └→ D
```
```bash
dag add a "Setup"
dag add b "Worker 1" a
dag add c "Worker 2" a
dag add d "Worker 3" a
```

## Commands

| Command | Description |
|---------|-------------|
| `init "goal"` | Initialize new DAG |
| `add ID "name" [deps]` | Add task (deps: comma-separated) |
| `start ID` | Mark task as running |
| `complete ID [result]` | Mark task done (success/failed) |
| `ready` | List ready tasks |
| `status` | Show DAG status |
| `graph` | Display task graph |
| `json` | Output raw JSON |
| `clean` | Remove DAG state |
| `is-complete` | Check if done |

## State

State is stored in `.claude/dag-state.json`:

```json
{
  "goal": "Build REST API",
  "tasks": {
    "design": {"name": "Design schema", "status": "completed", "depends_on": []},
    "models": {"name": "Build models", "status": "ready", "depends_on": ["design"]},
    "routes": {"name": "Build routes", "status": "ready", "depends_on": ["design"]},
    "tests": {"name": "Write tests", "status": "pending", "depends_on": ["models", "routes"]}
  }
}
```

## Task States

```
pending → ready → running → completed
                         ↘ failed
```

- **pending**: Waiting for dependencies
- **ready**: All dependencies complete, can run
- **running**: Currently executing
- **completed**: Successfully finished
- **failed**: Execution failed (blocks dependents)

## Requirements

- `jq` >= 1.6 (JSON processor)
- Bash >= 3.2 (macOS default works)
