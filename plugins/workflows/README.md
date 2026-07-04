# Workflows Plugin

**Pre-built development workflows** with 10 task-focused agents.

## Philosophy

Instead of memorizing commands, describe what you want naturally:

```
"Fix the login bug"        → /fix workflow
"Build a user dashboard"   → /build workflow
"Understand this codebase" → /explore workflow
"Review my changes"        → /review workflow
```

## Commands

| Command | Description | Agent Chain |
|---------|-------------|-------------|
| `/workflow` | Interactive router | Guides to right workflow |
| `/fix <description>` | Debug and fix issues | debugger → implementer → tester |
| `/build <description>` | Implement features | planner → implementer → tester |
| `/explore [area]` | Understand codebase | explorer |
| `/review` | Review code changes | reviewer |

## Agents (10)

Each agent has a clear, task-based name:

| Agent | Purpose |
|-------|---------|
| **explorer** | Codebase exploration and understanding |
| **planner** | System design and implementation planning |
| **implementer** | TDD implementation with test-first approach |
| **debugger** | Bug investigation and root cause analysis |
| **tester** | Testing and verification |
| **reviewer** | Code review and quality assessment |
| **researcher** | External research and documentation lookup |
| **orchestrator** | Multi-agent coordination |
| **documenter** | Documentation and technical writing |
| **reporter** | Communication and status reporting |

## Workflow Details

### /fix - Bug Resolution

```
/fix "login fails silently"
/fix hook "pre-commit hook not running"
/fix deps "module not found error"
```

**Chain:**
1. **debugger** - Investigate and diagnose
2. **implementer** - Implement the fix
3. **tester** - Verify with tests

### /build - Feature Implementation

```
/build "user authentication with JWT"
/build greenfield "new dashboard component"
/build brownfield "add caching to existing API"
```

**Modes:**
- `greenfield` - New feature from scratch
- `brownfield` - Modify existing code
- `tdd` - Test-driven development

**Chain:**
1. **planner** - Plan the implementation
2. **implementer** - Build it
3. **tester** - Test it
4. **reviewer** - Review it

### /explore - Codebase Understanding

```
/explore                    # Full codebase overview
/explore auth               # Focus on auth module
/explore --depth deep       # Thorough analysis
```

**Modes:**
- `quick` - Structure overview (~1 min)
- `deep` - Full analysis (~5 min)
- `architecture` - Layer detection

### /review - Code Review

```
/review                     # Review staged changes
/review src/auth            # Review specific directory
/review --security          # Security-focused review
```

## Using Agents Directly

You can spawn agents directly via the Task tool:

```
Use Task tool with subagent_type: "explorer" to explore the auth module
```

## Agent Definitions

All agents are defined in the `agents/` directory with consistent format:

```markdown
---
name: agent-name
model: sonnet  # or opus, haiku
tools: [Read, Write, Bash, ...]
---

# Agent Purpose

What this agent does...

## Instructions

How to accomplish tasks...
```

## Installation

```bash
claude plugin install path/to/claude-toolkit/plugins/workflows
```

## Credits

Agents and workflows extracted from [Continuous-Claude-v3](https://github.com/sethdford/Continuous-Claude-v3).
