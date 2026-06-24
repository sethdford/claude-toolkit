# Claude Toolkit

**Modular enhancements for Claude Code** - Use what you need, skip what you don't.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

## Philosophy

> Install one plugin or all of them. Each works independently.

This toolkit extracts the best ideas from three projects:
- **[wave-orchestration](https://github.com/sethdford/wave-orchestration)** - Parallel task execution
- **[claude-code-collab](https://github.com/sethdford/claude-code-collab)** - Multi-instance coordination
- **[Continuous-Claude-v3](https://github.com/sethdford/Continuous-Claude-v3)** - Memory, analysis, workflows

## Installation

### Quick Install (Recommended)

**Straight from GitHub — no clone needed:**

```bash
claude plugin marketplace add sethdford/claude-toolkit
claude plugin install compound-loop@claude-toolkit   # or any plugin below
# Restart Claude Code to load.
```

**Or clone for local development:**

```bash
# 1. Clone the repository
git clone https://github.com/sethdford/claude-toolkit.git
cd claude-toolkit

# 2. Add as a local marketplace
claude plugin marketplace add .

# 3. Install plugins you want
claude plugin install tldr@claude-toolkit
claude plugin install memory@claude-toolkit
claude plugin install wave@claude-toolkit
claude plugin install workflows@claude-toolkit
claude plugin install team@claude-toolkit
claude plugin install compound-loop@claude-toolkit

# 4. IMPORTANT: Restart Claude Code to load plugins
# Exit current session and start a new one
```

### Installation Tiers

```
┌─────────────────────────────────────────────────────────────────────┐
│  TIER 1: Lite (Memory + Analysis)                                   │
│  ─────────────────────────────────────────────────────────────────  │
│  claude plugin install tldr@claude-toolkit                          │
│  claude plugin install memory@claude-toolkit                        │
├─────────────────────────────────────────────────────────────────────┤
│  TIER 2: Standard (+ Workflows)                                     │
│  ─────────────────────────────────────────────────────────────────  │
│  claude plugin install wave@claude-toolkit                          │
│  claude plugin install workflows@claude-toolkit                     │
├─────────────────────────────────────────────────────────────────────┤
│  TIER 3: Full (+ Team Coordination)                                 │
│  ─────────────────────────────────────────────────────────────────  │
│  claude plugin install team@claude-toolkit                          │
│  python3 packages/team-server/src/server.py  # Run team server      │
└─────────────────────────────────────────────────────────────────────┘
```

> **Note:** After installing plugins, you must restart Claude Code for them to take effect.

---

## Plugins

### tldr - Token-Efficient Code Analysis

**95% token savings** through 5-layer code analysis.

```bash
/tldr structure src/           # Code structure overview
/tldr context auth_handler     # LLM-ready context for a function
/tldr impact process_data      # What calls this function?
/tldr slice file.py func 42    # What affects line 42?
```

| Layer | What It Provides | Tokens |
|-------|------------------|--------|
| L1: AST | Functions, classes, signatures | ~500 |
| L2: Call Graph | Cross-file dependencies | +440 |
| L3: CFG | Control flow, complexity | +110 |
| L4: DFG | Data flow, variable tracking | +130 |
| L5: PDG | Program slicing, impact | +150 |

**Total: ~1,200 tokens vs 23,000 raw = 95% savings**

[Full documentation →](plugins/tldr/README.md)

---

### memory - Cross-Session Learning

Remember and recall across sessions. SQLite-based, no external dependencies.

```bash
/remember "JWT auth requires the secret in .env"
/recall authentication patterns
```

The system also learns automatically from your sessions via the memory-extractor hook.

| Feature | Description |
|---------|-------------|
| Semantic search | Find by meaning, not just keywords |
| Auto-extraction | Learns from your work automatically |
| Session handoffs | Resume where you left off |

[Full documentation →](plugins/memory/README.md)

---

### compound-loop - Self-Improving Loop

Every session leaves the next one **smarter**. A `/compound` skill, an independent `verifier` subagent that runs your tests itself, and a per-project `STATE.md` — enforcing **fail → investigate → verify → distill → consult**.

```bash
/compound-loop:compound          # close out a task: verify, then distill a CONFIRMED lesson
/compound-loop:compound-nightly  # optional unattended maintenance (schedule it nightly)
```

| Feature | Description |
|---------|-------------|
| Independent verifier | Runs tests/lint itself, instructed to reject — defeats "Verifier Theater" |
| Durable STATE.md | Per-project facts, rules, open failures, resume pointer |
| Gated distillation | A lesson is written only after a verifier PASS |
| Travels via memory | Cross-project rules land in `MEMORY.md`, auto-loaded next session |

[Full documentation →](plugins/compound-loop/README.md)

---

### wave - Parallel Task Orchestration

Execute complex tasks through waves of parallel agents.

```bash
/wave "Build REST API with auth, CRUD, and tests"
/wave-status
/cancel-wave
```

```
Wave 1           Wave 2           Wave 3
[Explore] [Plan] [Auth] [CRUD]   [Tests] [Docs]
                                  DONE!
```

| Mode | Description |
|------|-------------|
| `wave` | Iterative parallel (default) |
| `swarm` | All agents work independently |
| `pipeline` | Sequential handoffs |

[Full documentation →](plugins/wave/README.md)

---

### workflows - Development Workflows

Pre-built workflows for common development tasks.

```bash
/workflow              # Interactive router
/fix bug "login fails" # Debug → implement → test → commit
/build feature "..."   # Plan → validate → implement → PR
/explore              # Understand codebase
/review               # Code review
```

Uses 10 consolidated agents (from original 32):

| Agent | Purpose |
|-------|---------|
| scout | Codebase exploration |
| oracle | External research |
| architect | Planning & design |
| kraken | Implementation |
| arbiter | Testing |
| sleuth | Debugging |
| judge | Code review |
| maestro | Orchestration |
| scribe | Documentation |
| herald | Communication |

[Full documentation →](plugins/workflows/README.md)

---

### team - Multi-Instance Coordination

Multiple Claude Code instances working as a team.

```bash
# Terminal 1: Team Lead
/team create "Sprint 1"
/team assign worker-1 "Implement auth"
/team broadcast "Sprint started!"

# Terminal 2: Worker
/team join "Sprint 1"
/team status
/team complete "auth task"
```

**Requires:** `@claude-toolkit/team-server` running locally.

[Full documentation →](plugins/team/README.md)

---

## Quick Start

```bash
# Clone and setup marketplace
git clone https://github.com/sethdford/claude-toolkit.git
cd claude-toolkit
claude plugin marketplace add .

# Install all plugins
claude plugin install tldr@claude-toolkit
claude plugin install memory@claude-toolkit
claude plugin install wave@claude-toolkit
claude plugin install workflows@claude-toolkit
claude plugin install team@claude-toolkit
claude plugin install compound-loop@claude-toolkit

# Initialize memory database
./plugins/memory/scripts/memory.sh init

# RESTART Claude Code, then test:
# /remember "test learning"
# /recall test
# /workflow
```

---

## Architecture

```
claude-toolkit/
├── plugins/                    # Claude Code plugins
│   ├── tldr/                   # Code analysis plugin
│   ├── memory/                 # Cross-session memory
│   ├── wave/                   # Parallel orchestration
│   ├── workflows/              # /fix, /build, /explore
│   ├── team/                   # Multi-instance coordination
│   └── compound-loop/          # Self-improving loop (skill + verifier + STATE.md)
├── packages/                   # Standalone tools
│   ├── tldr-core/              # TLDR CLI (Python)
│   ├── memory-core/            # Memory library (Python)
│   └── team-server/            # Team coordination server (Node.js)
├── agents/                     # Consolidated agent definitions
├── docs/                       # Documentation
├── examples/                   # Example configurations
└── scripts/                    # Installation & setup scripts
```

---

## Credits

This toolkit consolidates work from:

- **wave-orchestration** - Wave pattern, stop hook iteration
- **claude-code-collab** - Task tools, team coordination
- **Continuous-Claude-v3** - TLDR, memory, workflows, agents

Inspired by:
- [Ralph Wiggum Technique](https://ghuntley.com/ralph/) by Geoffrey Huntley
- [obra/superpowers](https://github.com/obra/superpowers) - Agent orchestration patterns
- [loop-engineering](https://github.com/cobusgreyling/loop-engineering) by Cobus Greyling - compound-loop primitives & the "Verifier Theater" failure mode
- [Anthropic](https://anthropic.com) - Claude Code, [sub-agents](https://docs.anthropic.com/en/docs/claude-code/sub-agents) & [memory-tool](https://platform.claude.com/docs/en/agents-and-tools/tool-use/memory-tool) docs

---

## License

MIT - See [LICENSE](LICENSE)
