-- The website's events to PostHog (Jason 02:26-02:27 JST 12-04: "i prefer our data go to posthog").
-- Limits only, nothing about who: events per network per kind per UTC day (a SHA-256 of the network
-- with that day's random salt, vote_salts), and all events per UTC day. Rows older than 2 days are
-- deleted at the next event (src/siteevents.ts).
CREATE TABLE site_event_tries (
  net_hash TEXT NOT NULL,
  kind TEXT NOT NULL,
  day TEXT NOT NULL,
  n INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (net_hash, kind, day)
);
CREATE INDEX site_event_tries_day ON site_event_tries(day);
CREATE TABLE site_event_days (
  day TEXT PRIMARY KEY,
  n INTEGER NOT NULL DEFAULT 0
);
