// "Update PostHog" (Jason 21:38 JST 12-06): paid accounts apart from beta accounts. Each change of
// an account's paid fact (accounts.paid_at) becomes one PostHog event, with distinct_id = the
// account ID (the ID the app sends as its PostHog person):
//   paid      { amount, currency, $set: { paid: true } }   paid_at was empty and is set now
//   refunded  { reason, $set: { paid: false } }            a full refund or a dispute cleared it
// `amount` is in the currency's smallest unit, as stored. Never sent: the email, a device ID, or
// Stripe's session, payment or event IDs.
// Abuse list: only after a signed Stripe message, or after Bought read the session from Stripe
// itself; one event per change (the change is found in the same D1 statement that makes it, so two
// messages at once give one event); the website events' day cap and failure counts; runs after
// the answer and never throws, so it never changes or slows Stripe's answer.
import { countFailed, defaultDayCap, post, type SiteDeps } from "./siteevents";

export type PaidChange =
  | { account: string; event: "paid"; amount: number; currency: string }
  | { account: string; event: "refunded"; reason: "refund" | "dispute" };

/** Sends one change. Answers what happened, for tests; never throws. */
export async function sendPaidChange(env: Env, change: PaidChange, deps: Pick<SiteDeps, "now" | "fetcher">): Promise<string> {
  try {
    const key = env.POSTHOG_KEY?.trim();
    if (!key || env.TEST_SERVER === "1") return "off";
    const day = new Date(deps.now).toISOString().slice(0, 10);
    const cap = Number(env.SITE_EVENTS_DAY) > 0 ? Number(env.SITE_EVENTS_DAY) : defaultDayCap;
    const counted = await env.DB.prepare(`INSERT INTO site_event_days (day, n) VALUES (?1, 1)
      ON CONFLICT (day) DO UPDATE SET n = n + 1 WHERE n < ?2`).bind(day, cap).run();
    if (!counted.meta.changes) return "full";
    const props = change.event === "paid"
      ? { amount: change.amount, currency: change.currency, $set: { paid: true } }
      : { reason: change.reason, $set: { paid: false } };
    try {
      return await post(env, key, day, change.event, { distinct_id: change.account, ...props }, deps);
    } catch {
      await countFailed(env, day, 0);
      return "failed";
    }
  } catch {
    return "failed";
  }
}
