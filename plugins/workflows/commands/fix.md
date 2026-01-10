---
description: "Debug and fix issues using sleuth → kraken → arbiter chain"
argument-hint: "<description>"
---

# Fix Workflow

Investigate and resolve bugs, errors, and issues.

## Usage

```
/fix "login fails silently"
/fix "API returns 500 on POST"
/fix hook "pre-commit not running"
```

## Workflow Chain

### Phase 1: Investigation (sleuth)

Spawn the **sleuth** agent to investigate:

```
Use Task tool:
  subagent_type: "sleuth"
  prompt: "Investigate: $DESCRIPTION

  1. Reproduce the issue if possible
  2. Find the root cause
  3. Identify affected code
  4. Report findings with confidence level"
```

**sleuth** will:
- Search for error patterns
- Trace code execution
- Check logs and stack traces
- Identify root cause

### Phase 2: Implementation (kraken)

Once cause is identified, spawn **kraken** to fix:

```
Use Task tool:
  subagent_type: "kraken"
  prompt: "Fix the issue identified by sleuth:

  Root cause: [from sleuth]
  Affected files: [from sleuth]

  Implement the fix following TDD:
  1. Write a failing test that reproduces the bug
  2. Implement the minimal fix
  3. Verify test passes"
```

### Phase 3: Verification (arbiter)

Spawn **arbiter** to verify:

```
Use Task tool:
  subagent_type: "arbiter"
  prompt: "Verify the fix:

  1. Run all related tests
  2. Check for regressions
  3. Verify the original issue is resolved
  4. Report results"
```

## Options

| Option | Effect |
|--------|--------|
| `--dry-run` | Investigate only, don't fix |
| `--no-test` | Skip test verification |
| `--no-commit` | Don't auto-commit the fix |

## Output

After completion, summarize:
- What was wrong (root cause)
- What was fixed (changes made)
- Verification status (tests passing)
- Suggested follow-up (if any)
