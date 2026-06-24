# Project memory · acme-api

<!-- Example of the FAILURE path: the verifier rejected 3 times, so the loop escalated
     instead of declaring false success. Compare with STATE.example.md (happy path). -->

## Now
- Migrating `orders` table to partition by month; blocked on a verifier-rejected migration.

## Verified facts
- `orders` has 4.2M rows. Verified: `SELECT count(*) FROM orders`.

## General rules
- Never `ALTER` a table >1M rows without batching — 30s statement timeout.

## Open failures
- Partition migration fails verify. Symptom: `pnpm test:migrate` → 2 failing
  (`orders backfill is idempotent`, `no rows lost`). Hypothesis: backfill double-counts
  rows written during the cutover window. Repro: `pnpm test:migrate --grep partition`.

## Lessons learned
- (pending — nothing distilled this cycle; the change never passed verification)

## Waiting for human
- **Blocked after 3 verify cycles.** The backfill can't be made idempotent without a
  cutover lock, which needs a maintenance window. Tried: (1) `INSERT ... ON CONFLICT DO
  NOTHING` — still races; (2) advisory lock around backfill — deadlocks with the writer;
  (3) shadow table + swap — passes locally but needs ops sign-off for the swap.
  **Need:** a decision on taking a 5-min maintenance window vs. the shadow-table swap.

## Last session
- 2026-06-24 — verifier FAIL ×3 on the partition migration (`pnpm test:migrate` red each
  cycle). Per the 3-cycle cap, escalated rather than shipping. No lesson distilled (correct —
  nothing was verified). Next: get the maintenance-window decision, then retry.
