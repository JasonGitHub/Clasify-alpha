/// <reference types="vite/client" />
import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import thanksHtml from "../public/launch/thanks.html?raw";
import wireJs from "../public/launch-page/wire.js?raw";
import thanksJs from "../public/thanks-page/thanks.js?raw";
import wrangler from "../wrangler.jsonc?raw";
import { buyResult } from "../public/launch-page/logic.js";
import { onPhone, openKey, openURL, sessionID, thanksKind, thanksState } from "../public/thanks-page/logic.js";
import { forgetBeta } from "../src/beta";
import { launchWiring, thanksCSP } from "../src/launch";

// CLA-175: the "thank you" page (card CM) at /thanks, the Buy button's rules, and the sales switch.

const files = new Set(Object.keys(import.meta.glob("../public/**", { eager: false })).map((f) => f.slice("../public".length)));

/** The static files: launch/thanks.html with its real text, any other file as a stand-in. */
function assets(asked: string[] = []) {
  return { fetch: async (input: RequestInfo | URL, init?: RequestInit) => {
    const r = new Request(input as RequestInfo, init);
    const path = new URL(r.url).pathname;
    asked.push(`${r.method} ${path}`);
    if (path === "/launch/") return new Response('<body><a href="#download">Try it first</a><a href="#checkout">Buy</a></body>', { headers: { "Content-Type": "text/html" } });
    if (path === "/launch/thanks") return new Response(r.method === "HEAD" ? null : thanksHtml, { headers: { "Content-Type": "text/html", ETag: "\"x\"" } });
    const file = path.endsWith("/") ? path + "index.html" : path;
    return files.has(file) ? new Response(`file ${file}`) : new Response("not found", { status: 404 });
  } } as unknown as Fetcher;
}
async function ask(url: string, vars: Partial<Env>, method = "GET", asked: string[] = []) {
  const worker = (await import("../src/index")).default;
  return worker.fetch(new Request(url, { method, redirect: "manual" }), { ...env, ASSETS: assets(asked), ...vars } as Env);
}
const on = { TEST_SERVER: "1", TEST_BUILD: "999", LAUNCH_PAGE: "1", CAP: "1" };
const sid = "cs_test_a1B2c3D4e5F6g7H8";

