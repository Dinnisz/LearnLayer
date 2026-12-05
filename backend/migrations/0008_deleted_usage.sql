-- Ronda 2, M1: erasing an account must not give the same mailbox a fresh free month.
-- When an account is erased, what it spent this month is copied here without the user: only a SHA-256 of the
-- canonical address (see backend/src/email.ts, mailboxKey), the cost and the time. The free quota of a later
-- account with the same address counts these rows too. Rows from before the current month are no longer read
-- and are dropped on each erase.
-- Apply with `npm run migrate` (DATABASE_URL) BEFORE deploying the Worker that reads this table.

CREATE TABLE deleted_usage (
  id bigserial PRIMARY KEY,
  mailbox_hash text NOT NULL,
  cost_usd_micros bigint NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL
);
CREATE INDEX deleted_usage_mailbox_created ON deleted_usage (mailbox_hash, created_at);
