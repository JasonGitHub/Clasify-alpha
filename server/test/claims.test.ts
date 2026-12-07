import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { handle, sha256 } from "../src/activation";
import { noMail } from "../src/mailer";
import { openKey } from "../src/openkey";
import { dropOldEvents, stripeHook, type PaidMailer } from "../src/stripehook";

// Paid flow PR 1: Buy from the app unlocks that Mac. A fake Stripe and fake mail only. No network.

const secret = "whsec_test_fake";
const testEnv = { ...env, STRIPE_KEY: "rk_test_fake", STRIPE_PRICE: "price_fake", SALES: "1", STRIPE_WEBHOOK_SECRET: secret };
const day = 24 * 60 * 60_000;
let clock: number;
let n = 0;
let sessionState: Record<string, unknown>;
let sessionCount: number;
let stripeBodies: string[];
const sid = (i: number) => `cs_live_claim${String(i).padStart(8, "0")}`;
const mailedKeys: (string | null)[] = [];
const paidMail: PaidMailer = { send: async (_to, key) => { mailedKeys.push(key); return "sent"; } };

const json = (value: unknown, status = 200) => new Response(JSON.stringify(value), { status, headers: { "Content-Type": "application/json" } });
const fakeStripe = (async (input: RequestInfo | URL, init?: RequestInit) => {
  const request = new Request(input, init);
  stripeBodies.push(await request.text());
  if (request.method === "POST") { const id = sid(++sessionCount); return json({ id, url: `https://checkout.stripe.com/c/pay/${id}` }); }
  const id = new URL(request.url).pathname.split("/").pop()!;
  return json(session(id));
}) as typeof fetch;
const session = (id: string, extra: Record<string, unknown> = {}) => ({
  id, livemode: true, mode: "payment", status: "complete", payment_status: "paid", metadata: { app: "mypod" },
  payment_intent: `pi_${id.slice(-8)}`, customer_details: { email: "pat@example.com" }, amount_total: 2999, currency: "usd", ...sessionState, ...extra,
});

const mac = (i: number) => `mac-${i}`.padEnd(40, "x");
async function call(method: string, path: string, opts: { device?: string; body?: unknown; ip?: string; env?: Env; header?: string } = {}) {
  const headers: Record<string, string> = { "CF-Connecting-IP": opts.ip ?? "203.0.113.7" };
  if (opts.device) headers.Authorization = `Device ${opts.device}`;
  if (opts.header) headers.Authorization = opts.header;
  const request = new Request(`https://api.example${path}`, { method, headers, body: method === "POST" ? JSON.stringify(opts.body ?? {}) : undefined });
  const response = await handle(request, opts.env ?? testEnv, { now: () => clock, mailer: noMail, human: async () => true, fetcher: fakeStripe });
  return { status: response.status, json: await response.json() as Record<string, unknown> };
}
/** The app's Buy: answers the new session's ID. */
async function buy(device: string, ip?: string) {
  const answer = await call("POST", "/v1/buy", { device, ip });
  expect(answer.status).toBe(200);
  return new URL(answer.json.url as string).pathname.split("/").pop()!;
}
const status = async (device: string) => (await call("GET", "/v1/status", { device })).json;
const bought = async (id: string) => (await call("POST", "/v1/bought", { body: { session: id }, ip: "198.51.100.200" })).json;

async function hook(type: string, object: Record<string, unknown>) {
  const body = JSON.stringify({ id: `evt_${n++}`, type, livemode: true, created: Math.floor(clock / 1000), data: { object } });
  return hookRaw(body);
}
async function hookOn(type: string, object: Record<string, unknown>, e: Env) {
  const body = JSON.stringify({ id: `evt_${n++}`, type, livemode: true, created: Math.floor(clock / 1000), data: { object } });
  return hookRaw(body, e);
}
async function hookRaw(body: string, e: Env = testEnv) {
  const t = Math.floor(clock / 1000);
  const k = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = [...new Uint8Array(await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(`${t}.${body}`)))].map((b) => b.toString(16).padStart(2, "0")).join("");
  const request = new Request("https://api.example/v1/stripe", { method: "POST", body, headers: { "Stripe-Signature": `t=${t},v1=${sig}` } });
  return (await stripeHook(request, e, { now: () => clock, newID: () => `id${n++}`, paidMail, alert: null })).status;
}
const claim = (id: string) => env.DB.prepare("SELECT used_at, result FROM claims WHERE session_id = ?").bind(id).first();
const macRow = async (device: string) => env.DB.prepare("SELECT account_id, state, activated_at FROM macs WHERE device_hash = ?").bind(await sha256(device)).first();
const count = async (table: string) => (await env.DB.prepare(`SELECT COUNT(*) AS n FROM ${table}`).first<{ n: number }>())!.n;

