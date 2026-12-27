/// <reference types="vite/client" />
import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import headers from "../public/_headers?raw";
import launchHtml from "../public/launch/index.html?raw";
import votesJs from "../public/launch-page/votes.js?raw";
import wireJs from "../public/launch-page/wire.js?raw";
import { buySelector } from "../public/launch-page/logic.js";
import wrangler from "../wrangler.jsonc?raw";
import { notMac, voteItems } from "../public/beta-page/logic.js";
import { launchCSP, workerFirstPaths } from "../src/launch";

// CLA-175: the launch page for "/", behind LAUNCH_PAGE (Jason 21:55 JST 11-23: live only when a real
// checkout works). Without the switch, the site behaves exactly as before.

/** Every file in public/, by its served path. */
const files = new Set(Object.keys(import.meta.glob("../public/**", { eager: false })).map((f) => f.slice("../public".length)));

/** The static files as Cloudflare serves them: a folder path serves its index.html; no file is a 404. */
function assets(asked: string[] = []) {
  return { fetch: async (input: RequestInfo | URL, init?: RequestInit) => {
    const r = new Request(input as RequestInfo, init);
    const url = new URL(r.url);
    asked.push(`${r.method} ${url.pathname}${url.search}`);
    const path = url.pathname.endsWith("/") ? url.pathname + "index.html" : files.has(url.pathname) ? url.pathname : url.pathname + ".html";
    if (!files.has(path)) return new Response("not found", { status: 404 });
    return new Response(r.method === "HEAD" ? null : `file ${path}`, { headers: { "Content-Type": path.endsWith(".html") ? "text/html" : "application/octet-stream" } });
  } } as unknown as Fetcher;
}

async function ask(url: string, vars: Partial<Env>, method = "GET", asked: string[] = []) {
  const worker = (await import("../src/index")).default;
  return worker.fetch(new Request(url, { method, redirect: "manual" }), { ...env, ASSETS: assets(asked), ...vars } as Env);
}

// A fresh, empty feed: the page's fill makes no outside fetch in tests.
beforeEach(async () => {
  await env.DB.prepare("INSERT INTO beta_feed (id, build, url, checked_at) VALUES (1, NULL, NULL, ?) ON CONFLICT(id) DO UPDATE SET build = NULL, url = NULL, checked_at = excluded.checked_at").bind(Date.now()).run();
});

const modes = [["live", {}], ["test server", { TEST_SERVER: "1" }]] as const;

describe("launch page switched off (live today)", () => {
  for (const [name, vars] of modes) {
    it(`${name}: "/" still goes to /beta, and none of the launch page's files is public`, async () => {
      const root = await ask("https://getmypod.app/?invite=sam", vars);
      expect([root.status, root.headers.get("Location")]).toEqual([302, "/beta?invite=sam"]);
      for (const path of ["/launch", "/launch/", "/launch/index.html", "/launch/og.png", "/og.png", "/covers/abbey-road-beatles.webp", "/paw/open45c-32.png"]) {  // /color-black.png is the thanks page's (test/thanks.test.ts)
        expect((await ask(`https://getmypod.app${path}`, vars)).status, path).toBe(404);
      }
      expect((await ask("https://getmypod.app/beta", vars)).status).toBe(200);
    });
  }

  it("is off unless LAUNCH_PAGE is exactly \"1\"", async () => {
    for (const LAUNCH_PAGE of [undefined, "", "0", "true", "yes", " 1"]) {
      expect((await ask("https://getmypod.app/", { LAUNCH_PAGE })).status, String(LAUNCH_PAGE)).toBe(302);
    }
  });
});

describe("launch page switched on (the test server)", () => {
  for (const [name, vars] of modes) {
    it(`${name}: "/" serves the launch page, and its files answer at the root paths`, async () => {
      const on = { ...vars, LAUNCH_PAGE: "1" };
      const asked: string[] = [];
      const page = await ask("https://getmypod.app/?invite=sam", on, "GET", asked);
      expect([page.status, await page.text()]).toEqual([200, "file /launch/index.html"]);
      expect(page.headers.get("Content-Security-Policy")).toBe(launchCSP);
      expect(page.headers.get("Referrer-Policy")).toBe("no-referrer");
      expect(asked).toContain("GET /launch/?invite=sam");  // the query goes along
      expect((await ask("https://getmypod.app/", on, "HEAD")).status).toBe(200);
      for (const path of ["/og.png", "/covers/abbey-road-beatles.webp", "/paw/open45c-32.png", "/color-silver.png", "/cappy-head-brown.webp"]) {
        expect([path, (await ask(`https://getmypod.app${path}`, on)).status]).toEqual([path, 200]);
      }
      // Still never public under /launch/; unknown paths still 404; "/index.html" goes to "/".
      for (const path of ["/launch", "/launch/", "/launch/index.html", "/launch/og.png", "/nothing.png"]) {
        expect((await ask(`https://getmypod.app${path}`, on)).status, path).toBe(404);
      }
      const old = await ask("https://getmypod.app/index.html?x=1", on);
      expect([old.status, old.headers.get("Location")]).toEqual([302, "/?x=1"]);
      // /beta, its files, the privacy page and the API stay as they are.
      expect((await ask("https://getmypod.app/beta", on)).status).toBe(200);
      expect((await ask("https://getmypod.app/beta/", on)).headers.get("Location")).toBe("/beta");
      expect((await ask("https://getmypod.app/v1/beta", on)).headers.get("Content-Type")).toContain("application/json");
    });
  }
});

