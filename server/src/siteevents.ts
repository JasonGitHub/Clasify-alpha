// Step 1 of "all our data in PostHog" (Jason 02:26-02:27 JST 12-04): the website's counts go to
// PostHog as three events, nothing else:
//   site_visit        { page, link, device, country }  POST /v1/visit from the page script, never the HTML GET
//   link_open         { link, country }                 a short-link redirect (/hn, /r/<name>)
//   download_pressed  { link, device, country }         POST /v1/download from a Download press
// `link` is a short-link key that has an open counted today's way (link_opens), else "direct".
// Never sent: email, device ID, IP, user agent text or free text. The visitor is a SHA-256 of the
// network and the user agent with that day's random salt, so one day cannot be joined to the next.
// The D1 counts (link_opens, link_downloads) stay as they are.
// CLA-214 adds three pay-funnel events with the same checks: src/joinevents.ts.
import { linkFrom } from "./links";
import { network } from "./vote";

export type SiteEventName = "site_visit" | "link_open" | "download_pressed" | "join_page_opened" | "stripe_opened" | "buy_pressed";

/** The pages that send `site_visit`. */
export const sitePages = ["beta", "home", "activate", "launch", "iphone"] as const;

/** Events per network per kind per UTC day. Past it, the event is dropped. */
export const perNetworkDay: Record<SiteEventName, number> = {
  site_visit: 30, link_open: 30, download_pressed: 10, join_page_opened: 10, stripe_opened: 10, buy_pressed: 10,
};

/** All events per UTC day when SITE_EVENTS_DAY is not set: 30 days of it stay under 1M events a month. */
export const defaultDayCap = 30_000;

/** PostHog's batch endpoint, US cloud (the app's, project "myPod"). */
export const posthogHost = "https://us.i.posthog.com/batch/";

/** The longest a send may take. It runs after the answer, so no page waits for it. */
export const sendTimeout = 3_000;

/** An empty user agent, or one that names a tool, a headless browser, a crawler or a monitor. */
export function toolAgent(ua: string | null): boolean {
  const text = (ua ?? "").trim();
  return !text || /curl|wget|python|go-http|headless|bot|crawl|spider|preview|scanner|watch|monitor|\(compatible;/i.test(text);
}

/**
 * Step 1 of the fixed bot test (memory "bot-test", Jason 11-25): a user agent that is empty, a tool,
 * headless, a crawler or monitor, a "(compatible; ...)" tool, or a very old Apple OS.
 */
export function badAgent(ua: string | null): boolean {
  const text = (ua ?? "").trim();
  if (toolAgent(text)) return true;
  if (/iPhone OS 1[0-5]_/.test(text)) return true;
  if (/Mac OS X 10_1[0-4](_|\))/.test(text)) return true;
  return false;
}

/** mac, phone (iPhone, iPad, iPod, Android, any "Mobile") or other. An iPad in desktop mode says Macintosh: mac. */
export function deviceOf(ua: string | null): "mac" | "phone" | "other" {
  const text = ua ?? "";
  if (/iPhone|iPad|iPod|Android|Mobile/i.test(text)) return "phone";
  if (/Macintosh|Mac OS X/.test(text)) return "mac";
  return "other";
}

/** Cloudflare's two-letter country of the request, or "unknown". */
export function countryOf(request: Request): string {
  const country = (request as Request & { cf?: { country?: unknown } }).cf?.country;
  return typeof country === "string" && /^[A-Z0-9]{2}$/.test(country) ? country : "unknown";
}

/** `link` as a key that someone opened (a row in link_opens), else "direct". */
export async function knownLink(db: D1Database, value: unknown): Promise<string> {
  const key = linkFrom(value);
  if (!key) return "direct";
  const row = await db.prepare("SELECT 1 AS k FROM link_opens WHERE link = ?").bind(key).first().catch(() => null);
  return row ? key : "direct";
}

export interface SiteDeps {
  now: number;
  hash: (s: string) => Promise<string>;
  newSalt: () => string;
  fetcher: typeof fetch;
}

export type SiteResult = "sent" | "off" | "bot" | "limit" | "full" | "failed";

/**
 * Sends one event, after the checks: on (a POSTHOG_KEY, not the test server), not a bad user agent,
 * under this network's limit and the day's cap. Never throws; a PostHog error is dropped, with no retry,
 * and counted in site_event_days (`failed`, `last_status`: 0 for no answer). With `person` (CLA-214),
 * the event goes to that PostHog person; else to the day's visitor hash, with no person profile.
 */
