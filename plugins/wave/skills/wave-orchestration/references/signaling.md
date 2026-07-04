# Inter-Agent Signaling

Wave agents can communicate during execution using the signal system.

## Signal Channels

| Channel | Purpose | Use Case |
|---------|---------|----------|
| `progress` | Task progress updates | "50% complete" |
| `discovery` | Share findings | "Found auth code in /src/auth" |
| `claims` | Resource claiming | Prevent edit conflicts |
| `errors` | Error reporting | "Failed to build, missing dep" |
| `custom` | Any custom channel | Application-specific |

## Worker Agent Signal Usage

Include this in worker agent prompts:

```
SIGNALING (optional but helpful):
You can communicate with other agents using signals:

# Report progress (0-100)
SIGNAL_SENDER="$WORKER_NAME" bash .claude/plugins/wave/scripts/signal.sh progress "your-task" 50 "Halfway done"

# Share a discovery
SIGNAL_SENDER="$WORKER_NAME" bash .claude/plugins/wave/scripts/signal.sh discovery "topic" "what you found"

# Claim a file before editing (prevents conflicts)
SIGNAL_SENDER="$WORKER_NAME" bash .claude/plugins/wave/scripts/signal.sh claim "path/to/file.ts"

# Check if file is claimed by another agent
bash .claude/plugins/wave/scripts/signal.sh is-claimed "path/to/file.ts"
```

## Orchestrator Signal Usage

The orchestrator can monitor signals:

```bash
# Get all progress updates
bash scripts/signal.sh read progress

# Get discoveries from all agents
bash scripts/signal.sh read discovery

# Check claimed files
bash scripts/signal.sh read claims

# Get signal statistics
bash scripts/signal.sh stats

# Clear signals for new wave
bash scripts/signal.sh clear
```

## Signal-Aware Worker Template

```python
Task(
    subagent_type="general-purpose",
    description="Signal-aware worker",
    prompt="""CONTEXT: You are a WORKER agent with signaling capabilities.

RULES:
- Complete ONLY your assigned task
- Write results to .claude/wave-outputs/{task_name}.md
- Do NOT spawn sub-agents

SIGNALING:
Before editing files, check if claimed:
  bash .claude/plugins/wave/scripts/signal.sh is-claimed "file/path"

Claim files before editing:
  SIGNAL_SENDER="{task_name}" bash .claude/plugins/wave/scripts/signal.sh claim "file/path"

Report progress:
  SIGNAL_SENDER="{task_name}" bash .claude/plugins/wave/scripts/signal.sh progress "{task_name}" 50 "Halfway"

Share discoveries:
  SIGNAL_SENDER="{task_name}" bash .claude/plugins/wave/scripts/signal.sh discovery "topic" "finding"

TASK:
{task_description}
""",
    model="sonnet",
    run_in_background=True
)
```

## Common Patterns

### Progress Aggregation

Orchestrator reads all progress and shows summary:

```bash
# Get all progress signals
progress=$(bash scripts/signal.sh read progress)

# Parse with jq
echo "$progress" | jq '[.[] | {task: .data.task, percent: .data.percent}] | group_by(.task) | map(last)'
```

### Discovery Aggregation

Collect all discoveries at end of wave:

```bash
discoveries=$(bash scripts/signal.sh read discovery)
echo "$discoveries" | jq '.[] | "[\(.data.topic)]: \(.data.content)"'
```

### Conflict Avoidance

Workers check claims before editing:

```bash
# In worker agent
file="src/config.ts"
claimer=$(bash scripts/signal.sh is-claimed "$file")
if [[ -n "$claimer" ]]; then
    echo "File claimed by $claimer, skipping"
else
    bash scripts/signal.sh claim "$file"
    # Now safe to edit
fi
```

## Signal Lifecycle

1. **Wave Start**: Orchestrator clears signals with `signal.sh clear`
2. **During Wave**: Workers send progress/discovery/claim signals
3. **Wave End**: Orchestrator reads all signals to understand state
4. **Next Wave**: Signals persist, orchestrator can reference them
