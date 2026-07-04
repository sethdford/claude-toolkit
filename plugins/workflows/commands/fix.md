---
description: "Debug and fix issues using debugger → implementer → tester chain"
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

### Phase 1: Investigation (debugger)

Spawn the **debugger** agent to investigate:

```
Use Task tool:
  subagent_type: "debugger"
  prompt: "Investigate: $DESCRIPTION

  1. Reproduce the issue if possible
  2. Find the root cause
  3. Identify affected code
  4. Report findings with confidence level"
```

**debugger** will:
- Search for error patterns
- Trace code execution
- Check logs and stack traces
- Identify root cause

### Phase 2: Implementation (implementer)

Once cause is identified, spawn **implementer** to fix:

```
Use Task tool:
  subagent_type: "implementer"
  prompt: "Fix the issue identified by debugger:

  Root cause: [from debugger]
  Affected files: [from debugger]

  Implement the fix following TDD:
  1. Write a failing test that reproduces the bug
  2. Implement the minimal fix
  3. Verify test passes"
```

### Phase 3: Verification (tester)

Spawn **tester** to verify:

```
Use Task tool:
  subagent_type: "tester"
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