export async function sendSiteEvent(env: Env, request: Request, name: SiteEventName, props: Record<string, string>, deps: SiteDeps,
  person?: string): Promise<SiteResult> {
  const day = new Date(deps.now).toISOString().slice(0, 10);
  let counted = false;  // the event is in the day's n: a throw after this point counts as failed
  try {
    // Trimmed as the app trims its key: a pasted newline would make every send a 401.
    const key = env.POSTHOG_KEY?.trim();
    if (!key || env.TEST_SERVER === "1") return "off";
    const ua = request.headers.get("User-Agent");
    if (badAgent(ua)) return "bot";
    const db = env.DB;
    const old = new Date(deps.now - 2 * 24 * 60 * 60_000).toISOString().slice(0, 10);
    await db.batch([
      db.prepare("DELETE FROM site_event_tries WHERE day < ?").bind(old),
      db.prepare("DELETE FROM site_event_days WHERE day < ?").bind(old),
      db.prepare("INSERT INTO vote_salts (day, salt) VALUES (?, ?) ON CONFLICT (day) DO NOTHING").bind(day, deps.newSalt()),
    ]);
    const salt = (await db.prepare("SELECT salt FROM vote_salts WHERE day = ?").bind(day).first<{ salt: string }>())!.salt;
    const net = network(request.headers.get("CF-Connecting-IP") ?? "");
    const netHash = await deps.hash(`${salt}:${net}`);
    const cap = Number(env.SITE_EVENTS_DAY) > 0 ? Number(env.SITE_EVENTS_DAY) : defaultDayCap;
    const [mine, all] = await db.batch([
      db.prepare(`INSERT INTO site_event_tries (net_hash, kind, day, n) VALUES (?1, ?2, ?3, 1)
        ON CONFLICT (net_hash, kind, day) DO UPDATE SET n = n + 1 WHERE n < ?4`).bind(netHash, name, day, perNetworkDay[name]),
      db.prepare(`INSERT INTO site_event_days (day, n) SELECT ?1, 1 WHERE changes() > 0
        ON CONFLICT (day) DO UPDATE SET n = n + 1 WHERE n < ?2`).bind(day, cap),
    ]);
    if (!mine.meta.changes) return "limit";
    if (!all.meta.changes) return "full";
    counted = true;
    const visitor = await deps.hash(`${salt}:${net}:${ua}`);
    // CLA-214: the Join and Stripe events go to the app's own person when the Mac sent one.
    const who = person ? { distinct_id: person } : { distinct_id: visitor, $process_person_profile: false };
    return await post(env, key, day, name, { ...who, ...props }, deps);
  } catch {
    if (counted) await countFailed(env, day, 0);
    return "failed";
  }
}

/**
 * Posts one event that already passed its caps, and counts a failure in site_event_days.
 * `properties` holds the distinct_id. Called by the website's events and the mail events (src/mailevents.ts).
 */
export async function post(env: Env, key: string, day: string, name: string, properties: Record<string, unknown>,
  deps: Pick<SiteDeps, "now" | "fetcher">, at = deps.now): Promise<"sent" | "failed"> {
  const body = { api_key: key, batch: [{ event: name, timestamp: new Date(at).toISOString(), properties: { $geoip_disable: true, ...properties } }] };
  // Called unbound: the Workers runtime's global fetch called as `deps.fetcher(...)` throws
  // "Illegal invocation", because `this` is then the deps object.
  const send = deps.fetcher;
  const status = await send(posthogHost, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body), signal: AbortSignal.timeout(sendTimeout),
  }).then((answer) => answer.status, () => 0);
  if (status >= 200 && status < 300) return "sent";
  await countFailed(env, day, status);
  return "failed";
}

/** The day's failed count and the last status (0: no answer or a throw), to read from D1. Never the key or the body. */
export async function countFailed(env: Env, day: string, status: number): Promise<void> {
  try {
    await env.DB.prepare("UPDATE site_event_days SET failed = failed + 1, last_status = ? WHERE day = ?").bind(status, day).run();
  } catch { /* the count is best effort */ }
}

/** POST /v1/visit { page, link }: `site_visit`. A page not in `sitePages`: "bad", nothing sent. */
export async function siteVisit(env: Env, request: Request, body: Record<string, unknown>, deps: SiteDeps): Promise<SiteResult | "bad"> {
  const page = typeof body.page === "string" && (sitePages as readonly string[]).includes(body.page) ? body.page : null;
  if (!page) return "bad";
  const ua = request.headers.get("User-Agent");
  return sendSiteEvent(env, request, "site_visit",
    { page, link: await knownLink(env.DB, body.link), device: deviceOf(ua), country: countryOf(request) }, deps);
}

/** A short-link redirect whose open counted ("ok" or "seen"): `link_open`. */
export function linkOpen(env: Env, request: Request, key: string, deps: SiteDeps): Promise<SiteResult> {
  return sendSiteEvent(env, request, "link_open", { link: key, country: countryOf(request) }, deps);
}

/** A Download press: `download_pressed`, with the link that the D1 count took, else "direct". */
export function downloadPressed(env: Env, request: Request, link: string, deps: SiteDeps): Promise<SiteResult> {
  const ua = request.headers.get("User-Agent");
  return sendSiteEvent(env, request, "download_pressed", { link, device: deviceOf(ua), country: countryOf(request) }, deps);
}
