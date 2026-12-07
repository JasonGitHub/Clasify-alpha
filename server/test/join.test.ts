import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { handle, sha256 } from "../src/activation";
import { joinMail, type Mailer } from "../src/mailer";

// Join myPod: one page for the launch build. Known email -> mail link; new email -> Stripe. Fakes only.

class FakeMailer implements Mailer {
  sent: { to: string; link: string; join?: boolean }[] = [];
  async send(to: string, link: string, join?: boolean) { this.sent.push({ to, link, join }); return "sent" as const; }
  get token() { return new URL(this.sent.at(-1)!.link).searchParams.get("c")!; }
}

const testEnv = { ...env, STRIPE_KEY: "rk_test_fake", STRIPE_PRICE: "price_fake", SALES: "1" } as Env;
let clock: number;
let mail: FakeMailer;
let stripe: string[];
let sid = "";
const fakeStripe = (async (input: RequestInfo | URL, init?: RequestInit) => {
  const request = new Request(input, init);
  stripe.push(await request.text());
  sid = `cs_live_join${String(stripe.length).padStart(8, "0")}`;
  return new Response(JSON.stringify({ id: sid, url: `https://checkout.stripe.com/c/pay/${sid}` }), { headers: { "Content-Type": "application/json" } });
}) as typeof fetch;
const mac = (n: number) => `join-mac-${n}`.padEnd(40, "x");

async function call(method: string, path: string, opts: { device?: string; body?: unknown; env?: Env; ip?: string } = {}) {
  const headers: Record<string, string> = { "CF-Connecting-IP": opts.ip ?? "203.0.113.7" };
  if (opts.device) headers.Authorization = `Device ${opts.device}`;
  const request = new Request(`https://api.example${path}`, { method, headers, body: opts.body ? JSON.stringify(opts.body) : undefined });
  const response = await handle(request, opts.env ?? testEnv, { now: () => clock, mailer: mail, human: async (t: string) => t === "person", fetcher: fakeStripe });
  return { status: response.status, json: (await response.json()) as Record<string, unknown> };
}
/** The app opens the page; the page sends the email in join mode. */
async function join(device: string, email: string, opts: { env?: Env; ip?: string } = {}) {
  const code = (await call("POST", "/v1/open", { device, env: opts.env })).json.code;
  const answer = await call("POST", "/v1/start", { body: { code, email, turnstile: "person", join: true }, env: opts.env, ip: opts.ip });
  const { code: next, ...json } = answer.json;
  expect(typeof next).toBe("string");  // a new page code, as today
  return { status: answer.status, json };
}
const account = (id: string, email: string, extra: string) =>
  env.DB.prepare(`INSERT INTO accounts (id, email, state, seat, paid_at, off, created_at) VALUES (?, ?, ${extra}, 0)`).bind(id, email).run();
const count = async (table: string) => (await env.DB.prepare(`SELECT COUNT(*) AS n FROM ${table}`).first<{ n: number }>())!.n;
const status = async (device: string) => (await call("GET", "/v1/status", { device })).json;

