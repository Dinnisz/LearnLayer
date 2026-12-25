-- New accounts per influencer code and day, next to the paying customers of 0007.
-- Only a count: which account came from which code is not kept, so there is nothing to erase or export.
-- Apply with `npm run migrate` (DATABASE_URL). The Worker works without this table: sign-ins are not
-- affected and the admin panel shows no number until it exists.

CREATE TABLE promo_signups (
  code text NOT NULL REFERENCES promo_codes (code),
  day date NOT NULL,
  signups integer NOT NULL DEFAULT 0,
  PRIMARY KEY (code, day)
);
