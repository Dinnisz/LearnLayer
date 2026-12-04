-- Production readiness: cascading deletes, device revocation, encrypted Memória
-- sync, stored consents, alias-aware free accounts and atomic webhook dedupe.
-- Apply with `npm run migrate` (DATABASE_URL). Not applied automatically.

-- 1. Every row that belongs to a user goes away with the user (GDPR erasure).
ALTER TABLE identities DROP CONSTRAINT IF EXISTS identities_user_id_fkey,
  ADD CONSTRAINT identities_user_id_fkey FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE;
ALTER TABLE devices DROP CONSTRAINT IF EXISTS devices_user_id_fkey,
  ADD CONSTRAINT devices_user_id_fkey FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE;
ALTER TABLE sessions DROP CONSTRAINT IF EXISTS sessions_user_id_fkey,
  ADD CONSTRAINT sessions_user_id_fkey FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE;
ALTER TABLE sessions DROP CONSTRAINT IF EXISTS sessions_device_id_fkey,
  ADD CONSTRAINT sessions_device_id_fkey FOREIGN KEY (device_id) REFERENCES devices (id) ON DELETE CASCADE;
ALTER TABLE web_sessions DROP CONSTRAINT IF EXISTS web_sessions_user_id_fkey,
  ADD CONSTRAINT web_sessions_user_id_fkey FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE;
ALTER TABLE app_codes DROP CONSTRAINT IF EXISTS app_codes_user_id_fkey,
  ADD CONSTRAINT app_codes_user_id_fkey FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE;
ALTER TABLE subscriptions DROP CONSTRAINT IF EXISTS subscriptions_user_id_fkey,
  ADD CONSTRAINT subscriptions_user_id_fkey FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE;
ALTER TABLE usage_ledger DROP CONSTRAINT IF EXISTS usage_ledger_user_id_fkey,
  ADD CONSTRAINT usage_ledger_user_id_fkey FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE;

-- 2. Devices can be listed and revoked; a revoked device's access tokens stop working.
ALTER TABLE devices ADD COLUMN revoked_at timestamptz;
CREATE INDEX sessions_device ON sessions (device_id);

-- 3. Alias-normalised address (gmail dots, +tags) so one mailbox gets one free quota.
ALTER TABLE users ADD COLUMN email_canonical text;
UPDATE users SET email_canonical = lower(email) WHERE email_canonical IS NULL;
CREATE INDEX users_email_canonical ON users (email_canonical);

-- 4. Stored consents: which version of which document, and when.
CREATE TABLE consents (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  document text NOT NULL CHECK (document IN ('terms', 'privacy')),
  version text NOT NULL,
  accepted_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, document, version)
);
CREATE INDEX consents_user ON consents (user_id);

-- 5. Encrypted Memória sync. The server only stores ciphertext: the key never
-- leaves the user's devices. Each device registers a public key; the memory key
-- is stored wrapped (encrypted) for each device, with a key version so it can rotate.
CREATE TABLE memory_device_keys (
  device_id uuid NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  key_version integer NOT NULL,
  public_key text NOT NULL,
  wrapped_key text,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (device_id, key_version)
);
CREATE INDEX memory_device_keys_user ON memory_device_keys (user_id);

CREATE TABLE memory_blobs (
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  blob_id text NOT NULL,
  version bigint NOT NULL,
  key_version integer NOT NULL,
  nonce text NOT NULL,
  ciphertext text NOT NULL,
  device_id uuid REFERENCES devices (id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, blob_id)
);
CREATE INDEX memory_blobs_user_updated ON memory_blobs (user_id, updated_at);

-- 6. Webhook dedupe is claim-first: the row is inserted before the event is applied.
ALTER TABLE paddle_events ADD COLUMN processed_at timestamptz;
UPDATE paddle_events SET processed_at = received_at WHERE processed_at IS NULL;
