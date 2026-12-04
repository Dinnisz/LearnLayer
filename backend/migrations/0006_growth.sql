-- Growth: the waitlist and in-app / site feedback, both read in the admin panel.
-- Apply with `npm run migrate` (DATABASE_URL).

CREATE TABLE waitlist (
  id uuid PRIMARY KEY,
  email text NOT NULL UNIQUE,
  source text,
  locale text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX waitlist_created ON waitlist (created_at);

CREATE TABLE feedback (
  id uuid PRIMARY KEY,
  user_id uuid REFERENCES users (id) ON DELETE CASCADE,
  message text NOT NULL,
  rating integer CHECK (rating BETWEEN 1 AND 5),
  context text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX feedback_created ON feedback (created_at);
