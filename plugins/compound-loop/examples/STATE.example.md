# Project memory · acme-api

<!-- A worked example of a STATE.md after a few compound-loop sessions. -->

## Now
- Hardening checkout: idempotent webhook handling + retry on transient Stripe errors.

## Verified facts
- `prc` column is in dollars, not cents. Verified: `SELECT MIN(prc), MAX(prc) FROM trades` → 1.20–980.50.
- `user_id` joins `auth_users.uid`, NOT `auth_users.id`. Confirmed via failing-then-passing join test.
- Test env uses Stripe sandbox keys; prod uses live keys via `STRIPE_*` env vars.

## General rules
- Auth middleware order must be `rate_limit → jwt → rbac`. Reversing causes intermittent 401s.
- Never `ALTER` a table >1M rows without batching (10k chunks) — 30s statement timeout.
- Time-bucketed metric queries must pass an explicit timezone; the default UTC mismatch is silent.

## Open failures
- `tests/e2e/checkout.spec.ts` flakes ~1 in 50. Hypothesis: webhook arrives mid-assertion.
  Repro: `pnpm test:e2e --grep checkout --repeat 50`.

## Lessons learned
- Stripe webhook tests need `STRIPE_WEBHOOK_SECRET`; skip with a clear message when unset
  rather than failing opaquely.

## Waiting for human
- (none)

## Last session
- 2026-06-24 — verifier PASS on retry logic (`pnpm test` green, 0 fail); distilled the
  middleware-order rule above. Next: add a 2s settle delay to fix the checkout flake.
