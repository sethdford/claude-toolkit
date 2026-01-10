# Claude Toolkit

**Modular enhancements for Claude Code** - Use what you need, skip what you don't.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

## Philosophy

> Install one plugin or all of them. Each works independently.

This toolkit extracts the best ideas from three projects:
- **[wave-orchestration](https://github.com/sethdford/wave-orchestration)** - Parallel task execution
- **[claude-code-collab](https://github.com/sethdford/claude-code-collab)** - Multi-instance coordination
- **[Continuous-Claude-v3](https://github.com/sethdford/Continuous-Claude-v3)** - Memory, analysis, workflows

## Installation Tiers

```
┌─────────────────────────────────────────────────────────────────────┐
│  TIER 1: Individual Plugins (Zero Dependencies)                     │
│  ─────────────────────────────────────────────────────────────────  │
│  Install any plugin independently:                                  │
│                                                                     │
│  claude plugin install claude-toolkit/tldr      # Code analysis     │
│  claude plugin install claude-toolkit/memory    # Cross-session     │
│  claude plugin install claude-toolkit/wave      # Parallel exec     │
│  claude plugin install claude-toolkit/workflows # /fix, /build      │
├─────────────────────────────────────────────────────────────────────┤
│  TIER 2: Bundles                                                    │
│  ─────────────────────────────────────────────────────────────────  │
│  claude plugin install claude-toolkit/lite      # tldr + memory     │
│  claude plugin install claude-toolkit/standard  # + workflows       │
│  claude plugin install claude-toolkit/full      # + team coord      │
├─────────────────────────────────────────────────────────────────────┤
│  TIER 3: Team Coordination (Requires Server)                        │
│  ─────────────────────────────────────────────────────────────────  │
│  npm install -g @claude-toolkit/team-server                         │
│  claude-team-server start                                           │
│  claude plugin install claude-toolkit/team                          │
└─────────────────────────────────────────────────────────────────────┘
```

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

### Minimal Setup (5 minutes)

```bash
# Install just TLDR for token savings
git clone https://github.com/sethdford/claude-toolkit.git
claude plugin install ~/claude-toolkit/plugins/tldr
```

### Standard Setup (10 minutes)

```bash
git clone https://github.com/sethdford/claude-toolkit.git
cd claude-toolkit

# Install core plugins
claude plugin install ./plugins/tldr
claude plugin install ./plugins/memory
claude plugin install ./plugins/workflows

# Initialize memory database
./scripts/init-memory.sh
```

### Full Setup (20 minutes)

```bash
git clone https://github.com/sethdford/claude-toolkit.git
cd claude-toolkit

# Install everything
./scripts/install-all.sh

# Start team server (optional)
npm install -g @claude-toolkit/team-server
claude-team-server start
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
│   └── team/                   # Multi-instance coordination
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
- [Anthropic](https://anthropic.com) - Claude Code

---

## License

MIT - See [LICENSE](LICENSE)
