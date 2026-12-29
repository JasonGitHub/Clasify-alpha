import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { joinFirst, opened } from "../public/activate/logic.js";
import { openKey, openURL } from "../public/thanks-page/logic.js";
import { handle, sha256 } from "../src/activation";
import type { Mailer } from "../src/mailer";
import { paidMailer } from "../src/paidmail";
import { stripeHook } from "../src/stripehook";

// #1486: paid on the website BEFORE the first app start, with the "Open myPod" key off (`live`) and on
// (`keyed`). A fake Stripe message, fake mail, no network.
const secret = "whsec_test_fake";
const live = { ...env, STRIPE_KEY: "rk_test_fake", STRIPE_PRICE: "price_fake", STRIPE_WEBHOOK_SECRET: secret, OPEN_KEY: "0" } as Env;
const keyed = { ...live, OPEN_KEY: "1" } as Env;
const device = "paid-first-mac".padEnd(40, "x"), email = "pat@example.com";
let clock: number, paidLinks: string[], signInLinks: string[], n = 0;
const mailer: Mailer = { send: async (_to, link) => { signInLinks.push(link); return "sent"; } };
const stripe = (async () => Response.json({ id: `cs_live_paidfirst${String(++n).padStart(6, "0")}`, url: "https://checkout.stripe.com/c/pay/x" })) as unknown as typeof fetch;

async function call(e: Env, method: string, path: string, body: unknown = {}, asApp = false) {
  const headers: Record<string, string> = { "CF-Connecting-IP": "203.0.113.7", ...(asApp ? { Authorization: `Device ${device}` } : {}) };
  const r = await handle(new Request(`https://api.example${path}`, { method, headers, body: method === "POST" ? JSON.stringify(body) : undefined }), e,
    { now: () => clock, mailer, human: async () => true, fetcher: stripe });
  return await r.json() as Record<string, unknown>;
}
const status = async (e = live) => (await call(e, "GET", "/v1/status", {}, true)).state;
/** One Join press in the app: the page code. */
const press = async () => (await call(live, "POST", "/v1/open", {}, true)).code as string;
const signIn = (code: string) => call(live, "POST", "/v1/start", { code, email, turnstile: "t", join: true });
const peek = (link: string) => call(live, "POST", "/v1/peek", { token: new URL(link).searchParams.get("c") });

async function payOnSite(e: Env) {
  await call(e, "POST", "/v1/buy", {});  // the website's Buy: no Device header, no page code
  const session = { id: `cs_live_paidfirst${String(n).padStart(6, "0")}`, livemode: true, mode: "payment", status: "complete", payment_status: "paid",
    metadata: { app: "mypod" }, payment_intent: `pi_${n}`, customer_details: { email }, amount_total: 100, currency: "usd" };
  const raw = JSON.stringify({ id: `evt_${n}`, type: "checkout.session.completed", livemode: true, created: Math.floor(clock / 1000), data: { object: session } });
  const t = Math.floor(clock / 1000);
  const k = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = [...new Uint8Array(await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(`${t}.${raw}`)))].map((b) => b.toString(16).padStart(2, "0")).join("");
  const paidMail = paidMailer(env.DB, async (m) => { paidLinks.push(m.text.match(/Open myPod: (\S+)/)![1]); return true; }, 95, 3, () => clock);
  expect((await stripeHook(new Request("https://api.example/v1/stripe", { method: "POST", body: raw, headers: { "Stripe-Signature": `t=${t},v1=${sig}` } }), e,
    { now: () => clock, newID: () => `id${n++}`, paidMail, alert: null })).status).toBe(200);
}
/** The paid mail's button, then "Open myPod" on that page: what the app gets and does with it (thanks.js, AppDelegate.openLink). */
async function clickPaidMail(e: Env) {
  const key = openKey(new URLSearchParams(new URL(paidLinks[0]).hash.slice(1)).get("k"));
  const link = new URL(openURL(key)).searchParams.get("k");
  if (link) await call(e, "POST", "/v1/key", { k: link }, true);  // no key: the app drops the link
}

beforeEach(async () => {
  clock = 1_800_000_000_000; paidLinks = []; signInLinks = [];
  await env.DB.batch(["claims", "reversals", "stripe_events", "bought_tries", "payments", "mails", "swaps", "macs", "accounts", "mail_days"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
});

describe("#1486 paid on the site, then the app", () => {
  it("OPEN_KEY \"0\", the behavior today: the paid mail's button does not unlock the app that shows the pay screen", async () => {
    await payOnSite(live);
    await press();
    await clickPaidMail(live);
    expect(await status()).toBe("locked");
  });
  it("OPEN_KEY \"1\": the same steps unlock it", async () => {
    await payOnSite(keyed);
    await press();
    expect(await status(keyed)).toBe("locked");
    await clickPaidMail(keyed);
    expect(await status(keyed)).toBe("active");
  });
  it("the payment is on the email only: no claim, no Mac; the app hears \"locked\", never \"paid\"", async () => {
    await payOnSite(live);
    expect(await env.DB.prepare("SELECT (SELECT COUNT(*) FROM payments) p, (SELECT COUNT(*) FROM claims) c, (SELECT COUNT(*) FROM macs) m").first()).toEqual({ p: 1, c: 0, m: 0 });
    expect(await call(live, "GET", "/v1/status", {}, true)).toEqual({ state: "locked" });
  });
  it("OPEN_KEY \"0\": the /thanks link of the paid mail has no key", async () => {
    await payOnSite(live);
    expect(paidLinks).toEqual(["https://getmypod.app/thanks?in=1"]);
  });
  it("a Join press sends no mail and opens the page at Buy, also for a buyer", async () => {
    await payOnSite(live);
    for (let i = 0; i < 5; i++) expect(joinFirst(opened(`?d=${await press()}`), "?d=x")).toBe("buy");
    expect(signInLinks).toEqual([]);
  });
  it("each email typed there sends a mail at once: no wait; the 4th in an hour is busy; old links still work", async () => {
    await payOnSite(live);
    for (let i = 0; i < 3; i++) expect((await signIn(await press())).state).toBe("waiting");
    expect(signInLinks).toHaveLength(3);
    expect((await signIn(await press())).state).toBe("busy");
    expect(await peek(signInLinks[0])).toEqual({ email });
  });
  it("Buy on the Join page kills the mail link that was sent before it", async () => {
    await payOnSite(live);
    await signIn(await press());
    expect(await peek(signInLinks[0])).toEqual({ email });
    expect(String((await call(live, "POST", "/v1/buy", { code: await press() })).url)).toContain("checkout.stripe.com");  // a second payment is possible
    expect(await peek(signInLinks[0])).toEqual({ result: "expired" });
  });
  it("opening the mail link unlocks nothing; the \"Sign in\" button on that page does", async () => {
    await payOnSite(live);
    await signIn(await press());
    await peek(signInLinks[0]);
    expect(await status()).toBe("waiting");
    expect(await call(live, "POST", "/v1/confirm", { token: new URL(signInLinks[0]).searchParams.get("c") })).toEqual({ result: "ok" });
    expect(await status()).toBe("active");
    expect(await env.DB.prepare("SELECT activated_at FROM macs WHERE device_hash = ?").bind(await sha256(device)).first("activated_at")).toBe(clock);
  });
});
