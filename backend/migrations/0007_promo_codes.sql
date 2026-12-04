-- Influencer codes: each code is a Paddle discount, and every completed payment that used it
-- is kept so the admin panel can show customers and revenue per code.
-- Apply with `npm run migrate` (DATABASE_URL).

CREATE TABLE promo_codes (
  code text PRIMARY KEY,
  label text NOT NULL,
  percent integer NOT NULL CHECK (percent BETWEEN 1 AND 100),
  months integer CHECK (months BETWEEN 1 AND 24),
  paddle_discount_id text UNIQUE,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- One row per completed Paddle transaction with a code. user_id is cleared, not deleted, when
-- an account is erased, so totals owed to an influencer don't shrink.
CREATE TABLE promo_payments (
  transaction_id text PRIMARY KEY,
  code text NOT NULL REFERENCES promo_codes (code),
  user_id uuid REFERENCES users (id) ON DELETE SET NULL,
  total_cents integer NOT NULL,
  currency text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX promo_payments_code ON promo_payments (code);
