import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { fromBuy, joinFirst, opened } from "../public/activate/logic.js";
import { openKey } from "../public/thanks-page/logic.js";
import { handle } from "../src/activation";
import { paidMailer } from "../src/paidmail";
import { stripeHook } from "../src/stripehook";

// #1486: a person who paid on the site can pay a second time from the app's Join page. These tests state
// today's behavior; they do not say it is right. Fake Stripe, fake mail, no network.
const secret = "whsec_test_fake";
const live = { ...env, STRIPE_KEY: "rk_test_fake", STRIPE_PRICE: "price_fake", STRIPE_WEBHOOK_SECRET: secret, OPEN_KEY: "0" } as Env;
const email = "pat@example.com", device = "paid-twice-mac".padEnd(40, "x");
let clock: number, n = 0, links: string[], alerts: number, sent: URLSearchParams[];
const stripe = (async (_u: string, init: RequestInit) => {
  sent.push(new URLSearchParams(String(init.body)));
  return Response.json({ id: `cs_live_paidtwice${String(++n).padStart(6, "0")}`, url: "https://checkout.stripe.com/c/pay/x" });
}) as unknown as typeof fetch;

async function call(e: Env, method: string, path: string, body: unknown = {}, asApp = false) {
  const headers: Record<string, string> = { "CF-Connecting-IP": "203.0.113.7", ...(asApp ? { Authorization: `Device ${device}` } : {}) };
  const r = await handle(new Request(`https://api.example${path}`, { method, headers, body: method === "POST" ? JSON.stringify(body) : undefined }), e,
    { now: () => clock, mailer: { send: async () => "sent" }, human: async () => true, fetcher: stripe });
  return await r.json() as Record<string, unknown>;
}
/** Stripe's "paid" message for the newest Checkout session. */
async function pays(e: Env, who: string) {
  clock += 1000;
  const t = Math.floor(clock / 1000);
  const raw = JSON.stringify({ id: `evt_twice_${n}`, type: "checkout.session.completed", livemode: true, created: t, data: { object: {
    id: `cs_live_paidtwice${String(n).padStart(6, "0")}`, livemode: true, mode: "payment", status: "complete", payment_status: "paid",
    metadata: { app: "mypod" }, payment_intent: `pi_twice_${n}`, customer_details: { email: who }, amount_total: 100, currency: "usd" } } });
  const k = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const v1 = [...new Uint8Array(await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(`${t}.${raw}`)))].map((b) => b.toString(16).padStart(2, "0")).join("");
  const paidMail = paidMailer(env.DB, async (m) => { links.push(m.text.match(/Open myPod: (\S+)/)![1]); return true; }, 95, 3, () => clock);
  const r = await stripeHook(new Request("https://api.example/v1/stripe", { method: "POST", body: raw, headers: { "Stripe-Signature": `t=${t},v1=${v1}` } }), e,
    { now: () => clock, newID: () => `twice${n}-${Math.random()}`, paidMail, alert: async () => { alerts++; return true; }, alertTo: "alert@example.com" });
  expect(r.status).toBe(200);
}
const press = async (e = live) => (await call(e, "POST", "/v1/open", {}, true)).code as string;
const payments = async () => (await env.DB.prepare("SELECT COUNT(*) AS n FROM payments WHERE state = 'paid'").first<{ n: number }>())!.n;
const status = async (e = live) => (await call(e, "GET", "/v1/status", {}, true)).state;

beforeEach(async () => {
  clock = 1_800_000_000_000 + n * 86_400_000; links = []; alerts = 0; sent = [];
  await env.DB.batch(["claims", "reversals", "stripe_events", "bought_tries", "payments", "mails", "swaps", "macs", "accounts", "mail_days"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
});

describe("today's behavior (#1486): a person who paid on the site presses Join in the app", () => {
  it("Buy on that page charges a second time, and that second payment unlocks the Mac", async () => {
    await call(live, "POST", "/v1/buy", {});
    await pays(live, email);
    const code = await press();
    expect(joinFirst(opened(`?d=${code}`), `?d=${code}`)).toBe("buy");  // the page's first state is Buy
    expect(await status()).toBe("locked");
    const answer = await call(live, "POST", "/v1/buy", { code });
    expect(fromBuy(answer)).toEqual({ url: "https://checkout.stripe.com/c/pay/x" });
    expect(sent.at(-1)!.has("customer_email")).toBe(false);  // the server cannot know who it is
    await pays(live, email);
    expect(await payments()).toBe(2);
    expect(alerts).toBe(1);  // the only guard: a mail to us after the money was taken
    expect(await status()).toBe("active");
  });
  it("Sign in with another email than the paid one also goes on to Stripe", async () => {
    await call(live, "POST", "/v1/buy", {});
    await pays(live, email);
    const answer = await call(live, "POST", "/v1/start", { code: await press(), email: "pat@other.example", turnstile: "t", join: true });
    expect(String(answer.url)).toContain("checkout.stripe.com");
    await pays(live, "pat@other.example");
    expect(await payments()).toBe(2);
    expect(alerts).toBe(0);  // two accounts: no alert at all
  });
  it("Sign in with the paid email never goes to Stripe", async () => {
    await call(live, "POST", "/v1/buy", {});
    await pays(live, email);
    const before = sent.length;
    expect((await call(live, "POST", "/v1/start", { code: await press(), email, turnstile: "t", join: true })).state).toBe("waiting");
    expect(sent).toHaveLength(before);
  });
  it("OPEN_KEY \"1\": the paid mail's key unlocks a Mac that already waits for a sign-in mail, then the app has nothing to buy", async () => {
    const keyed = { ...live, OPEN_KEY: "1" } as Env;
    await call(keyed, "POST", "/v1/buy", {});
    await pays(keyed, email);
    const code = (await call(keyed, "POST", "/v1/start", { code: await press(keyed), email, turnstile: "t", join: true })).code;
    expect(await status(keyed)).toBe("waiting");
    const k = openKey(new URLSearchParams(new URL(links[0]).hash.slice(1)).get("k"));
    expect((await call(keyed, "POST", "/v1/key", { k }, true)).state).toBe("active");
    expect((await call(keyed, "POST", "/v1/buy", { code })).state).toBe("active");
    expect(await payments()).toBe(1);
  });
  it("OPEN_KEY \"1\" does not stop the second charge by itself: Buy before the key still goes to Stripe", async () => {
    const keyed = { ...live, OPEN_KEY: "1" } as Env;
    await call(keyed, "POST", "/v1/buy", {});
    await pays(keyed, email);
    expect(String((await call(keyed, "POST", "/v1/buy", { code: await press(keyed) })).url)).toContain("checkout.stripe.com");
  });
});