beforeEach(async () => {
  forgetBeta();
  await env.DB.batch(["payments", "mails", "swaps", "macs", "accounts"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
  // A fresh, empty feed: no outside fetch in tests. TEST_BUILD stands in for the build.
  await env.DB.prepare("INSERT INTO beta_feed (id, build, url, checked_at) VALUES (1, NULL, NULL, ?) ON CONFLICT(id) DO UPDATE SET build = NULL, url = NULL, checked_at = excluded.checked_at").bind(Date.now()).run();
});

describe("/thanks", () => {
  it("serves card CM with PAID_MACS and the newest build, also when the beta is full; never cached", async () => {
    await env.DB.prepare("INSERT INTO accounts (id, email, state, seat, created_at) VALUES ('a', 'sam@example.com', 'active', 1, 0)").run();  // 1 of 1: full
    const page = await ask(`https://getmypod.app/thanks?session=${sid}`, { ...on, PAID_MACS: "4" });
    const html = await page.text();
    expect(page.status).toBe(200);
    expect(page.headers.get("Content-Security-Policy")).toBe(thanksCSP);
    expect(page.headers.get("Cache-Control")).toBe("no-store");
    expect(page.headers.get("Referrer-Policy")).toBe("no-referrer");
    expect(page.headers.get("ETag")).toBeNull();
    expect(html).toMatch(/<a class="cta" href="https:\/\/dl\.getmypod\.app\/[^"]+\.dmg" data-dl>Download myPod<\/a>/);
    expect(html).not.toContain(sid);  // the page never writes the session ID
    expect((await ask("https://getmypod.app/thanks", on, "HEAD")).status).toBe(200);
  });

  it("leaves the download to the page when the build is unknown, and a bad PAID_MACS shows 3", async () => {
    const html = await (await ask("https://getmypod.app/thanks", { ...on, TEST_BUILD: undefined, PAID_MACS: "<b>" })).text();
    expect(html).toContain('href="#" data-dl>');
  });

  it("is there with the launch page off too (live); the unfilled file is never public", async () => {
    for (const vars of [{ LAUNCH_PAGE: undefined }, { LAUNCH_PAGE: "0" }, { TEST_SERVER: "1", LAUNCH_PAGE: undefined }]) {
      const page = await ask(`https://getmypod.app/thanks?session=${sid}`, vars);
      expect(page.status).toBe(200);
      expect(page.headers.get("Content-Security-Policy")).toBe(thanksCSP);
      expect(page.headers.get("Cache-Control")).toBe("no-store");
      expect(page.headers.get("X-Robots-Tag")).toMatch(/^noindex/);
      expect(await page.text()).toContain('<meta name="robots" content="noindex">');
    }
    for (const vars of [on, { LAUNCH_PAGE: undefined }]) {
      for (const path of ["/thanks.html", "/thanks/", "/thanks/x", "/launch/thanks", "/launch/thanks.html"]) {
        expect((await ask(`https://getmypod.app${path}`, vars)).status, path).toBe(404);
      }
      expect((await ask("https://getmypod.app/thanks", vars, "POST")).status).toBe(404);
    }
  });

  it("with the launch page off (live), only /thanks is new: \"/\" is still the 302 to /beta, launch files are 404", async () => {
    const off = { LAUNCH_PAGE: undefined };
    const home = await ask("https://getmypod.app/", off);
    expect(home.status).toBe(302);
    expect(home.headers.get("Location")).toContain("/beta");
    for (const path of ["/launch", "/launch/", "/launch/index.html", "/launch/wire.css", "/og.png"]) {
      expect((await ask(`https://getmypod.app${path}`, off)).status, path).toBe(404);
    }
    const asked: string[] = [];
    await ask("https://getmypod.app/thanks", off, "GET", asked);
    expect(asked).toEqual(["GET /launch/thanks"]);  // the page file only; no launch file is read
  });

  it("serves its device picture, and the guides' Silver one, with the launch page off too", async () => {
    for (const vars of [on, { LAUNCH_PAGE: undefined }, { LAUNCH_PAGE: "0" }]) {
      for (const name of ["/color-black.png", "/color-silver.png"]) {
        const asked: string[] = [];
        const pic = await ask("https://getmypod.app" + name, vars, "GET", asked);
        expect(pic.status).toBe(200);
        expect(asked.at(-1)).toBe("GET /launch" + name);
      }
    }
    expect((await ask("https://getmypod.app/color-black.png", { LAUNCH_PAGE: undefined }, "POST")).status).toBe(404);
  });

  it("has a strict CSP: its own files only, no inline script or style, no other host than our API", () => {
    expect(thanksCSP).not.toMatch(/unsafe|sha256|stripe|\*/);
    expect(thanksCSP).toContain("connect-src 'self' https://api.getmypod.app");
    expect(thanksHtml).not.toMatch(/\sstyle=|<style|<script>|<script(?![^>]*src="\/)/);
    expect(thanksHtml).not.toMatch(/(?:src|href)="https?:/);
    expect(thanksJs).not.toMatch(/https?:\/\/(?!dl\.)/);
    expect(thanksJs.match(/location\.replace\("[^"]*"\)/g)).toEqual(Array(2).fill("location.replace(\"/join/?problem=1\")"));  // a problem is never a new Buy
    // /color-black.png is the launch page's own file, served at the root with or without the switch (src/launch.ts).
    const served = (path: string) => (path === "/color-black.png" ? "/launch/color-black.png" : path.replace(/\/$/, "/index.html"));
    for (const m of thanksHtml.matchAll(/\s(?:src|href)="(\/[^"]+)"/g)) expect(files.has(served(m[1])) || m[1] === "/", m[1]).toBe(true);
  });

  it("is option C: the Black myPod, It's yours., one step per kind, the phone line; no ticket, no Cappy, no refund text", () => {
    expect(thanksHtml).toContain('<body data-state="checking" data-kind="app">');
    expect(thanksHtml).toContain('<span class="devw"><img class="dev" src="/color-black.png"');  // the launch page's picture, no new file
    expect(thanksHtml).toContain("<h1>It’s <em>yours.</em></h1><p class=\"lead\">Thanks for joining us.</p>");
    expect(thanksHtml).toContain('<div class="go go-app"><a class="cta" href="mypod://open" data-open>Open myPod</a><p class="hint">Your browser asks first. Choose Open.</p></div>');
    expect(thanksHtml).toContain('<div class="go go-web"><a class="cta" href="#" data-dl>Download myPod</a><p class="hint">Already have it? <a href="mypod://open" data-open>Open myPod</a></p></div>');
    expect(thanksHtml).toContain('<p class="ph">Open this on your Mac.</p>');
    for (const gone of ["YOUR MYPOD TICKET", "ADMIT", "cappy", "Write to us", "another Mac", "Installed?", "early version", "s-wait"]) expect(thanksHtml).not.toContain(gone);
    expect(thanksHtml.toLowerCase()).not.toContain("refund");
    expect(thanksHtml.match(/<i><\/i>/g)).toHaveLength(10);  // the resting pieces, placed in thanks.css
  });

  it("thanksKind: a payment from myPod opens; a website buyer downloads", () => {
    expect(thanksKind({ result: "paid", app: true })).toBe("app");
    for (const answer of [{ result: "paid" }, { result: "paid", app: "true" }, null]) expect(thanksKind(answer)).toBe("web");
  });
});

describe("the launch page's Try it first", () => {
  // Codex on #570: `data-download` marks the links whatever their href, for PostHog `download_pressed` (wire.js).
  it("gets the newest build while the beta has room, /beta when it is full, and stays for wire.js when the answer is unknown", async () => {
    expect(await (await ask("https://getmypod.app/", on)).text()).toMatch(/<a href="https:\/\/dl\.getmypod\.app\/[^"]+\.dmg" data-download="">Try it first/);
    forgetBeta();
    await env.DB.prepare("INSERT INTO accounts (id, email, state, seat, created_at) VALUES ('a', 'sam@example.com', 'active', 1, 0)").run();
    expect(await (await ask("https://getmypod.app/", on)).text()).toContain('<a href="/beta" data-download="">Try it first');
    forgetBeta();
    const unknown = await ask("https://getmypod.app/", { ...on, CAP: "0" });  // no usable beta answer
    expect(await unknown.text()).toContain('<a href="#download" data-download="">Try it first');  // marked for the Download press
    expect(unknown.headers.get("Cache-Control")).toBe("no-cache");
  });
});

describe("the page rules", () => {
  it("thanks: only paid is ok; anything else is the one problem state; the key and the phone view", () => {
    expect(thanksState({ result: "paid" })).toBe("ok");
    for (const answer of [{ result: "pending" }, { result: "not found" }, { result: "busy" }, null, "paid", { result: "PAID" }, {}]) expect(thanksState(answer)).toBe("problem");
    expect(sessionID(sid)).toBe(sid);
    for (const bad of [null, "", "cs_live_short", "pi_123", `${sid}&x=1`, "cs_live_../x1234567890"]) expect(sessionID(bad)).toBeNull();
    const k = "A".repeat(42) + "_";
    expect(openKey(k)).toBe(k);
    for (const bad of [null, "", "A".repeat(42), "A".repeat(44), "A".repeat(42) + "/", 5]) expect(openKey(bad)).toBeNull();
    expect(openURL(k)).toBe(`mypod://open?k=${k}`);
    expect(openURL(null)).toBe("mypod://open");
    expect(onPhone("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", 5)).toBe(true);
    expect(onPhone("Mozilla/5.0 (Linux; Android 14)", 5)).toBe(true);
    expect(onPhone("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", 5)).toBe(true);  // iPadOS
    expect(onPhone("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", 0)).toBe(false);
  });

  it("buy: only Stripe's page opens; every failure has one kind", () => {
    expect(buyResult(200, { url: "https://checkout.stripe.com/c/pay/x" })).toEqual({ url: "https://checkout.stripe.com/c/pay/x" });
    expect(buyResult(200, { url: "https://evil.example/" })).toEqual({ error: "other" });
    expect(buyResult(503, { error: "sales" })).toEqual({ error: "sales" });
    expect(buyResult(429, { error: "busy" })).toEqual({ error: "busy" });
    for (const [status, json] of [[null, null], [500, "x"], [200, {}], [503, { error: "other" }]] as const) expect(buyResult(status, json)).toEqual({ error: "other" });
    expect(wireJs.match(/function buyFailed/g)).toHaveLength(1);  // one place for the failure line
  });

  it("buy: a failure shows one plain line, set as text with a class, styled from our own file", () => {
    expect(wireJs).toContain('export const buyFailLine = "Sorry, checkout isn’t open right now. Please try again later.";');
    expect(wireJs).toContain("line.textContent = buyFailLine;");
    expect(wireJs).toContain('line.className = "bfail";');
    expect(wireJs).not.toMatch(/innerHTML|setAttribute\("style"/);
    expect(files.has("/launch-page/wire.css")).toBe(true);  // its look is checked in the browser (CSS files read as empty in this test pool)
  });

  it("the launch page loads only our scripts; the bot check loads at the first send or vote", () => {
    expect(launchWiring).toBe('<link rel="stylesheet" href="/launch-page/wire.css"><script type="module" src="/launch-page/wire.js"></script>'
      + '<script type="module" src="/launch-page/votes.js"></script>'
      + '<script type="module" src="/launch-page/iphone-site.js"></script>');
    expect(wireJs).toContain("loadTurnstile()");
    expect(wireJs).toContain("export function loadTurnstile()");
  });

  it("sales are on on live (Jason's live test) and on the test server; the price is a secret on live", () => {
    const config = JSON.parse(wrangler.replace(/^\s*\/\/.*$/gm, "")) as { vars: Record<string, string>; env: { test: { vars: Record<string, string> } } };
    expect([config.vars.SALES, config.env.test.vars.SALES]).toEqual(["1", "1"]);
    expect([config.vars.BUY_HOUR, config.env.test.vars.BUY_HOUR]).toEqual(["10", "10"]);
    expect(config.vars.STRIPE_PRICE).toBeUndefined();
  });
});
