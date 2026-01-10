# TLDR Plugin

**95% token savings** through 5-layer code analysis.

## What It Does

Instead of reading raw source files (23,000+ tokens for a medium file), TLDR provides structured summaries:

```
Layer 1: AST         → ~500 tokens  (signatures, imports, classes)
Layer 2: Call Graph  → +440 tokens  (cross-file relationships)
Layer 3: CFG         → +110 tokens  (control flow, complexity)
Layer 4: DFG         → +130 tokens  (data flow, variables)
Layer 5: PDG         → +150 tokens  (program slicing)
────────────────────────────────────────────────────────
Total: ~1,200 tokens vs 23,000 raw = 95% savings
```

## Installation

```bash
# Install the plugin
claude plugin install path/to/claude-toolkit/plugins/tldr

# Install the TLDR CLI tool
pip install tldr-code
```

## Commands

| Command | Description |
|---------|-------------|
| `/tldr tree src/` | Show file structure |
| `/tldr structure src/ --lang python` | Code structure overview |
| `/tldr context main --project src/` | LLM-ready function context |
| `/tldr impact func_name src/` | Who calls this function? |
| `/tldr slice file.py func 42` | What affects line 42? |
| `/tldr dead src/` | Find unused code |
| `/tldr arch src/` | Detect architectural layers |

## Hooks

### Read Enforcer

When you try to read a large code file, the `tldr-read-enforcer` hook will suggest using TLDR first:

```
Reading auth_handler.py (847 lines)...

**TLDR Suggestion:** Consider using:
  tldr structure auth_handler.py --lang python
  tldr context handle_login --project .
```

## Workflow Examples

### Exploring a New Codebase

```bash
tldr tree src/                          # File structure
tldr structure src/ --lang python       # Code overview
tldr context main --project src/        # Entry point context
```

### Before Refactoring

```bash
tldr impact old_function src/           # Who calls it?
tldr cfg src/module.py old_function     # Complexity analysis
tldr slice src/module.py old_function 42 --direction forward  # What breaks?
```

### Debugging

```bash
tldr slice src/payment.py process 127 --direction backward  # What affects line 127?
tldr dfg src/payment.py process         # Track data flow
```

## Language Support

| Language | AST | Call Graph | CFG | DFG | PDG |
|----------|-----|------------|-----|-----|-----|
| Python | Full | Full | Full | Full | Full |
| TypeScript | Full | Full | Full | Basic | Basic |
| Go | Full | Full | Basic | Basic | - |
| Rust | Full | Full | Basic | Basic | - |

## Credits

Extracted from [Continuous-Claude-v3](https://github.com/sethdford/Continuous-Claude-v3).
