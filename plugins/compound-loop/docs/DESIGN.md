# compound-loop — Design

## Goal

Make every Claude Code session **compound** — leave the next session smarter — using native
primitives only, with no external orchestrator. The "brain" is plain files (`STATE.md`,
memory, skills) so it works in any local session and can be consumed by other tooling without
a shared runtime.

The mechanism is the five-stage memory progression:
**fail → investigate → verify → distill → consult.** Almost every "agent memory" setup logs
failures (stage 1) and stops. The entire point is enforcing **verify (3) → distill (4)** so
only confirmed, generalized lessons get written.

## Architecture

| Component | Location | Job |
|---|---|---|
| Project state | `STATE.md` (repo root) | Per-project facts/rules/failures/lessons + resume pointer. Stages 1–5. |
| Cross-project memory | user memory dir + `MEMORY.md` | Procedural rules that travel. Auto-loaded each session (budget below). |
| `compound` skill | `skills/compound/SKILL.md` | The loop: consult → work → verify → distill → pointer. Enforces the discipline. |
| `verifier` subagent | `agents/verifier.md` | Independent grader. Runs tests/lint, adversarial, returns PASS/FAIL + evidence. |
| `compound-nightly` skill | `skills/compound-nightly/SKILL.md` | Unattended maintenance: promote verified lessons, keep memory healthy. |

## Data flow

```
task
 └─ Step 0  CONSULT   read STATE.md + relevant memory
 └─ Step 1  WORK      do the task
 └─ Step 2  INVESTIGATE  on failure → log to STATE.md "Open failures" w/ hypothesis + repro
 └─ Step 3  VERIFY    dispatch verifier subagent (max 3 cycles)
                       FAIL → fix, loop  │  3× FAIL → "Waiting for human", stop
                       PASS → continue
 └─ Step 4  DISTILL   write the *generalized* lesson (only after PASS)
                       project fact → STATE.md │ cross-project → memory │ how-to → sharpen a skill
 └─ Step 5  POINTER   update STATE.md "Last session"
```

A **3-cycle cap** bounds the maker↔verifier loop, then it escalates to a human.

## STATE.md schema

Merges the five memory stages with three operational questions (what are we working on / what
did we try + outcome / what's waiting for a human):

`Now` · `Verified facts` · `General rules` · `Open failures` · `Lessons learned` ·
`Waiting for human` · `Last session`.

## Verifier — anti–"Verifier Theater"

Verifier Theater = the verifier approves, then CI/review finds it broken (a verified failure
mode). The mitigations are baked into `agents/verifier.md`:

1. **Runs the checks itself** (tests, lint, typecheck, build) and quotes real output — never
   approves on reading alone.
2. **Adversarial instructions** — its job is to find reasons to reject; bias to FAIL when
   uncertain or unable to run checks.
3. **Strong model** (`model: opus`) for trustworthy unattended use.
4. **No Edit/Write tools** — it reports, it cannot "fix" and thereby rubber-stamp.

## Memory budget

Subagent memory auto-injects only the **first ~200 lines / 25 KB of `MEMORY.md`**. Keep the
index under that; push detail into individual memory files; consolidate when it grows.

## Deliberately rejected (with reasons)

- **Hook-automated / "zero-cost subagent hook" verifier** — no free hook verifier exists;
  verification costs a real subagent (~7× tokens). Verifier stays explicit.
- **Hook-automated distillation every session** — risks noisy/wrong lessons; bad memory
  compounds the error. Distillation is gated on a verifier PASS.
- **Claiming the verifier-subagent is empirically *superior* to self-critique** — framed
  instead as mitigating Verifier Theater, not as proven-better.

## References

- [loop-engineering](https://github.com/cobusgreyling/loop-engineering) — five primitives,
  state file, failure modes; endorsed by Boris Cherny (Head of Claude Code).
- [Official sub-agents docs](https://docs.anthropic.com/en/docs/claude-code/sub-agents) —
  isolation, memory auto-injection (200 lines / 25 KB).
- [Memory tool](https://platform.claude.com/docs/en/agents-and-tools/tool-use/memory-tool) —
  JIT retrieval, client-side.
- [Harness design for long-running apps](https://www.anthropic.com/engineering/harness-design-long-running-apps)
