-- Resend's webhook (src/mailevents.ts): the svix-id of each message that went to PostHog, so a
-- message sent again makes no second event. Rows older than 2 days are deleted at the next message.
CREATE TABLE mail_hook_ids (
  id TEXT PRIMARY KEY,
  day TEXT NOT NULL
);
CREATE INDEX mail_hook_ids_day ON mail_hook_ids(day);
