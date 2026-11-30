-- CLA-208: the short-link key that an account came by (Jason's brief and OK, 11-30 21:41 JST).
-- Set once, at confirm, only to a key in link_opens; never overwritten (src/links.ts).
ALTER TABLE accounts ADD COLUMN link TEXT;
-- The key from the activate page waits on the Mac's row until its email is confirmed, then is cleared.
ALTER TABLE macs ADD COLUMN link TEXT;
-- "Email me the link" with a key: the same rule as invite_mails (HMAC of the email, 30 days,
-- deleted at confirm and by the hourly cron).
CREATE TABLE link_mails (
  email_hash TEXT PRIMARY KEY,
  link TEXT NOT NULL,
  at INTEGER NOT NULL
);
-- Requirement 7 (Jason's brief, 11-30): founder and QA accounts. 1 = internal. Nothing in the code
-- sets or reads it yet; the CTO sets it with Jason's OK on the list.
ALTER TABLE accounts ADD COLUMN internal INTEGER NOT NULL DEFAULT 0;
