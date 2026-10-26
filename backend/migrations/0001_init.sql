-- LearnLayer billing and usage. Apply with `npm run migrate` (DATABASE_URL)
-- or paste into the Neon SQL editor. Hyperdrive does not run migrations.

CREATE TABLE users (
  id uuid PRIMARY KEY,
  email text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE email_codes (
  id uuid PRIMARY KEY,
  email text NOT NULL,
  code_hash text NOT NULL,
  expires_at timestamptz NOT NULL,
  attempts integer NOT NULL DEFAULT 0,
  consumed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX email_codes_email_created ON email_codes (email, created_at DESC);

CREATE TABLE devices (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id),
  name text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX devices_user ON devices (user_id);

CREATE TABLE sessions (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id),
  device_id uuid NOT NULL REFERENCES devices (id),
  refresh_hash text NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX sessions_user ON sessions (user_id);

CREATE TABLE subscriptions (
  user_id uuid PRIMARY KEY REFERENCES users (id),
  plan text NOT NULL,
  status text NOT NULL,
  interval text,
  paddle_customer_id text,
  paddle_subscription_id text,
  current_period_end timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX subscriptions_paddle_customer ON subscriptions (paddle_customer_id);
CREATE INDEX subscriptions_paddle_subscription ON subscriptions (paddle_subscription_id);

CREATE TABLE usage_ledger (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id),
  request_id text NOT NULL,
  kind text NOT NULL,
  model text NOT NULL,
  prompt_tokens integer NOT NULL DEFAULT 0,
  completion_tokens integer NOT NULL DEFAULT 0,
  cost_usd_micros bigint NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX usage_ledger_user_created ON usage_ledger (user_id, created_at);

CREATE TABLE paddle_events (
  event_id text PRIMARY KEY,
  type text NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now()
);
