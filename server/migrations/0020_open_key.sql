-- Paid flow build: the "Open myPod" key of a purchase. The key itself is never stored: it is an HMAC
-- of the Stripe session ID with the Worker secret OPEN_KEY_SECRET, so the server can make it again
-- for the "thank you" page and the mail. Stored: its SHA-256, to find the payment when the app sends it.
ALTER TABLE payments ADD COLUMN key_hash TEXT;
CREATE UNIQUE INDEX payments_key ON payments(key_hash);
