-- Paid flow build: when this Mac was last joined (Confirm, a paid Buy, later the Open myPod key),
-- also when it was active already. /v1/status answers it as `joined`, so the app's Sign in sees that
-- the Mac was joined again after a Sign out (the server keeps a signed-out Mac active).
ALTER TABLE macs ADD COLUMN joined_at INTEGER;
