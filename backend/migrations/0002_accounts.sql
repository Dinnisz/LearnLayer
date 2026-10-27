-- Accounts that can sign in with more than one provider, web sessions, and the
-- one-time code the Mac app exchanges after the browser login. Apply with the
-- other files: `npm run migrate`.

ALTER TABLE users ADD COLUMN display_name text;

CREATE TABLE identities (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id),
  provider text NOT NULL,
  subject text NOT NULL,
  email text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (provider, subject)
);

CREATE INDEX identities_user ON identities (user_id);

CREATE TABLE web_sessions (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id),
  secret_hash text NOT NULL UNIQUE,
  csrf_token text NOT NULL,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX web_sessions_user ON web_sessions (user_id);

CREATE TABLE oauth_states (
  state_hash text PRIMARY KEY,
  provider text NOT NULL,
  nonce text NOT NULL,
  code_verifier text,
  code_challenge text,
  app_redirect text,
  app_state text,
  next_path text,
  lang text,
  expires_at timestamptz NOT NULL
);

CREATE TABLE app_codes (
  code_hash text PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id),
  code_challenge text NOT NULL,
  redirect_uri text NOT NULL,
  expires_at timestamptz NOT NULL,
  consumed_at timestamptz
);

CREATE TABLE auth_token_uses (
  token_hash text PRIMARY KEY,
  expires_at timestamptz NOT NULL
);
