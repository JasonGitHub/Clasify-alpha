import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { handle } from "../src/activation";
import { noMail } from "../src/mailer";
import { sendPaidChange } from "../src/paidevents";
import { posthogHost } from "../src/siteevents";
import { stripeHook, type PaidMailer } from "../src/stripehook";

// "Update PostHog" (Jason 21:38 JST 12-06): `paid` and `refunded` for each change of the paid fact.

const secret = "whsec_test_fake";
let clock = Date.UTC(2026, 11, 6, 12);
let posted: { event: string; properties: Record<string, unknown> }[];
let raws: string[];
let status: number;
let n = 0;
let ids = 0;
// Like the Workers runtime: the global fetch called as a method of another object throws.
const fakeFetch = async function (this: unknown, url: RequestInfo | URL, init?: RequestInit) {
  if (this !== undefined && this !== globalThis) throw new TypeError("Illegal invocation");
  if (String(url) === posthogHost) {
    raws.push(String(init?.body));
    posted.push(...(JSON.parse(String(init?.body)) as { batch: { event: string; properties: Record<string, unknown> }[] }).batch
      .map(({ event, properties }) => ({ event, properties })));
    return new Response("{}", { status });
  }
  return Response.json(session());  // Bought asks Stripe for the session
} as typeof fetch;
const paidMail: PaidMailer = { send: async () => "sent" };
const hookEnv = { ...env, STRIPE_WEBHOOK_SECRET: secret, POSTHOG_KEY: "phc_test" } as Env;

async function sign(body: string) {
  const t = Math.floor(clock / 1000);
  const k = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(`${t}.${body}`));
  return `t=${t},v1=${[...new Uint8Array(mac)].map((b) => b.toString(16).padStart(2, "0")).join("")}`;
}
async function hook(event: unknown, opts: { header?: string; env?: Env; later?: (w: Promise<unknown>) => void } = {}) {
  const body = JSON.stringify(event);
  const request = new Request("https://api.example/v1/stripe", { method: "POST", body, headers: { "Stripe-Signature": opts.header ?? await sign(body) } });
  return (await stripeHook(request, opts.env ?? hookEnv, {
    now: () => clock, newID: () => `acc${n++}`, paidMail, alert: null, fetcher: fakeFetch, later: opts.later,
  })).status;
}
const event = (type: string, object: Record<string, unknown>) =>
  ({ id: `evt_${ids++}`, type, livemode: true, created: 1_700_000_000 + ids, data: { object } });
const session = (extra: Record<string, unknown> = {}) => ({
  id: "cs_live_a1B2c3D4e5F6g7H8", livemode: true, mode: "payment", status: "complete", payment_status: "paid",
  metadata: { app: "mypod" }, payment_intent: "pi_1", customer_details: { email: "pat@example.com" }, amount_total: 2999, currency: "usd", ...extra,
});
const paid = () => event("checkout.session.completed", session());
const accountID = async () => (await env.DB.prepare("SELECT id FROM accounts WHERE email = 'pat@example.com'").first<{ id: string }>())?.id;

