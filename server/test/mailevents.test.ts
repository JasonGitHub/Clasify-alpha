import { env } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { resend } from "../src/mailer";
import { clickedLink, eventTime, mailKind, svixSigned } from "../src/mailevents";
import { posthogHost } from "../src/siteevents";

// Step 2 of "all our data in PostHog" (Jason OK 03:38 JST 12-04): Resend's mail events.

const secretBytes = new Uint8Array(24).map((_, i) => i + 1);
const secret = "whsec_" + btoa(String.fromCharCode(...secretBytes));
const now = Date.UTC(2026, 11, 4, 3);
let posted: { body: { api_key: string; batch: { event: string; properties: Record<string, unknown> }[] }; raw: string }[] = [];
let status = 200;

async function sign(id: string, time: number, body: string, key = secretBytes) {
  const k = await crypto.subtle.importKey("raw", key, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(`${id}.${time}.${body}`));
  return "v1," + btoa(String.fromCharCode(...new Uint8Array(mac)));
}

async function hook(message: object, opts: { id?: string; time?: number; vars?: Partial<Env>; signature?: string } = {}) {
  const body = JSON.stringify(message);
  const id = opts.id ?? "msg_" + Math.random().toString(36).slice(2);
  const time = opts.time ?? Math.floor(now / 1000);
  const headers = { "svix-id": id, "svix-timestamp": String(time), "svix-signature": opts.signature ?? `v1,bad ${await sign(id, time, body)}` };
  const worker = (await import("../src/index")).default;
  const ctx = { waitUntil: () => {}, passThroughOnException: () => {} } as unknown as ExecutionContext;
  const vars = { POSTHOG_KEY: "phc_test", RESEND_WEBHOOK_SECRET: secret, ...opts.vars };
  return worker.fetch(new Request("https://api.getmypod.app/v1/resend-hook", { method: "POST", body, headers }), { ...env, ...vars } as Env, ctx);
}

const delivered = (to = "Ann@Example.com", tags: unknown = { mail: "activation" }) =>
  ({ type: "email.delivered", created_at: "2026-12-04T03:00:00Z", data: { email_id: "e1", to: [to], subject: "Your myPod link", tags } });

