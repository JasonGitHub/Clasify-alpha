-- CLA-214 (Jason "ok" 03:00 JST 12-10): the app's analytics ID (its PostHog person before it pays),
-- sent with POST /v1/open while the app's analytics is on. Replaced at each /v1/open (NULL when the
-- app sends none), never listed and never answered. Only the Join and Stripe events use it.
ALTER TABLE macs ADD COLUMN ph_person TEXT;
