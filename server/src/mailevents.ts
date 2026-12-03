// Step 2 of "all our data in PostHog" (Jason OK 03:38 JST 12-04): Resend's webhook sends
// email.delivered, email.opened and email.clicked to POST /v1/resend-hook. Each becomes one PostHog
// event, mail_delivered, mail_opened or mail_clicked, with distinct_id = the account ID of the To
// address (the ID the app sends as its PostHog person). Properties: `mail` (the kind, from our
// Resend tag `mail`) and, for a click, `link`. Never sent: the address, subject, IP or user agent.
// Abuse list: Svix signature (RESEND_WEBHOOK_SECRET; none: 503), 5 minute tolerance, constant-time
// compare, one event per svix-id, the website events' day cap and failure counts, never throws.
import { countFailed, defaultDayCap, post, type SiteDeps } from "./siteevents";

/** A message older or newer than this is refused (Svix's own default). */
export const hookTolerance = 5 * 60_000;

/** Svix retries a message for about a day; an event time older than this, or in the future, is not used. */
export const eventAgeLimit = 3 * 24 * 60 * 60_000;

/** The event's own time (the message's created_at), so a late or retried message keeps it; else now. */
export function eventTime(createdAt: unknown, now: number): number {
  const t = typeof createdAt === "string" ? Date.parse(createdAt) : NaN;
  return Number.isFinite(t) && t <= now + hookTolerance && t >= now - eventAgeLimit ? t : now;
}

const names: Record<string, string> = { "email.delivered": "mail_delivered", "email.opened": "mail_opened", "email.clicked": "mail_clicked" };

/** Our hosts: a click on one of them sends its path; any other link is "other". */
const ourHosts = ["getmypod.app", "dl.getmypod.app"];

/**
 * Svix: svix-signature is "v1,<base64>" (several, space-separated), the HMAC-SHA256 of
 * "<svix-id>.<svix-timestamp>.<body>" with the secret's base64 part after "whsec_".
 */
export async function svixSigned(raw: Uint8Array, id: string | null, time: string | null, header: string | null, secret: string, now: number): Promise<boolean> {
  if (!id || !time || !header || !/^whsec_[A-Za-z0-9+/=]+$/.test(secret)) return false;
  if (!/^[0-9]{1,12}$/.test(time) || Math.abs(now - Number(time) * 1000) > hookTolerance) return false;
  const given = header.split(" ").filter((s) => s.startsWith("v1,")).map((s) => s.slice(3));
  if (!given.length) return false;
  let keyBytes: Uint8Array;
  try { keyBytes = Uint8Array.from(atob(secret.slice(6)), (c) => c.charCodeAt(0)); } catch { return false; }
  const key = await crypto.subtle.importKey("raw", keyBytes, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const prefix = new TextEncoder().encode(`${id}.${time}.`);
  const payload = new Uint8Array(prefix.length + raw.length);
  payload.set(prefix);
  payload.set(raw, prefix.length);
  const want = btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.sign("HMAC", key, payload))));
  // Compare every byte, so the time does not tell how much of a guess was right.
  return given.some((v) => {
    if (v.length !== want.length) return false;
    let diff = 0;
    for (let i = 0; i < want.length; i++) diff |= want.charCodeAt(i) ^ v.charCodeAt(i);
    return diff === 0;
  });
}

/** The `mail` tag: an object (webhook) or a list of { name, value } (send API), else "other". */
export function mailKind(tags: unknown): string {
  const value = Array.isArray(tags) ? tags.find((t) => t?.name === "mail")?.value : (tags as Record<string, unknown> | null)?.mail;
  return typeof value === "string" && /^[a-z_]{1,32}$/.test(value) ? value : "other";
}

/** A clicked URL: its path when the host is ours, no query; else "other". */
export function clickedLink(link: unknown): string {
  try {
    const url = new URL(String(link));
    return url.protocol === "https:" && ourHosts.includes(url.hostname) ? url.pathname : "other";
  } catch {
    return "other";
  }
}

const answer = (status: number, result: string) => Response.json({ result }, { status });

/** POST /v1/resend-hook. Reads the exact bytes; never throws. */
export async function resendHook(request: Request, env: Env, deps: Pick<SiteDeps, "now" | "fetcher">): Promise<Response> {
  try {
    const secret = env.RESEND_WEBHOOK_SECRET?.trim();
    if (!secret) return answer(503, "off");
    const raw = new Uint8Array(await request.arrayBuffer());
    const h = request.headers;
    if (!(await svixSigned(raw, h.get("svix-id"), h.get("svix-timestamp"), h.get("svix-signature"), secret, deps.now))) return answer(400, "bad");
    const message = JSON.parse(new TextDecoder().decode(raw)) as { type?: unknown; created_at?: unknown; data?: Record<string, unknown> };
    const name = typeof message.type === "string" ? names[message.type] : undefined;
    const key = env.POSTHOG_KEY?.trim();
    if (!name || !key || env.TEST_SERVER === "1") return answer(200, "ignored");
    const data = message.data ?? {};
    const to = Array.isArray(data.to) ? data.to[0] : data.to;
    if (typeof to !== "string") return answer(200, "ignored");
    const db = env.DB;
    const day = new Date(deps.now).toISOString().slice(0, 10);
    const old = new Date(deps.now - 2 * 24 * 60 * 60_000).toISOString().slice(0, 10);
    const cap = Number(env.SITE_EVENTS_DAY) > 0 ? Number(env.SITE_EVENTS_DAY) : defaultDayCap;
    const account = await db.prepare("SELECT id FROM accounts WHERE email = ?").bind(to.trim().toLowerCase()).first<{ id: string }>();
    if (!account) return answer(200, "no account");
    // One event per message: Svix sends a message again until it gets a 2xx.
    const [, seen, all] = await db.batch([
      db.prepare("DELETE FROM mail_hook_ids WHERE day < ?").bind(old),
      db.prepare("INSERT INTO mail_hook_ids (id, day) VALUES (?, ?) ON CONFLICT (id) DO NOTHING").bind(h.get("svix-id"), day),
      db.prepare(`INSERT INTO site_event_days (day, n) SELECT ?1, 1 WHERE changes() > 0
        ON CONFLICT (day) DO UPDATE SET n = n + 1 WHERE n < ?2`).bind(day, cap),
    ]);
    if (!seen.meta.changes) return answer(200, "seen");
    if (!all.meta.changes) return answer(200, "full");
    const props: Record<string, string> = { mail: mailKind(data.tags) };
    if (name === "mail_clicked") props.link = clickedLink((data.click as Record<string, unknown> | undefined)?.link);
    try {
      return answer(200, await post(env, key, day, name, { distinct_id: account.id, ...props }, deps, eventTime(message.created_at, deps.now)));
    } catch {
      await countFailed(env, day, 0);
      return answer(200, "failed");
    }
  } catch {
    return answer(400, "bad");
  }
}
