-- The website's PostHog sends that failed, per UTC day (CTO 12-04, after the first live sends did not
-- show in PostHog): how many, and the last HTTP status (0: no answer, a network error or the timeout).
-- No key, no body, nothing about who.
ALTER TABLE site_event_days ADD COLUMN failed INTEGER NOT NULL DEFAULT 0;
ALTER TABLE site_event_days ADD COLUMN last_status INTEGER;
