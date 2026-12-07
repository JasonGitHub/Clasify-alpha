/// <reference types="vite/client" />
import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import wrangler from "../wrangler.jsonc?raw";
import launchHtml from "../public/launch/index.html?raw";
import wireJs from "../public/launch-page/wire.js?raw";
import { launchLink } from "../public/launch-page/logic.js";
import { forgetBeta } from "../src/beta";
import { forgetLaunch, keepLaunch, launchDMG, launchDownload, launchFeedURL, launchKeep } from "../src/launchfeed";

// Launch: with LAUNCH_FEED "1", the launch page's and the ticket page's Download give the launch
// build (dl.getmypod.app/launch/latest.json). Off: as before. /beta never changes.

const dmg = "https://dl.getmypod.app/launch/myPod-601.dmg";
const feed = { build: 601, date: "2026-12-07T12:00:00Z", file: "myPod-601.dmg", url: dmg };
const on = { LAUNCH_FEED: "1" };
let asked: string[];
const answer = (status: number, body: unknown) => (async (input: RequestInfo | URL) => {
  asked.push(String(input));
  return new Response(typeof body === "string" ? body : JSON.stringify(body), { status });
}) as typeof fetch;
const down = (async () => { asked.push("down"); throw new Error("offline"); }) as typeof fetch;

function assets() {
  return { fetch: async (input: RequestInfo | URL, init?: RequestInit) => {
    const path = new URL(new Request(input as RequestInfo, init).url).pathname;
    if (path === "/launch/") return new Response('<body><a href="#download">Try it first</a><ol class="steps"><li>Open</li><li data-beta-step>Type your email</li></ol></body>', { headers: { "Content-Type": "text/html" } });
    if (path === "/launch/thanks") return new Response('<body><a class="dl" href="#" data-dl>Download myPod</a></body>', { headers: { "Content-Type": "text/html" } });
    return new Response("not found", { status: 404 });
  } } as unknown as Fetcher;
}
async function page(path: string, vars: Partial<Env>) {
  const worker = (await import("../src/index")).default;
  const r = await worker.fetch(new Request(`https://getmypod.app${path}`), { ...env, ASSETS: assets(), TEST_SERVER: "1", TEST_BUILD: "999", LAUNCH_PAGE: "1", ...vars } as Env);
  return r.text();
}

beforeEach(async () => {
  asked = [];
  forgetLaunch();
  forgetBeta();
  await env.DB.prepare("DELETE FROM accounts").run();
  await env.DB.prepare("INSERT INTO beta_feed (id, build, url, checked_at) VALUES (1, NULL, NULL, ?) ON CONFLICT(id) DO UPDATE SET build = NULL, url = NULL, checked_at = excluded.checked_at").bind(Date.now()).run();
});