beforeEach(async () => {
  clock = 1_800_000_000_000;
  mail = new FakeMailer();
  stripe = [];
  await env.DB.batch(["claims", "bought_tries", "payments", "mails", "swaps", "macs", "accounts"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
});

describe("Join myPod", () => {
  it("a new email: a Stripe page with the email locked, a claim for the Mac, no account and no mail", async () => {
    expect(await join(mac(1), "New@Example.com")).toEqual({ status: 200, json: { url: `https://checkout.stripe.com/c/pay/${sid}` } });
    const form = Object.fromEntries(new URLSearchParams(stripe[0]));
    expect(form).toMatchObject({ customer_email: "new@example.com", cancel_url: "https://getmypod.app/join/?back=1",
      success_url: "https://getmypod.app/thanks?session={CHECKOUT_SESSION_ID}", expires_at: String(clock / 1000 + 3600), "metadata[app]": "mypod" });
    expect(stripe[0]).not.toContain(await sha256(mac(1)));
    expect(await env.DB.prepare("SELECT session_id, device_hash FROM claims").first()).toEqual({ session_id: sid, device_hash: await sha256(mac(1)) });
    expect(await count("accounts")).toBe(0);
    expect(mail.sent).toHaveLength(0);
  });

  it("a paid email or an active tester seat: the Join mail link, then Confirm as today", async () => {
    await account("p", "pat@example.com", "'pending', 0, 5, 0");
    expect(await join(mac(1), "pat@example.com")).toEqual({ status: 200, json: { state: "waiting", email: "pat@example.com", mail: 1 } });
    expect(mail.sent[0]).toMatchObject({ to: "pat@example.com", join: true });
    expect(mail.sent[0].link).toMatch(/^https:\/\/getmypod\.app\/join\/\?c=/);
    expect((await call("POST", "/v1/confirm", { body: { token: mail.token } })).json).toEqual({ result: "ok" });
    expect(await status(mac(1))).toMatchObject({ state: "active", paid: true });

    await account("t", "tess@example.com", "'active', 1, NULL, 0");
    expect((await join(mac(2), "tess@example.com")).json).toMatchObject({ state: "waiting" });
    expect((await call("POST", "/v1/confirm", { body: { token: mail.token } })).json).toEqual({ result: "ok" });
    expect(await status(mac(2))).toMatchObject({ state: "active", paid: false });
    expect(stripe).toHaveLength(0);
  });

  it("never gives a seat: waitlist, pending and refunded emails go to Stripe, also with STOP_SEATS off", async () => {
    await account("w", "wait@example.com", "'waitlist', 0, NULL, 0");
    await account("r", "refunded@example.com", "'pending', 0, NULL, 0");
    for (const [i, email] of ["wait@example.com", "refunded@example.com", "fresh@example.com"].entries()) {
      expect((await join(mac(i + 1), email, { env: { ...testEnv, STOP_SEATS: "0" } as Env })).json).toHaveProperty("url");
    }
    expect(mail.sent).toHaveLength(0);
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM accounts WHERE seat = 1").first("n")).toBe(0);
  });

  it("a known email, then a new email: the first link no longer works", async () => {
    await account("p", "pat@example.com", "'active', 0, 5, 0");
    await join(mac(1), "pat@example.com");
    const first = mail.token;
    expect((await join(mac(1), "new@example.com")).json).toHaveProperty("url");
    expect((await call("POST", "/v1/peek", { body: { token: first } })).json).toEqual({ result: "expired" });
    expect((await call("POST", "/v1/confirm", { body: { token: first } })).json).toEqual({ result: "expired" });
    expect(await status(mac(1))).toEqual({ state: "locked" });
  });

  it("an account that is off: off, no Stripe and no mail", async () => {
    await account("o", "off@example.com", "'active', 1, 5, 1");
    expect(await join(mac(1), "off@example.com")).toEqual({ status: 200, json: { state: "off" } });
    expect(stripe).toHaveLength(0);
    expect(mail.sent).toHaveLength(0);
  });

  it("a Mac already active answers its status and asks Stripe nothing", async () => {
    await account("t", "tess@example.com", "'active', 1, NULL, 0");
    await env.DB.prepare("INSERT INTO macs (device_hash, account_id, state, created_at) VALUES (?, 't', 'active', 0)").bind(await sha256(mac(1))).run();
    expect((await join(mac(1), "someone@example.com")).json).toMatchObject({ state: "active" });
    expect(stripe).toHaveLength(0);
  });

  it("sales off: 503 sales for a new email; known emails still get their mail", async () => {
    const off = { ...testEnv, SALES: "0" } as Env;
    expect(await join(mac(1), "new@example.com", { env: off })).toEqual({ status: 503, json: { error: "sales" } });
    await account("p", "pat@example.com", "'pending', 0, 5, 0");
    expect((await join(mac(2), "pat@example.com", { env: off })).json).toMatchObject({ state: "waiting" });
    expect(stripe).toHaveLength(0);
  });

  it("JOIN_HOUR tries an hour per network and per Mac, before the email is looked at", async () => {
    const few = { ...testEnv, JOIN_HOUR: "2" } as Env;
    await account("p", "pat@example.com", "'pending', 0, 5, 0");
    expect((await join(mac(1), "pat@example.com", { env: few })).json).toMatchObject({ state: "waiting" });
    expect((await join(mac(2), "new@example.com", { env: few })).json).toHaveProperty("url");
    // The 3rd try from this network is busy for a known and a new email alike.
    expect((await join(mac(3), "pat@example.com", { env: few })).json).toEqual({ state: "busy" });
    expect((await join(mac(3), "new2@example.com", { env: few })).json).toEqual({ state: "busy" });
    // Per Mac: mac 1 from other networks.
    expect((await join(mac(1), "new3@example.com", { env: few, ip: "198.51.100.1" })).json).toHaveProperty("url");
    expect((await join(mac(1), "new4@example.com", { env: few, ip: "198.51.100.2" })).json).toEqual({ state: "busy" });
    expect(env.JOIN_HOUR).toBe("10");
  });

  it("Confirm on a 4th Mac of a paid account replaces the least used one, also with no swaps left", async () => {
    await account("p", "pat@example.com", "'active', 0, 5, 0");
    for (const n of [1, 2, 3]) {
      await env.DB.prepare("INSERT INTO macs (device_hash, account_id, state, created_at, last_seen_at) VALUES (?, 'p', 'active', 0, ?)").bind(`full-${n}`, n).run();
    }
    await join(mac(4), "pat@example.com");
    const noSwaps = { ...testEnv, SWAPS: "0" } as Env;
    expect((await call("POST", "/v1/confirm", { body: { token: mail.token }, env: noSwaps })).json).toEqual({ result: "ok" });
    expect(await status(mac(4))).toMatchObject({ state: "active", paid: true, macs: 3 });
    expect(await env.DB.prepare("SELECT state, account_id FROM macs WHERE device_hash = 'full-1'").first()).toEqual({ state: "waiting", account_id: null });
  });

  it("a tester account (no payment) still stops at SWAPS: Confirm answers macs", async () => {
    await account("t", "tess@example.com", "'active', 1, NULL, 0");
    for (const n of [1, 2]) {
      await env.DB.prepare("INSERT INTO macs (device_hash, account_id, state, created_at) VALUES (?, 't', 'active', 0)").bind(`seat-${n}`).run();
    }
    await join(mac(3), "tess@example.com");
    const noSwaps = { ...testEnv, SWAPS: "0" } as Env;
    expect((await call("POST", "/v1/confirm", { body: { token: mail.token }, env: noSwaps })).json).toEqual({ result: "macs", paid: false });
  });

  it("the Join mail is \"Sign in to myPod\" (words-v1.md)", () => {
    const m = joinMail("https://getmypod.app/join/?c=x");
    expect(m.subject).toBe("Sign in to myPod");
    expect(m.html).toContain('margin:0 0 10px">Sign in to myPod</div>');
    expect(m.html).toContain(">Click below to use myPod on your Mac.<br>The link works for 1 hour.</div>");
    expect(m.html).toContain(">Sign in</a>");
    expect(m.html).toContain(">Didn’t ask for this? You can ignore this mail.<br>myPod by Cappy · © 2026 CappyAI Ltd</div>");
    expect(m.text).toBe("Sign in to myPod\n\nClick below to use myPod on your Mac. The link works for 1 hour.\n\nhttps://getmypod.app/join/?c=x\n\n" +
      "Didn’t ask for this? You can ignore this mail.\nmyPod by Cappy · © 2026 CappyAI Ltd");
  });
});

describe("Join page v2: Buy myPod goes straight to Stripe", () => {
  const buy = (body: unknown, opts: { env?: Env; ip?: string } = {}) => call("POST", "/v1/buy", { body, ...opts });
  const open = async (device: string) => (await call("POST", "/v1/open", { device })).json.code as string;

  it("with the app's page code: a Stripe page with no email, a claim for that Mac, and a new page code", async () => {
    const code = await open(mac(1));
    const answer = await buy({ code });
    expect(answer).toEqual({ status: 200, json: { url: `https://checkout.stripe.com/c/pay/${sid}`, code: expect.stringMatching(/^[A-Za-z0-9_-]{20,}$/) } });
    const form = Object.fromEntries(new URLSearchParams(stripe[0]));
    expect(form).toMatchObject({ cancel_url: "https://getmypod.app/join/?back=1", expires_at: String(clock / 1000 + 3600) });
    expect(form).not.toHaveProperty("customer_email");  // Stripe asks for the email
    expect(stripe[0]).not.toContain(await sha256(mac(1)));  // never the device ID or its hash
    expect(await env.DB.prepare("SELECT session_id, device_hash FROM claims").first()).toEqual({ session_id: sid, device_hash: await sha256(mac(1)) });
    // The old code is used up; the new one still works (Sign in, or Stripe's back link).
    expect(await buy({ code })).toEqual({ status: 400, json: { error: "code" } });
    expect((await buy({ code: answer.json.code })).status).toBe(200);
  });

  it("the Mac leaves the email it typed before, and its unused links die", async () => {
    await account("p", "pat@example.com", "'pending', 0, 5, 0");
    expect((await join(mac(1), "pat@example.com")).json).toMatchObject({ state: "waiting" });
    await buy({ code: await open(mac(1)) });
    expect((await call("POST", "/v1/confirm", { body: { token: mail.token } })).json).not.toEqual({ result: "ok" });
    expect(await env.DB.prepare("SELECT account_id, mail_state FROM macs").first()).toEqual({ account_id: null, mail_state: "none" });
  });

  it("without a page code: a plain website purchase, no claim", async () => {
    expect(await buy({})).toEqual({ status: 200, json: { url: `https://checkout.stripe.com/c/pay/${sid}` } });
    expect(Object.fromEntries(new URLSearchParams(stripe[0])).cancel_url).toBe("https://getmypod.app/");
    expect(await count("claims")).toBe(0);
  });

  it("a bad or old code changes nothing; a Mac active on a paid account answers active", async () => {
    for (const code of ["x".repeat(43), 42, null]) expect(await buy({ code })).toEqual({ status: 400, json: { error: "code" } });
    await account("p", "pat@example.com", "'active', 0, 5, 0");
    await env.DB.prepare("INSERT INTO macs (device_hash, account_id, state, created_at) VALUES (?, 'p', 'active', 0)").bind(await sha256(mac(2))).run();
    expect(await buy({ code: await open(mac(2)) })).toEqual({ status: 200, json: { state: "active", code: expect.any(String) } });
    expect(stripe).toHaveLength(0);
    expect(await count("claims")).toBe(0);
  });

  it("has the BUY_HOUR flood limit per network and per Mac, and the sales switch", async () => {
    const perHour = Number(testEnv.BUY_HOUR);
    let code = await open(mac(3));
    for (let i = 0; i < perHour; i++) {
      const answer = await buy({ code }, { ip: `198.51.100.${i}` });
      expect(answer.status).toBe(200);
      code = answer.json.code as string;
    }
    expect(await buy({ code }, { ip: "198.51.100.200" })).toMatchObject({ status: 429, json: { error: "busy" } });  // per Mac
    for (let i = 0; i < perHour; i++) await buy({}, { ip: "192.0.2.9" });
    expect(await buy({}, { ip: "192.0.2.9" })).toEqual({ status: 429, json: { error: "busy" } });  // per network
    expect(await buy({ code: await open(mac(4)) }, { env: { ...testEnv, SALES: "0" } })).toEqual({ status: 503, json: { error: "sales" } });
  });
});
