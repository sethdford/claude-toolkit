# Memory Plugin

**Cross-session learning** - Remember decisions, recall solutions, maintain state.

## What It Does

Claude Code loses context when sessions end or context is compacted. The Memory plugin solves this:

| Problem | Solution |
|---------|----------|
| Forgot what we decided | `/remember` stores decisions |
| Starting fresh each time | `/recall` retrieves relevant learnings |
| Context lost on compact | Auto-handoff preserves state |
| Repeating mistakes | Past failures surface automatically |

## Installation

```bash
# Install the plugin
claude plugin install path/to/claude-toolkit/plugins/memory

# Initialize the SQLite database
/memory-init
```

## Commands

### /remember

Store something for later:

```
/remember "JWT auth requires the secret in .env file"
/remember type=WORKING_SOLUTION "Fixed the race condition by adding a mutex"
/remember type=FAILED_APPROACH "Don't use global state for user sessions"
```

**Learning Types:**

| Type | Use For |
|------|---------|
| `WORKING_SOLUTION` | Fixes that worked |
| `FAILED_APPROACH` | What didn't work (avoid repeating) |
| `ARCHITECTURAL_DECISION` | Design choices and rationale |
| `CODEBASE_PATTERN` | Patterns discovered in code |
| `USER_PREFERENCE` | User's preferred approaches |

### /recall

Retrieve relevant learnings:

```
/recall authentication patterns
/recall error handling
/recall "what did we decide about the API"
```

### /handoff

Create a handoff document when ending a session:

```
/handoff "Completed auth module, tests passing, ready for review"
```

### /resume

Resume from a previous handoff:

```
/resume           # Resume latest
/resume auth-work # Resume specific session
```

## How It Works

### Storage

All data is stored in SQLite at `~/.claude-toolkit/memory.db`:

```sql
-- Learnings table
CREATE TABLE learnings (
  id TEXT PRIMARY KEY,
  type TEXT,           -- WORKING_SOLUTION, FAILED_APPROACH, etc.
  content TEXT,
  context TEXT,
  confidence TEXT,     -- high, medium, low
  session_id TEXT,
  created_at DATETIME,
  embedding BLOB       -- Optional: for semantic search
);

-- Handoffs table
CREATE TABLE handoffs (
  id TEXT PRIMARY KEY,
  session_name TEXT,
  status TEXT,
  content TEXT,
  created_at DATETIME
);
```

### Automatic Features

1. **Memory Awareness Hook**: When you send a message, relevant learnings are automatically surfaced
2. **Pre-Compact Hook**: Before context compaction, state is auto-saved
3. **Session End**: Learnings are extracted from the session

## Hooks

| Hook | Event | What It Does |
|------|-------|--------------|
| `memory-awareness` | UserPromptSubmit | Surfaces relevant learnings |
| `pre-compact-save` | PreCompact | Auto-saves handoff |
| `session-end-extract` | SessionEnd | Extracts learnings |

## Examples

### Starting a Session

```
> /recall this project

Found 3 relevant learnings:
1. [ARCHITECTURAL_DECISION] Using JWT for auth with refresh tokens
2. [WORKING_SOLUTION] Rate limiting fixed by adding Redis cache
3. [CODEBASE_PATTERN] All API routes follow /api/v1/{resource} pattern
```

### During Work

```
> Fixed the authentication bug by checking token expiry first

Claude: Great! Should I remember this solution for future reference?

> Yes, remember it

Claude: Stored: "Fixed auth bug by checking token expiry before validation"
```

### Ending a Session

```
> /handoff "Auth module complete, all tests passing"

Created handoff: auth-work-2024-01-15
- Status: complete
- Files modified: src/auth/*.ts
- Next steps: Deploy to staging

Resume later with: /resume auth-work
```

## Configuration

Create `~/.claude-toolkit/memory.config.json`:

```json
{
  "auto_recall": true,
  "recall_limit": 5,
  "auto_handoff_on_compact": true,
  "embedding_enabled": false
}
```

## Semantic Search (Optional)

For better recall, enable embeddings:

```bash
pip install sentence-transformers

# In config:
{
  "embedding_enabled": true,
  "embedding_model": "all-MiniLM-L6-v2"
}
```

## Credits

Extracted from [Continuous-Claude-v3](https://github.com/sethdford/Continuous-Claude-v3).