describe("launch feed", () => {
  it("is off unless LAUNCH_FEED is \"1\"; live and test are on (Jason 23:18 JST 12-07), the tests off", async () => {
    expect(wrangler.match(/"LAUNCH_FEED": "1"/g)).toHaveLength(2);
    expect(wrangler).not.toMatch(/"LAUNCH_FEED": "0"/);
    expect(env.LAUNCH_FEED).toBe("0");
    for (const LAUNCH_FEED of [undefined, "", "0", "true", " 1"]) expect(await launchDownload({ LAUNCH_FEED }, answer(200, feed), 0)).toBeNull();
    expect(asked).toEqual([]);  // off: never read
  });

  it("reads launch/latest.json once a minute per isolate", async () => {
    expect(await launchDownload(on, answer(200, feed), 1_000)).toBe(dmg);
    expect(await launchDownload(on, answer(200, { ...feed, build: 602, url: dmg.replace("601", "602") }), 1_000 + launchKeep - 1)).toBe(dmg);
    expect(await launchDownload(on, answer(200, { ...feed, build: 602, url: dmg.replace("601", "602") }), 1_000 + launchKeep)).toBe(dmg.replace("601", "602"));
    expect(asked).toEqual([launchFeedURL, launchFeedURL]);
  });

  it("takes only a dl.getmypod.app/launch/ DMG with a build; no answer keeps the last good link", async () => {
    for (const url of ["https://dl.getmypod.app/beta/myPod-beta-601.dmg", "http://dl.getmypod.app/launch/a.dmg", "https://evil.example/launch/a.dmg",
      "https://dl.getmypod.app:444/launch/a.dmg", "https://x@dl.getmypod.app/launch/a.dmg", "https://dl.getmypod.app/launch/a.dmg?x=1", "https://dl.getmypod.app/launch/", 42]) {
      expect(launchDMG(url), String(url)).toBeNull();
      expect(launchLink({ launch: url }), String(url)).toBeNull();
    }
    expect(launchLink({ launch: dmg })).toBe(dmg);
    expect(launchLink({ taken: 1 })).toBeNull();
    let now = 0;
    for (const bad of [{ ...feed, build: 0 }, { ...feed, build: "601" }, { url: dmg }, "not json"]) {
      forgetLaunch();
      expect(await launchDownload(on, answer(200, bad), now += launchKeep)).toBeNull();
    }
    expect(await launchDownload(on, answer(404, "no"), now += launchKeep)).toBeNull();
    expect(await launchDownload(on, answer(200, feed), now += launchKeep)).toBe(dmg);
    expect(await launchDownload(on, answer(503, "down"), now += launchKeep)).toBe(dmg);
    expect(await launchDownload(on, down, now += launchKeep)).toBe(dmg);
    const broken = (async () => { asked.push("broken"); return new Response(new ReadableStream({ start(c) { c.error(new Error("cut")); } })); }) as typeof fetch;
    expect(await launchDownload(on, broken, now += launchKeep)).toBe(dmg);  // Codex: a body that broke off keeps the link
  });

  it("shares one read between callers at the same time (Codex)", async () => {
    const calls = await Promise.all(Array.from({ length: 10 }, () => launchDownload(on, answer(200, feed), 5_000)));
    expect(calls).toEqual(Array(10).fill(dmg));
    expect(asked).toEqual([launchFeedURL]);
  });

  it("a launch read later than the fill wait leaves the links to the pages' own script (Codex)", async () => {
    const slow = (() => new Promise<Response>((resolve) => setTimeout(() => resolve(new Response(JSON.stringify(feed))), 2_500))) as typeof fetch;
    const worker = await import("../src/launch");
    const req = (p: string) => new Request(`https://getmypod.app${p}`);
    const vars = { ...env, TEST_SERVER: "1", TEST_BUILD: "999", LAUNCH_PAGE: "1", ...on } as Env;
    const late = await (await worker.launchRoute(req("/"), vars, assets(), slow))!.text();
    expect(late).toContain('<a href="#download" data-download="">');
    expect(late).toContain("<li data-beta-step>");  // wire.js decides
    forgetLaunch();
    expect(await (await worker.launchRoute(req("/thanks"), vars, assets(), slow))!.text()).toContain('href="#" data-dl>');
  });

  it("on: the launch page and the ticket page give the launch build, also when the beta is full", async () => {
    await env.DB.prepare("INSERT INTO accounts (id, email, state, seat, created_at) VALUES ('a', 'sam@example.com', 'active', 1, 0)").run();
    keepLaunch(dmg);
    const home = await page("/", { ...on, CAP: "1" });
    expect(home).toContain(`<a href="${dmg}" data-download="">Try it first`);
    expect(home).toContain('<ol class="steps"><li>Open</li></ol>');  // the launch build: no email step
    expect(await page("/thanks", { ...on, CAP: "1" })).toContain(`<a class="dl" href="${dmg}" data-dl>`);
  });

  it("on with no launch feed, or off: the beta rules as before", async () => {
    keepLaunch(null);
    expect(await page("/", on)).toContain('<a href="https://dl.getmypod.app/beta/myPod-beta-999.dmg" data-download="">');
    expect(await page("/", on)).toContain("<li data-beta-step>Type your email</li>");  // the beta build keeps step 4
    expect(await page("/thanks", on)).toContain('href="https://dl.getmypod.app/beta/myPod-beta-999.dmg" data-dl>');
    keepLaunch(dmg);
    expect(await page("/", {})).toContain('<a href="https://dl.getmypod.app/beta/myPod-beta-999.dmg" data-download="">');
    expect(await page("/", {})).toContain("<li data-beta-step>Type your email</li>");
    expect(await page("/thanks", {})).toContain('href="https://dl.getmypod.app/beta/myPod-beta-999.dmg" data-dl>');
  });

  it("the real page: only Install step 4 (the email) is the beta build's; wire.js drops it for the launch build", () => {
    expect(launchHtml.match(/data-beta-step/g)).toHaveLength(1);
    expect(launchHtml).toContain('<li>Open myPod and log in to your music.</li><li data-beta-step>Type your email, then click the link in the mail.</li></ol>');
    expect(wireJs).toMatch(/if \(launch\) for \(const step of document\.querySelectorAll\(betaStepSelector\)\) step\.remove\(\)/);
  });

  it("/v1/beta carries the launch build only when on, for the pages' own fill", async () => {
    const worker = (await import("../src/index")).default;
    const beta = async (vars: Partial<Env>) => (await worker.fetch(new Request("https://api.getmypod.app/v1/beta"), { ...env, TEST_SERVER: "1", TEST_BUILD: "999", ...vars } as Env)).json();
    keepLaunch(dmg);
    expect(await beta({})).not.toHaveProperty("launch");
    expect(await beta(on)).toMatchObject({ build: 999, launch: dmg });
  });
});