/** A beta tester: one active Mac on a seat account (no payment). */
async function tester(device: string, email: string) {
  const hash = await sha256(device);
  await env.DB.batch([
    env.DB.prepare("INSERT INTO accounts (id, email, state, seat, created_at) VALUES (?, ?, 'active', 1, 0)").bind(`seat-${email}`, email),
    env.DB.prepare("INSERT INTO macs (device_hash, account_id, state, created_at, last_seen_at, activated_at) VALUES (?, ?, 'active', 0, 0, 1)").bind(hash, `seat-${email}`),
  ]);
}

beforeEach(async () => {
  clock = 1_800_000_000_000;
  sessionState = {}; sessionCount = 0; stripeBodies = [];
  await env.DB.batch(["claims", "reversals", "stripe_events", "bought_tries", "payments", "mails", "swaps", "macs", "accounts"]
    .map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
});

describe("Buy from the app", () => {
  it("with OPEN_KEY on, the thank-you page gets the purchase's key, and the webhook stores its hash too", async () => {
    const on = { ...testEnv, OPEN_KEY: "1" } as Env;
    const id = await buy(mac(1));
    const key = await openKey("test-open-key-secret", id);
    expect((await call("POST", "/v1/bought", { body: { session: id }, ip: "198.51.100.200", env: on })).json).toEqual({ result: "paid", app: true, key });
    expect(await bought(id)).toEqual({ result: "paid", app: true });  // off: no key
    const other = await buy(mac(2));
    expect(await hook("checkout.session.completed", session(other))).toBe(200);
    expect(await env.DB.prepare("SELECT key_hash FROM payments WHERE session_id = ?").bind(other).first("key_hash")).toBeNull();  // off
    mailedKeys.length = 0;
    const third = await buy(mac(3));
    await hookOn("checkout.session.completed", session(third), on);
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM payments WHERE key_hash IS NOT NULL").first("n")).toBe(2);
    expect(mailedKeys).toEqual([await openKey("test-open-key-secret", third)]);  // the "myPod is yours" mail has the key
  });

  it("stores the claim before it answers the address, makes no Mac row, and sends Stripe nothing of the Mac", async () => {
    const id = await buy(mac(1));
    expect(await env.DB.prepare("SELECT session_id, device_hash, at, used_at, result FROM claims").all().then((r) => r.results))
      .toEqual([{ session_id: id, device_hash: await sha256(mac(1)), at: clock, used_at: null, result: null }]);
    expect(await count("macs")).toBe(0);
    for (const body of stripeBodies) expect(body).not.toContain(await sha256(mac(1)));
    // A Mac the server has never seen keeps today's answer, and a status poll makes no row.
    expect(await status(mac(2))).toEqual({ state: "locked" });
    expect(await status(mac(1))).toEqual({ state: "locked" });
    expect(await count("macs")).toBe(0);
  });

  it("answers 503 and no address when the claim cannot be stored", async () => {
    await env.DB.prepare("INSERT INTO claims (session_id, device_hash, at) VALUES (?, 'other', 0)").bind(sid(1)).run();
    expect(await call("POST", "/v1/buy", { device: mac(1) })).toEqual({ status: 503, json: { error: "sales" } });
  });

  it("refuses a bad Device header (401), and answers sales (503) when sales are off", async () => {
    expect(await call("POST", "/v1/buy", { header: "Device short" })).toEqual({ status: 401, json: { error: "device" } });
    expect(await call("POST", "/v1/buy", { header: "Bearer x" })).toEqual({ status: 401, json: { error: "device" } });
    expect(await call("POST", "/v1/buy", { device: mac(1), env: { ...testEnv, SALES: "0" } })).toEqual({ status: 503, json: { error: "sales" } });
    expect(sessionCount).toBe(0);
  });

  it("answers paid (409) for a Mac already active on a paid account, and asks Stripe nothing", async () => {
    await bought(await buy(mac(1)));
    expect(await call("POST", "/v1/buy", { device: mac(1), ip: "203.0.113.99" })).toEqual({ status: 409, json: { error: "paid" } });
    expect(sessionCount).toBe(1);
    // A tester Mac (active, seat only, not paid) can buy.
    await tester(mac(2), "tess@example.com");
    expect((await call("POST", "/v1/buy", { device: mac(2), ip: "203.0.113.98" })).status).toBe(200);
  });

  it("allows BUY_HOUR pages an hour per Mac, also across networks", async () => {
    const few = { ...testEnv, BUY_HOUR: "2" };
    expect((await call("POST", "/v1/buy", { device: mac(1), ip: "203.0.113.1", env: few })).status).toBe(200);
    expect((await call("POST", "/v1/buy", { device: mac(1), ip: "203.0.113.2", env: few })).status).toBe(200);
    expect(await call("POST", "/v1/buy", { device: mac(1), ip: "203.0.113.3", env: few })).toEqual({ status: 429, json: { error: "busy" } });
    expect((await call("POST", "/v1/buy", { device: mac(2), ip: "203.0.113.4", env: few })).status).toBe(200);  // another Mac
    clock += 60 * 60_000 + 1;
    expect((await call("POST", "/v1/buy", { device: mac(1), ip: "203.0.113.5", env: few })).status).toBe(200);
    expect(sessionCount).toBe(4);
  });
});

describe("the bind", () => {
  it("from the webhook first: the Mac is active on the paid account; Bought later changes nothing", async () => {
    const id = await buy(mac(1));
    expect(await hook("checkout.session.completed", session(id))).toBe(200);
    expect(await claim(id)).toEqual({ used_at: clock, result: "bound" });
    const st = await status(mac(1));
    expect(st).toMatchObject({ state: "active", email: "p***@example.com", since: clock, macs: 1, limit: 3, paid: true });
    expect(await env.DB.prepare("SELECT state, seat FROM accounts").first()).toEqual({ state: "active", seat: 0 });
    clock += 1000;
    expect(await bought(id)).toEqual({ result: "paid", app: true });
    expect(await claim(id)).toEqual({ used_at: clock - 1000, result: "bound" });
    expect(await macRow(mac(1))).toMatchObject({ state: "active", activated_at: clock - 1000 });
  });

  it("from Bought first: binds once; the webhook and its replay later change nothing", async () => {
    const id = await buy(mac(1));
    expect(await bought(id)).toEqual({ result: "paid", app: true });
    expect(await claim(id)).toEqual({ used_at: clock, result: "bound" });
    clock += 1000;
    const body = JSON.stringify({ id: "evt_same", type: "checkout.session.completed", livemode: true, created: 1, data: { object: session(id) } });
    expect(await hookRaw(body)).toBe(200);
    expect(await hookRaw(body)).toBe(200);  // the same message again
    expect(await claim(id)).toEqual({ used_at: clock - 1000, result: "bound" });
    expect(await count("swaps")).toBe(0);
    expect(await status(mac(1))).toMatchObject({ state: "active", paid: true, macs: 1 });
  });

  it("never binds a claim older than 3 days", async () => {
    const id = await buy(mac(1));
    clock += 3 * 24 * 60 * 60_000 + 1;
    expect(await hook("checkout.session.completed", session(id))).toBe(200);
    expect(await claim(id)).toEqual({ used_at: null, result: null });
    expect(await status(mac(1))).toEqual({ state: "locked" });
    expect(await count("macs")).toBe(0);
  });

  it("never binds after a refund that came first, and a pending payment binds only when it is paid", async () => {
    const id = await buy(mac(1));
    expect(await hook("charge.refunded", { refunded: true, payment_intent: `pi_${id.slice(-8)}` })).toBe(200);
    expect(await hook("checkout.session.completed", session(id))).toBe(200);
    expect(await claim(id)).toEqual({ used_at: null, result: null });
    expect(await status(mac(1))).toEqual({ state: "locked" });

    const later = await buy(mac(2));
    expect(await hook("checkout.session.completed", session(later, { payment_status: "unpaid" }))).toBe(200);
    expect(await claim(later)).toEqual({ used_at: null, result: null });
    expect(await hook("checkout.session.async_payment_succeeded", session(later))).toBe(200);
    expect(await claim(later)).toEqual({ used_at: clock, result: "bound" });
  });

  it("the website's Buy has no claim: the payment binds no Mac", async () => {
    const answer = await call("POST", "/v1/buy", { ip: "198.51.100.3" });
    const id = new URL(answer.json.url as string).pathname.split("/").pop()!;
    expect(await hook("checkout.session.completed", session(id))).toBe(200);
    expect(await count("claims")).toBe(0);
    expect(await count("macs")).toBe(0);
    expect(await env.DB.prepare("SELECT state, seat FROM accounts").first()).toEqual({ state: "pending", seat: 0 });
  });

  it("limit full: a paid account's next Mac always replaces the least used one, with no swap limit", async () => {
    for (const i of [1, 2, 3]) { await bought(await buy(mac(i), `203.0.113.${i}`)); clock += 1000; }
    expect(await status(mac(3))).toMatchObject({ state: "active", macs: 3, limit: 3 });
    // The 4th Mac: the account's least used Mac (mac 1) is swapped out, as a Confirm would.
    await bought(await buy(mac(4), "203.0.113.4"));
    expect(await status(mac(4))).toMatchObject({ state: "active", macs: 3 });
    expect(await status(mac(1))).toEqual({ state: "locked" });
    // SWAPS 1 is used up, but a paid account has no swap limit: the 5th Mac replaces mac 2.
    const last = await buy(mac(6), "203.0.113.6");
    clock += 1000;
    const oneSwap = { ...testEnv, SWAPS: "1" };
    expect((await call("POST", "/v1/bought", { body: { session: last }, ip: "198.51.100.9", env: oneSwap })).json).toEqual({ result: "paid", app: true });
    expect(await claim(last)).toEqual({ used_at: clock, result: "bound" });
    expect(await count("swaps")).toBe(2);
    expect(await status(mac(6))).toMatchObject({ state: "active", macs: 3 });
    expect(await status(mac(2))).toEqual({ state: "locked" });
  });

  it("a tester Mac that buys with another email moves to the paid account; the seat account keeps its seat", async () => {
    await tester(mac(1), "tess@example.com");
    await env.DB.prepare("INSERT INTO mails (token_hash, device_hash, account_id, sent_at, expires_at) VALUES ('t', ?, 'seat-tess@example.com', 0, ?)")
      .bind(await sha256(mac(1)), clock + 1000).run();
    const id = await buy(mac(1));
    expect(await bought(id)).toEqual({ result: "paid", app: true });
    expect(await status(mac(1))).toMatchObject({ state: "active", email: "p***@example.com", paid: true, since: clock });
    expect(await env.DB.prepare("SELECT state, seat FROM accounts WHERE id = 'seat-tess@example.com'").first()).toEqual({ state: "active", seat: 1 });
    expect(await env.DB.prepare("SELECT used_at FROM mails WHERE token_hash = 't'").first()).toEqual({ used_at: clock });  // its old link dies
  });

  it("an account turned off never binds", async () => {
    const id = await buy(mac(1));
    await env.DB.prepare("INSERT INTO accounts (id, email, state, off, created_at) VALUES ('x', 'pat@example.com', 'active', 1, 0)").run();
    expect(await bought(id)).toEqual({ result: "paid", app: true });
    expect(await claim(id)).toEqual({ used_at: clock, result: "off" });
    expect(await status(mac(1))).toEqual({ state: "locked" });
  });

  it("a Mac on an account turned off never moves to the paid account", async () => {
    await tester(mac(1), "tess@example.com");
    await env.DB.prepare("UPDATE accounts SET off = 1 WHERE id = 'seat-tess@example.com'").run();
    const id = await buy(mac(1));
    expect(await bought(id)).toEqual({ result: "paid", app: true });
    expect(await claim(id)).toEqual({ used_at: clock, result: "off" });
    expect(await macRow(mac(1))).toMatchObject({ account_id: "seat-tess@example.com", state: "active" });
    expect(await status(mac(1))).toEqual({ state: "off" });
  });

  it("the hourly run deletes claims older than 3 days", async () => {
    await buy(mac(1));
    clock += 3 * day - 1;
    await buy(mac(2), "203.0.113.2");
    clock += 2;
    await dropOldEvents(env.DB, clock);
    expect(await count("claims")).toBe(1);
  });
});
