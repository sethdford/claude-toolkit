---
description: "Resume from a previous session handoff"
argument-hint: "[handoff-id]"
---

# Resume

Resume work from a previous session handoff.

## Usage

```
/resume                    # Resume most recent handoff
/resume auth-work          # Resume specific handoff
/resume list               # List available handoffs
```

## Execute

```bash
# List handoffs
"${CLAUDE_PLUGIN_ROOT}/scripts/memory.sh" handoff --list

# Get specific handoff
"${CLAUDE_PLUGIN_ROOT}/scripts/memory.sh" handoff --get "$ARGUMENTS"
```

## What You Get

When resuming, you receive:
- **Summary**: What was being worked on
- **Status**: Where things left off
- **What was done**: Completed tasks
- **Next steps**: What to do next
- **Open questions**: Unresolved items

## Example Output

```
## Resuming: auth-implementation (2024-01-15)

**Status:** Complete

### What Was Done
- Implemented JWT authentication
- Added refresh token rotation
- Created auth middleware
- Wrote 15 unit tests (all passing)

### Next Steps
1. Deploy to staging
2. Run integration tests
3. Update API documentation

### Open Questions
- Should we add OAuth providers?

---
Ready to continue. What would you like to work on?
```

## List Mode

When using `/resume list`:

```
## Available Handoffs

| ID | Session | Status | Date |
|----|---------|--------|------|
| auth-work | auth-implementation | complete | 2024-01-15 |
| payment-refactor | payment-service | in_progress | 2024-01-14 |
| api-docs | documentation | blocked | 2024-01-12 |

Resume with: /resume <id>
```

## After Resuming

- Read the handoff content
- Recall any relevant learnings: `/recall <topic>`
- Continue from the next steps