beforeEach(async () => {
  clock = Date.UTC(2026, 11, 6, 12);
  posted = []; raws = []; status = 200;
  await env.DB.batch(["reversals", "stripe_events", "bought_tries", "payments", "mails", "swaps", "macs", "accounts", "site_event_days"]
    .map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
});

describe("paid", () => {
  it("goes once when a payment makes the account paid, as the account, with amount and currency only", async () => {
    expect(await hook(paid())).toBe(200);
    expect(await hook(paid())).toBe(200);  // the same payment again (a new message ID)
    const id = await accountID();
    expect(posted).toEqual([{ event: "paid", properties: { distinct_id: id, amount: 2999, currency: "usd", $set: { paid: true }, $geoip_disable: true } }]);
    expect(raws.join()).not.toMatch(/pat@example|cs_live|pi_1|evt_/);
  });

  it("goes for a buyer who has not signed in yet: the payment makes the account", async () => {
    expect(await env.DB.prepare("SELECT 1 FROM accounts").first()).toBeNull();
    await hook(paid());
    expect(posted[0].properties.distinct_id).toBe(await accountID());
  });

  it("goes once when Bought marks the account paid first, and not again from the message", async () => {
    const request = new Request("https://api.example/v1/bought", { method: "POST",
      headers: { Origin: "https://getmypod.app", "CF-Connecting-IP": "203.0.113.7" }, body: JSON.stringify({ session: session().id }) });
    const answer = await handle(request, { ...hookEnv, STRIPE_KEY: "rk_test_fake", SALES: "1" } as Env,
      { now: () => clock, mailer: noMail, human: async () => true, fetcher: fakeFetch });
    expect(await answer.json()).toEqual({ result: "paid" });
    await hook(paid());
    expect(posted.map((p) => p.event)).toEqual(["paid"]);
  });

  it("goes nothing for a payment refunded before its paid message", async () => {
    await hook(event("charge.refunded", { refunded: true, payment_intent: "pi_1" }));
    await hook(paid());
    expect(posted).toEqual([]);
  });
});

describe("refunded", () => {
  it("goes for a full refund, once, and not for a part refund", async () => {
    await hook(paid());
    await hook(event("charge.refunded", { refunded: false, payment_intent: "pi_1" }));
    await hook(event("charge.refunded", { refunded: true, payment_intent: "pi_1" }));
    await hook(event("charge.refunded", { refunded: true, payment_intent: "pi_1" }));
    const id = await accountID();
    expect(posted.slice(1)).toEqual([{ event: "refunded", properties: { distinct_id: id, reason: "refund", $set: { paid: false }, $geoip_disable: true } }]);
  });

  it("goes for a dispute, and a won dispute sends paid again", async () => {
    await hook(paid());
    await hook(event("charge.dispute.created", { payment_intent: "pi_1" }));
    await hook(event("charge.dispute.closed", { status: "lost", payment_intent: "pi_1" }));
    await hook(event("charge.dispute.closed", { status: "won", payment_intent: "pi_1" }));
    expect(posted.map((p) => [p.event, p.properties.reason ?? p.properties.amount])).toEqual([["paid", 2999], ["refunded", "dispute"], ["paid", 2999]]);
  });
});

describe("the abuse list", () => {
  it("sends nothing for a message without a good signature", async () => {
    expect(await hook(paid(), { header: "t=1,v1=" + "0".repeat(64) })).toBe(400);
    expect(posted).toEqual([]);
  });

  it("goes to waitUntil, and a PostHog failure never changes Stripe's answer", async () => {
    status = 500;
    const work: Promise<unknown>[] = [];
    expect(await hook(paid(), { later: (w) => work.push(w) })).toBe(200);
    expect(work).toHaveLength(1);
    expect(await Promise.all(work)).toEqual(["failed"]);
    expect(await env.DB.prepare("SELECT n, failed, last_status FROM site_event_days").first()).toEqual({ n: 1, failed: 1, last_status: 500 });
  });

  it("keeps to the day cap, and sends nothing with no key or on the test server", async () => {
    const change = { account: "a1", event: "refunded", reason: "refund" } as const;
    const deps = { now: clock, fetcher: fakeFetch };
    expect(await sendPaidChange({ ...hookEnv, SITE_EVENTS_DAY: "1" } as Env, change, deps)).toBe("sent");
    expect(await sendPaidChange({ ...hookEnv, SITE_EVENTS_DAY: "1" } as Env, change, deps)).toBe("full");
    expect(await sendPaidChange({ ...hookEnv, POSTHOG_KEY: undefined } as Env, change, deps)).toBe("off");
    expect(await sendPaidChange({ ...hookEnv, TEST_SERVER: "1" } as Env, change, deps)).toBe("off");
    expect(posted).toHaveLength(1);
  });

  it("never throws", async () => {
    const thrower = (async () => { throw new Error("x"); }) as unknown as typeof fetch;
    expect(await sendPaidChange(hookEnv, { account: "a1", event: "paid", amount: 1, currency: "usd" }, { now: clock, fetcher: thrower })).toBe("failed");
    expect(await sendPaidChange({ ...hookEnv, DB: undefined } as unknown as Env, { account: "a1", event: "paid", amount: 1, currency: "usd" },
      { now: clock, fetcher: fakeFetch })).toBe("failed");
  });
});
