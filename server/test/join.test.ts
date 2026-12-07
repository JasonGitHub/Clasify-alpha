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

  it("`joined` in the status is the time of the last Confirm of this Mac", async () => {
    await account("p", "pat@example.com", "'active', 0, 5, 0");
    await join(mac(1), "pat@example.com");
    clock += 1000;
    await call("POST", "/v1/confirm", { body: { token: mail.token } });
    expect(await status(mac(1))).toMatchObject({ state: "active", joined: clock, since: clock });
    clock += 60_000;
    expect(await status(mac(1))).toMatchObject({ joined: clock - 60_000 });
  });

  it("the Join mail has Designer 2's words", async () => {
    const m = joinMail("https://getmypod.app/join/?c=x");
    expect(m.subject).toBe("Your myPod link");
    expect(m.text).toContain("Click below to bring myPod back on your Mac. It works for 1 hour. If you didn’t ask for it, you can ignore this mail.");
    expect(m.html).toContain(">Get myPod back</a>");
    expect(m.text).not.toContain("\n\n\nmyPod by Cappy");  // no empty foot line
  });
});