beforeEach(async () => {
  vi.useFakeTimers({ now, toFake: ["Date"] });
  posted = [];
  status = 200;
  // Like the Workers runtime: the global fetch called as a method of another object throws.
  vi.spyOn(globalThis, "fetch").mockImplementation(async function (this: unknown, url, init) {
    if (this !== undefined && this !== globalThis) throw new TypeError("Illegal invocation");
    if (String(url) === posthogHost) posted.push({ body: JSON.parse(String(init?.body)), raw: String(init?.body) });
    return new Response("{}", { status });
  });
  await env.DB.batch(["mail_hook_ids", "site_event_days", "accounts"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
  await env.DB.prepare("INSERT INTO accounts (id, email, state, created_at) VALUES ('acct-1', 'ann@example.com', 'active', 0)").run();
});
afterEach(() => { vi.restoreAllMocks(); vi.useRealTimers(); });

describe("the signature", () => {
  it("takes Svix's signature and refuses a wrong one, an old one and a bad secret", async () => {
    const raw = new TextEncoder().encode("{}");
    const t = Math.floor(now / 1000);
    const good = await sign("m1", t, "{}");
    expect(await svixSigned(raw, "m1", String(t), good, secret, now)).toBe(true);
    expect(await svixSigned(raw, "m2", String(t), good, secret, now)).toBe(false);
    expect(await svixSigned(raw, "m1", String(t - 301), await sign("m1", t - 301, "{}"), secret, now)).toBe(false);
    expect(await svixSigned(raw, "m1", String(t), good, "whsec_" + btoa("other"), now)).toBe(false);
    expect(await svixSigned(raw, "m1", String(t), good, "not-a-secret", now)).toBe(false);
  });

  it("answers 503 with no secret and 400 for a bad signature, and sends nothing", async () => {
    expect((await hook(delivered(), { vars: { RESEND_WEBHOOK_SECRET: undefined } })).status).toBe(503);
    expect((await hook(delivered(), { signature: "v1,AAAA" })).status).toBe(400);
    expect((await hook(delivered(), { time: Math.floor(now / 1000) - 600 })).status).toBe(400);
    expect(posted).toHaveLength(0);
  });
});

describe("the events", () => {
  it("sends mail_delivered as the account, with the kind only: never the address or subject", async () => {
    expect(await (await hook(delivered())).json()).toEqual({ result: "sent" });
    expect(posted).toHaveLength(1);
    expect(posted[0].body.batch[0]).toMatchObject({ event: "mail_delivered", properties: { distinct_id: "acct-1", mail: "activation" } });
    expect(Object.keys(posted[0].body.batch[0].properties).sort()).toEqual(["$geoip_disable", "distinct_id", "mail"]);
    expect(posted[0].raw).not.toMatch(/example\.com|Your myPod link|e1/);
  });

  it("keeps the mail's own time for a late or retried message", async () => {
    await hook({ ...delivered(), created_at: "2026-12-03T20:00:00.000Z" });
    expect((posted[0].body.batch[0] as unknown as { timestamp: string }).timestamp).toBe("2026-12-03T20:00:00.000Z");
    expect(eventTime("2026-12-04T02:59:00Z", now)).toBe(Date.UTC(2026, 11, 4, 2, 59));
    expect(eventTime("2026-11-01T00:00:00Z", now)).toBe(now);
    expect(eventTime("2026-12-05T00:00:00Z", now)).toBe(now);
    expect(eventTime("not a time", now)).toBe(now);
    expect(eventTime(undefined, now)).toBe(now);
  });

  it("sends mail_opened and mail_clicked; a click names our path only, without its query", async () => {
    await hook({ type: "email.opened", data: { to: ["ann@example.com"], tags: [{ name: "mail", value: "link" }] } });
    const click = (link: string) => ({ type: "email.clicked", data: { to: ["ann@example.com"], tags: { mail: "waitlist" },
      click: { link, ipAddress: "203.0.113.7", userAgent: "Mozilla/5.0" } } });
    await hook(click("https://getmypod.app/beta?c=secret"));
    await hook(click("https://evil.example/getmypod.app"));
    const events = posted.map((p) => ({ event: p.body.batch[0].event, ...p.body.batch[0].properties }));
    expect(events).toMatchObject([{ event: "mail_opened", mail: "link" }, { event: "mail_clicked", mail: "waitlist", link: "/beta" },
      { event: "mail_clicked", link: "other" }]);
    expect(posted.map((p) => p.raw).join()).not.toMatch(/203\.0\.113|Mozilla|secret/);
  });

  it("drops an address with no account, another type, and a message sent again", async () => {
    expect(await (await hook(delivered("stranger@example.com"))).json()).toEqual({ result: "no account" });
    expect(await (await hook({ type: "email.bounced", data: { to: ["ann@example.com"] } })).json()).toEqual({ result: "ignored" });
    await hook(delivered(), { id: "msg_same" });
    expect(await (await hook(delivered(), { id: "msg_same" })).json()).toEqual({ result: "seen" });
    expect(posted).toHaveLength(1);
  });

  it("counts a PostHog failure like the website events, and keeps to the day cap", async () => {
    status = 401;
    expect(await (await hook(delivered())).json()).toEqual({ result: "failed" });
    expect(await env.DB.prepare("SELECT n, failed, last_status FROM site_event_days").first()).toEqual({ n: 1, failed: 1, last_status: 401 });
    status = 200;
    expect(await (await hook(delivered(), { vars: { SITE_EVENTS_DAY: "1" } })).json()).toEqual({ result: "full" });
  });
});

describe("the parts", () => {
  it("reads the kind and the link", () => {
    expect(mailKind({ mail: "paid" })).toBe("paid");
    expect(mailKind(undefined)).toBe("other");
    expect(mailKind({ mail: "Not OK!" })).toBe("other");
    expect(clickedLink("https://dl.getmypod.app/myPod.dmg?x=1")).toBe("/myPod.dmg");
    expect(clickedLink("http://getmypod.app/")).toBe("other");
    expect(clickedLink("not a url")).toBe("other");
  });

  it("tags each mail we send with its kind", async () => {
    let body: Record<string, unknown> = {};
    const fetcher = (async (_: string, init: RequestInit) => { body = JSON.parse(String(init.body)); return new Response("{}"); }) as unknown as typeof fetch;
    await resend("re_test", fetcher)({ to: "ann@example.com", subject: "s", text: "t", tag: "activation" });
    expect(body.tags).toEqual([{ name: "mail", value: "activation" }]);
    await resend("re_test", fetcher)({ to: "ann@example.com", subject: "s", text: "t" });
    expect(body.tags).toBeUndefined();
  });
});
