-- Admin panel: an audit trail of every admin action, and per-user quota resets.
-- Apply with `npm run migrate` (DATABASE_URL). Not applied automatically.

-- 1. Who did what to which account, and when. Kept after the account is erased:
-- target_user_id has no foreign key and the row stores no email.
CREATE TABLE admin_actions (
  id uuid PRIMARY KEY,
  admin_user_id uuid,
  target_user_id uuid,
  action text NOT NULL,
  detail jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX admin_actions_target ON admin_actions (target_user_id, created_at DESC);
CREATE INDEX admin_actions_created ON admin_actions (created_at DESC);

-- 2. "Repor quotas": usage before reset_at no longer counts toward the user's caps.
-- The ledger keeps every row, so cost reports are unchanged.
CREATE TABLE quota_resets (
  user_id uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
  reset_at timestamptz NOT NULL
);
