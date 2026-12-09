// CLA-214 (Jason "ok" 02:57 JST 12-10, CTO thread): three steps of the pay funnel go to PostHog,
// with the website events' checks (src/siteevents.ts): off with no key or on the test server, the
// bad-agent test, a limit per network per day, the day cap, failure counts, after the answer, and
// never a throw.
//   join_page_opened  { link, device, country }  the Join page opened from the app: POST /v1/visit
//                                                 { page: "join", code } with a live page code
//   stripe_opened     { from, link, country }    the server made a Checkout session from Join and
//                                                 answered its address: from "join_buy" (the Join
//                                                 page's Buy) or "join_email" (a new email on Join)
//   buy_pressed       { link, device, country }  the website's Buy: POST /v1/buy with no page code
//                                                 and no Device header
// No person (option B): distinct_id is the daily visitor hash, as site_visit. Never sent: the device
// ID or its hash, the page code, the email, Stripe's IDs.
import { countryOf, deviceOf, knownLink, sendSiteEvent, type SiteDeps, type SiteResult } from "./siteevents";

/** The page's link: `link`, or `from` (the key the Join email form sends), only when it was opened today's way. */
const linkOf = (db: D1Database, body: Record<string, unknown>) => knownLink(db, body.link ?? body.from);

/**
 * POST /v1/visit { page: "join", code, link }: `join_page_opened`, only for a live page code. It reads
 * the code and changes nothing, so the page can still use it. Any other code: "bad", nothing sent.
 */
export async function joinPageOpened(env: Env, request: Request, body: Record<string, unknown>, deps: SiteDeps): Promise<SiteResult | "bad"> {
  try {
    if (typeof body.code !== "string" || !body.code || body.code.length > 200) return "bad";
    // deps.hash is SHA-256, the hash that /v1/open keeps of the code (macs.code_hash).
    const live = await env.DB.prepare("SELECT 1 AS k FROM macs WHERE code_hash = ? AND code_expires_at > ?")
      .bind(await deps.hash(body.code), deps.now).first();
    if (!live) return "bad";
    const ua = request.headers.get("User-Agent");
    return await sendSiteEvent(env, request, "join_page_opened",
      { link: await linkOf(env.DB, body), device: deviceOf(ua), country: countryOf(request) }, deps);
  } catch {
    return "failed";
  }
}

/** A Stripe page made from Join and sent to the page: `stripe_opened`. Called once per Checkout session. */
export async function stripeOpened(env: Env, request: Request, from: "join_buy" | "join_email", body: Record<string, unknown>,
  deps: SiteDeps): Promise<SiteResult> {
  try {
    return await sendSiteEvent(env, request, "stripe_opened", { from, link: await linkOf(env.DB, body), country: countryOf(request) }, deps);
  } catch {
    return "failed";
  }
}

/** The website's Buy press: `buy_pressed`, whatever the answer (Stripe, busy or sales off). */
export async function buyPressed(env: Env, request: Request, body: Record<string, unknown>, deps: SiteDeps): Promise<SiteResult> {
  try {
    const ua = request.headers.get("User-Agent");
    return await sendSiteEvent(env, request, "buy_pressed",
      { link: await linkOf(env.DB, body), device: deviceOf(ua), country: countryOf(request) }, deps);
  } catch {
    return "failed";
  }
}
