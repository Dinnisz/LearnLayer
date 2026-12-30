-- Problems students report in an explanation: what is wrong, with the question and the solution they were shown,
-- read in the admin panel. The student sends each one by hand; it goes away with the account.
-- Apply with `npm run migrate` (DATABASE_URL) BEFORE deploying the Worker: the account export reads this table.

CREATE TABLE explanation_reports (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('wrong_answer', 'misread', 'unclear', 'figure', 'inappropriate', 'other')),
  details text,
  question text NOT NULL,
  solution text NOT NULL,
  subject text,
  version text,
  platform text,
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz
);
CREATE INDEX explanation_reports_created ON explanation_reports (created_at);
CREATE INDEX explanation_reports_user ON explanation_reports (user_id);
