# WARP.md

This file provides guidance to WARP (warp.dev) when working with code in this repository.

## Overview

Claude Toolkit is a modular enhancement system for Claude Code. It provides 5 independent plugins:
- **tldr**: Token-efficient code analysis (95% savings via 5-layer AST/CFG/DFG/PDG analysis)
- **memory**: Cross-session learning with SQLite-backed storage
- **wave**: Parallel task orchestration via waves of background agents
- **workflows**: Pre-built development workflows (/fix, /build, /explore, /review)
- **team**: Multi-instance Claude Code coordination via MCP server

## Commands

### Testing
```bash
# Run full E2E test suite (72 tests)
./scripts/e2e-test.sh

# Test team server Python syntax
python3 -m py_compile packages/team-server/src/server.py

# Run team server tests
cd packages/team-server && python3 -m pytest src/
```

### Installation Scripts
```bash
./scripts/install-lite.sh      # tldr + memory
./scripts/install-standard.sh  # + wave + workflows  
./scripts/install-full.sh      # + team
```

### Memory Plugin
```bash
./plugins/memory/scripts/memory.sh init     # Initialize SQLite database
./plugins/memory/scripts/memory.sh store --type "TYPE" --content "content"
./plugins/memory/scripts/memory.sh recall --query "search"
./plugins/memory/scripts/memory.sh handoff --summary "session summary"
./plugins/memory/scripts/memory.sh handoff --list
```

### Wave Plugin
```bash
./plugins/wave/scripts/preflight-check.sh   # Verify jq, perl, .claude/ writable
./plugins/wave/scripts/setup-wave.sh        # Initialize wave state
./plugins/wave/scripts/wave-status.sh       # Check iteration status
./plugins/wave/scripts/cancel-wave.sh       # Stop orchestration
```

### Team Server
```bash
python3 packages/team-server/src/server.py  # Start MCP server on localhost:3847
```

## Architecture

### Plugin Structure
Each plugin follows this structure:
```
plugins/{name}/
├── .claude-plugin/
│   └── plugin.json        # Plugin manifest (name, description, version)
├── commands/              # Slash command definitions (markdown)
├── agents/                # Agent prompt definitions (markdown with YAML frontmatter)
├── hooks/                 # Event hooks (hooks.json + shell scripts)
├── scripts/               # Shell scripts for plugin functionality
├── skills/                # Skill definitions with reference patterns
└── README.md
```

### Key Integration Points

**Wave Orchestration Flow:**
1. `/wave "goal"` → `setup-wave.sh` creates `.claude/wave-state.local.md`
2. Claude spawns background agents via Task tool with `run_in_background=True`
3. Agents write results to `.claude/wave-outputs/`
4. `stop-hook.sh` intercepts completion, checks for `<wave-complete>DONE</wave-complete>`
5. If not complete: increment iteration and continue; if complete: cleanup and exit

**Memory System:**
- SQLite database at `~/.claude-toolkit/memory.db`
- Tables: `learnings` (with optional embeddings for semantic search), `handoffs`
- Hooks: `memory-awareness` (UserPromptSubmit), `pre-compact-save` (PreCompact), `session-end-extract` (SessionEnd)

**Team Server (MCP):**
- Python server exposing 6 tools: `team_status`, `team_broadcast`, `team_tasks`, `team_assign`, `team_complete`, `team_claim`
- SQLite at `~/.claude-toolkit/team.db` for teams, tasks, messages, file claims
- Instances coordinate via environment variables: `CLAUDE_TEAM_NAME`, `CLAUDE_TEAM_ROLE`, `CLAUDE_TEAM_AGENT`

### Workflows Plugin Agents (10 total)
| Agent | Purpose |
|-------|---------|
| scout | Codebase exploration |
| oracle | External research |
| architect | Planning & design |
| kraken | Implementation |
| arbiter | Testing & validation |
| sleuth | Debugging |
| judge | Code review |
| maestro | Orchestration |
| scribe | Documentation |
| herald | Communication |

Agent definitions use markdown with YAML frontmatter specifying `name`, `model` (sonnet/opus/haiku), and `tools`.

## Data Storage

- Memory database: `~/.claude-toolkit/memory.db`
- Team database: `~/.claude-toolkit/team.db`
- Memory config: `~/.claude-toolkit/memory.config.json`
- Wave state: `.claude/wave-state.local.md` (per-project)
- Wave outputs: `.claude/wave-outputs/` (per-project)
