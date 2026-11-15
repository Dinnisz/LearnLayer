-- What each model call was for, so the admin panel can split usage by subject and
-- by step, show prompt-cache hits, and count model errors.
-- Apply with `npm run migrate` (DATABASE_URL) before deploying the code that writes them.

ALTER TABLE usage_ledger
  ADD COLUMN area text,
  ADD COLUMN route text,
  ADD COLUMN step text,
  ADD COLUMN continuation boolean NOT NULL DEFAULT false,
  ADD COLUMN cached_tokens integer NOT NULL DEFAULT 0;

CREATE INDEX usage_ledger_created ON usage_ledger (created_at);

-- Calls the model service refused or never answered. They cost nothing, so they
-- are not in usage_ledger.
CREATE TABLE model_errors (
  id uuid PRIMARY KEY,
  user_id uuid REFERENCES users (id) ON DELETE CASCADE,
  kind text NOT NULL,
  model text NOT NULL,
  status integer NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX model_errors_created ON model_errors (created_at);
