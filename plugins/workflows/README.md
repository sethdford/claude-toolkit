# Workflows Plugin

**Pre-built development workflows** with 10 consolidated agents.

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
| `/fix <description>` | Debug and fix issues | sleuth → kraken → arbiter |
| `/build <description>` | Implement features | architect → kraken → arbiter |
| `/explore [area]` | Understand codebase | scout |
| `/review` | Review code changes | judge |
| `/refactor <description>` | Safe code transformation | architect → kraken → judge |

## Consolidated Agents (10)

From the original 32 agents in Continuous-Claude, we've consolidated to 10 core agents:

| Agent | Purpose | Original Agents Merged |
|-------|---------|----------------------|
| **scout** | Codebase exploration | scout, pathfinder, research-codebase |
| **oracle** | External research | oracle, liaison |
| **architect** | Planning & design | architect, phoenix, plan-agent, validate-agent |
| **kraken** | Implementation | kraken, spark |
| **arbiter** | Testing & validation | arbiter, atlas |
| **sleuth** | Debugging | sleuth, debug-agent, profiler |
| **judge** | Code review | critic, judge, surveyor, review-agent |
| **maestro** | Orchestration | maestro |
| **scribe** | Documentation | scribe, chronicler |
| **herald** | Communication | herald |

## Workflow Details

### /fix - Bug Resolution

```
/fix "login fails silently"
/fix hook "pre-commit hook not running"
/fix deps "module not found error"
```

**Chain:**
1. **sleuth** - Investigate and diagnose
2. **kraken** - Implement the fix
3. **arbiter** - Verify with tests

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
1. **architect** - Plan the implementation
2. **kraken** - Build it
3. **arbiter** - Test it
4. **judge** - Review it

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
Use Task tool with subagent_type: "scout" to explore the auth module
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
