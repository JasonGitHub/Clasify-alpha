-- Paid flow PR 1: Buy from the app unlocks that Mac. One row per payment page that the app asked
-- for: Stripe's Checkout session ID and the SHA-256 of the Mac's device ID (never sent to Stripe).
-- When that session is paid, the webhook or the "thank you" page binds the Mac to the paid account,
-- once (used_at). result: 'bound', 'macs' (the account's Mac limit refused it) or 'off'.
-- Rows older than 3 days are deleted by the hourly run; an older claim never binds.
CREATE TABLE claims (
  session_id TEXT PRIMARY KEY,
  device_hash TEXT NOT NULL,
  at INTEGER NOT NULL,
  used_at INTEGER,
  result TEXT CHECK (result IN ('bound', 'macs', 'off'))
);
CREATE INDEX claims_device ON claims(device_hash, used_at);
CREATE INDEX claims_at ON claims(at);
