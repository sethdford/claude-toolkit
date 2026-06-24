# compound-loop

A **self-improving loop** for Claude Code. Most sessions start from zero. This makes each one
leave the next one smarter — every run distills a verified lesson, every state file
accumulates, the model stays the same while the environment around it sharpens.

It ships three things:

| Component | What it does |
|---|---|
| **`/compound` skill** | The loop itself: consult memory → do the work → verify → distill → write a resume pointer. Enforces the discipline. |
| **`verifier` subagent** | An independent grader that **runs your tests/lint itself** and is instructed to reject. Defeats "Verifier Theater" (the verifier that says "looks good" and is then wrong). |
| **`compound-nightly` skill** | Optional unattended maintenance — promote verified lessons to rules, keep `MEMORY.md` healthy. Schedule it nightly. |

Plus a drop-in `STATE.template.md` for per-project memory.

## The idea

Self-improving ≠ self-learning. The model's weights don't change. What compounds is the
**system around it**: a durable `STATE.md`, a confirmed-lessons memory, and a verify step that
gates what gets written. The loop is the five-stage progression:

```
fail → investigate → verify → distill → consult
```

Most "agent memory" setups log failures (stage 1) and stop. The whole point here is enforcing
**verify (3) → distill (4)**: nothing becomes a "rule" until an independent verifier confirmed
it and you generalized it.

## Install

```
/plugin marketplace add sethdford/claude-toolkit
/plugin install compound-loop@claude-toolkit
```

## Use

Finish a non-trivial task, then:

```
/compound-loop:compound
```

It reads `STATE.md` (creates one from the template if missing), finishes the work, dispatches
the `verifier` to actually run your checks, and only writes a lesson once the verifier passes.
After 3 failed verify cycles it stops and records what's blocked under **Waiting for human** —
it won't declare false success.

### Nightly (optional)

Schedule the `compound-nightly` skill to run unattended (Claude Code scheduled tasks or
`/schedule`), e.g. cron `41 3 * * *`. It promotes verified lessons and keeps memory under the
~200-line / 25 KB auto-load budget. It is strictly local: no source edits, no pushes, no
messages.

To set it up, `/schedule` it as a recurring task (e.g. daily around 3:41 AM), or just run
`/compound-loop:compound-nightly` by hand whenever `MEMORY.md` grows. It needs no setup to use
the plugin — it's purely optional maintenance.

## What it deliberately avoids

- **No hook-based "free" verifier** — real verification costs a real subagent; there is no
  zero-cost hook verifier. The verifier stays explicit.
- **No auto-distillation every session** — bad memory compounds errors. Distillation is gated
  on a verifier PASS.
- **No overclaiming** — independent verification is framed as mitigating *Verifier Theater*,
  not as empirically "superior" to self-critique.

## First run

After install, **restart Claude Code** (Cmd+Q, then reopen — plugins load at startup), then in any project:

```
/compound-loop:compound
```

If no `STATE.md` exists, the skill creates one from the bundled
[`STATE.template.md`](skills/compound/STATE.template.md). The verify step dispatches the
`verifier` subagent, which runs your project's tests/lint and returns PASS/FAIL with evidence.
Nothing is written to memory until it passes. See a filled-in example in
[`examples/STATE.example.md`](examples/STATE.example.md), and the failure/escalation path in
[`examples/STATE.example-blocked.md`](examples/STATE.example-blocked.md).

## Local copy vs. plugin

The skill and agent are plain files, so you can also keep a personal copy under
`~/.claude/skills/` and `~/.claude/agents/` (invoked as `/compound` and the `verifier` agent).
The plugin's versions are namespaced (`/compound-loop:compound`, `/compound-loop:compound-nightly`),
so the two **coexist without colliding**. Pick one as your source of truth to avoid drift —
most people just install the plugin.

## Uninstall

```
/plugin uninstall compound-loop@claude-toolkit
```

## Credits

Patterns adapted from [`cobusgreyling/loop-engineering`](https://github.com/cobusgreyling/loop-engineering)
(five primitives, state file, the Verifier-Theater failure mode; endorsed by Boris Cherny,
Head of Claude Code) and Anthropic's official
[sub-agents](https://docs.anthropic.com/en/docs/claude-code/sub-agents) and
[memory-tool](https://platform.claude.com/docs/en/agents-and-tools/tool-use/memory-tool) docs.
See [`docs/DESIGN.md`](docs/DESIGN.md) for the full design and the research behind it.

MIT © sethdford