describe("launch page files and CSP", () => {
  /** The Content-Security-Policy that public/_headers gives `path`. */
  const policy = (path: string) => {
    const block = headers.split(/\n(?=\S)/).find((b) => b.split("\n")[0].trim() === path);
    return block?.split("\n").find((l) => l.trim().startsWith("Content-Security-Policy:"))?.split("Content-Security-Policy:")[1].trim() ?? "";
  };
  const sources = (csp: string, name: string) => csp.split(";").map((d) => d.trim()).find((d) => d.startsWith(name + " "))?.split(/\s+/).slice(1) ?? [];
  const hash = async (s: string) => `'sha256-${btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)))))}'`;

  it("allows each inline script and style by its hash, and the same hosts as the beta page", async () => {
    const csp = launchCSP;
    const beta = policy("/beta");
    for (const s of [...launchHtml.matchAll(/<script>([\s\S]*?)<\/script>/g)]) expect(sources(csp, "script-src")).toContain(await hash(s[1]));
    for (const s of [...launchHtml.matchAll(/<style>([\s\S]*?)<\/style>/g)]) expect(sources(csp, "style-src")).toContain(await hash(s[1]));
    for (const m of launchHtml.matchAll(/<[a-z][^>]*\sstyle="([^"]*)"/g)) expect(sources(csp, "style-src")).toContain(await hash(m[1]));
    expect(launchHtml).not.toMatch(/<script\s[^>]*src=/);  // no outside script tag in the page itself
    const hosts = (c: string, n: string) => sources(c, n).filter((x) => !x.startsWith("'sha256-"));
    for (const name of ["script-src", "connect-src", "frame-src", "img-src", "media-src", "default-src"]) expect(hosts(csp, name), name).toEqual(hosts(beta, name));
    expect(csp).not.toContain("unsafe-inline");
    expect(csp).not.toContain("unsafe-eval");
    expect(csp).not.toContain("itunes.apple.com");  // the page's song lookup stays blocked: no new third party
  });

  it("builds no style attribute from a computed value, and asks no outside host for the song", () => {
    // A hash cannot cover a value made at run time: built markup carries data-st, set through the CSSOM.
    expect(launchHtml).not.toMatch(/\sstyle="[^"]*'\s*\+/);
    expect(launchHtml).toContain("e.style.cssText=e.getAttribute('data-st')");
    expect(launchHtml).not.toMatch(/itunes\.apple\.com|mzstatic\.com|previewUrl/);  // left out until Jason decides
  });

  it("finds every file the page links, in /launch/ or at the root; no privacy copy", () => {
    const links = [...launchHtml.matchAll(/\s(?:href|src|poster)="([^"#][^"]*)"|url\(([^)"':]+)\)/g)].map((m) => m[1] ?? m[2])
      .filter((l) => !/^[a-z]+:/.test(l) && /[./]/.test(l));
    expect(links.length).toBeGreaterThan(5);
    for (const link of links) {
      const path = new URL(link, "https://getmypod.app/").pathname;
      const found = files.has("/launch" + path) || files.has(path) || (path.endsWith("/index.html") && files.has(path)) || (path.endsWith("/") && files.has(path + "index.html"));  // SEO pages: a folder
      expect(found, link).toBe(true);
    }
    expect(files.has("/launch/privacy/index.html")).toBe(false);  // the footer link goes to the frozen /privacy/
    expect(files.has("/launch/og.png")).toBe(true);
  });

  it("keeps every public/_headers line under Cloudflare's 2000-character limit", () => {
    for (const line of headers.split("\n")) expect(line.length).toBeLessThanOrEqual(2000);
  });

  it("keeps run_worker_first the same as workerFirstPaths, and LAUNCH_PAGE on live and on the test server", () => {
    const config = JSON.parse(wrangler.replace(/^\s*\/\/.*$/gm, "")) as { assets: { run_worker_first: string[] }; vars: Record<string, string>; env: { test: { vars: Record<string, string> } } };
    expect(config.assets.run_worker_first).toEqual(workerFirstPaths);
    expect(config.vars.LAUNCH_PAGE).toBe("1");  // live since Jason's OK, 21:54 JST 12-06
    expect(config.env.test.vars.LAUNCH_PAGE).toBe("1");
  });
});

// The launch page brought up to the website draft of 12-06 (Jason "ok" 21:53 JST 12-06).
describe("launch page text and votes, as the beta page", () => {
  const text = launchHtml.replace(/data:[^"')]+/g, "");

  it("says Try free on all three download buttons, and the new requirements line", () => {
    expect(text.match(/>Try free<\/a>/g)).toHaveLength(3);
    expect(text).not.toMatch(/>Try it( first)?<\/a>/);
    expect(text).toContain('<p class="note">macOS 15 or later<br>Works with Spotify Premium, Apple Music <span class="nw">or the music on your Mac</span></p>');
    expect(text).toContain("Music on your Mac</li></ul>");
    expect(text).toContain('<p class="macnote"><b>myPod is for Mac and iPhone.</b>');
  });

  it("sells the iPhone app: every App Store button opens our app, and its price is the same everywhere", () => {
    const store = "https://apps.apple.com/app/id6840238201";
    const buttons = [...text.matchAll(/<a class="store" href="([^"]+)">/g)].map((m) => m[1]);
    expect(buttons).toEqual([store, store, store, store]);  // the iPhone hero, its section, Get myPod, the bottom bar
    expect(text).toContain(`"downloadUrl":"${store}"`);
    expect(new Set(text.match(/\$4\.\d\d/g))).toEqual(new Set(["$4.99"]));
    expect(text).toContain('"price":"4.99"');
  });

  it("opens Stripe from both Buy buttons, the hero's and the price section's, with one handler (Jason 01:22 JST 12-08)", () => {
    expect(text.match(/<a class="cta" href="#checkout">Buy myPod · \$9\.99<\/a>/g)).toHaveLength(2);
    expect(text).toContain('<a class="cta" href="#checkout">Buy myPod · $9.99</a><a class="cta tryh" href="#download">');  // the hero
    expect(text).not.toContain('href="#buy"');
    expect(buySelector).toBe('a[href="#checkout"]');
    expect(wireJs).toContain("document.querySelectorAll(buySelector)");
    // A failure line in the hero goes under both buttons; in the price section, under Buy as before.
    expect(wireJs).toContain("const hero = a.closest(\".hero .row\");");
    expect(wireJs).toContain("(hero?.querySelector(\".tryh\") ?? a).after(line);");
    // Phones, Windows and Linux: the hero's buttons stay hidden (the email form shows), as before.
    expect(text).toContain("c=document.querySelectorAll('.row > a.cta')");
  });

  it("marks phones' and Windows/Linux visitors' page with the same test as the beta page (notMac)", () => {
    const inline = text.match(/var nm=\(function\(t\)\{return (.*?)\}\)\(/)?.[1];
    expect(inline).toBeDefined();
    const same = new Function("t", `return ${inline}`) as (t: string) => boolean;
    for (const [ua, platform] of [["Mozilla/5.0 (Windows NT 10.0; Win64; x64)", ""], ["Mozilla/5.0 (X11; Linux x86_64)", "Linux"],
      ["Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", "macOS"], ["Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", ""],
      ["Mozilla/5.0 (Linux; Android 15; Pixel 9)", "Android"], ["Mozilla/5.0 (X11; CrOS x86_64 16002.0.0)", "Chrome OS"]]) {
      expect(same(`${platform} ${ua}`), ua).toBe(notMac(ua, platform));
    }
    expect(text).toContain("document.body.classList.add('nomac')");
  });

  it("has the beta page's What's next: both built cards, and every vote card is a known item", () => {
    expect(text.match(/<p class="sl done">now in myPod<\/p>/g)).toHaveLength(2);
    expect(text).not.toContain("now in the beta");
    const cards = [...text.matchAll(/<div class="sc" data-v="([^"]+)">.*?<h3>([^<]+)<\/h3>/g)].map((m) => [m[1], m[2]]);
    expect(cards.map((c) => c[0])).toEqual(["radio", "like-from-wheel", "more-colors"]);
    for (const [item, title] of cards) expect((voteItems as Record<string, string>)[title!], title).toBe(item);
    expect(text).toContain('<div class="fu" hidden><p>Which color first?</p>');
    expect(text).not.toMatch(/local only|nothing is sent or stored|button class="vb sb"/);  // the old drawing-only votes are gone
  });

  it("votes through our server only, with the beta page's logic and a fresh bot check per vote", () => {
    expect(votesJs).toMatch(/from "\.\.\/beta-page\/logic\.js"/);
    expect(votesJs).toContain('import { loadTurnstile } from "./wire.js";');
    expect(votesJs).toContain('api + "/v1/votes"');
    expect(votesJs).toContain('post("/v1/vote", { item, human: token })');
    expect(votesJs).not.toMatch(/innerHTML|https?:\/\/|MOCK|window\.fetch\s*=/);
  });
});
