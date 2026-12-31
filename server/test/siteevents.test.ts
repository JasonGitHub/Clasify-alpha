import { env } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { downloadPath, linkDownloadPath, visitPath } from "../public/beta-page/logic.js";
import { sha256, token } from "../src/activation";
import { countLinkOpen } from "../src/links";
import { badAgent, countryOf, defaultDayCap, deviceOf, perNetworkDay, posthogHost, sendSiteEvent, siteVisit, type SiteDeps } from "../src/siteevents";

// Step 1 of "all our data in PostHog" (Jason 02:26-02:27 JST 12-04): site_visit, link_open, download_pressed.

const mac = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15";
const iphone = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1";
const windows = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";

let clock = Date.UTC(2026, 11, 4, 3);
type Sent = { url: string; body: { api_key: string; batch: { event: string; timestamp: string; properties: Record<string, unknown> }[] } };
let sent: Sent[] = [];
let answer = () => Promise.resolve(new Response("{}", { status: 200 }));
const fetcher = (async (url: string, init: RequestInit) => {
  sent.push({ url: String(url), body: JSON.parse(String(init.body)) });
  expect(init.signal).toBeInstanceOf(AbortSignal);  // a short timeout, never a long wait
  return answer();
}) as unknown as typeof fetch;
const deps = (): SiteDeps => ({ now: clock, hash: sha256, newSalt: token, fetcher });
const on = { ...env, POSTHOG_KEY: "phc_test" } as Env;
const ask = (ua: string | null = mac, ip = "203.0.113.7", country = "JP") => {
  const headers: Record<string, string> = { "CF-Connecting-IP": ip };
  if (ua !== null) headers["User-Agent"] = ua;
  const request = new Request("https://api.getmypod.app/v1/visit", { method: "POST", headers });
  Object.defineProperty(request, "cf", { value: { country } });
  return request;
};
const props = () => sent.map((s) => s.body.batch[0].properties);

beforeEach(async () => {
  clock = Date.UTC(2026, 11, 4, 3);
  sent = [];
  answer = () => Promise.resolve(new Response("{}", { status: 200 }));
  await env.DB.batch(["site_event_tries", "site_event_days", "link_opens", "link_downloads", "link_tries", "vote_salts"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
});

describe("the checks", () => {
  it("drops bad user agents (bot test step 1) and keeps real browsers", () => {
    for (const bad of [null, "", " ", "curl/8.4.0", "Wget/1.21", "python-requests/2.31", "Go-http-client/2.0", "HeadlessChrome/120",
      "Mozilla/5.0 (compatible; Googlebot/2.1)", "facebookexternalhit/1.1 Preview", "sitewatch/1.0", "UptimeMonitor", "Spider",
      "Mozilla/5.0 (iPhone; CPU iPhone OS 15_8 like Mac OS X)", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_14_6) Safari",
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_10)"]) {
      expect(badAgent(bad), String(bad)).toBe(true);
    }
    for (const good of [mac, iphone, windows, "Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0",
      "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36"]) {
      expect(badAgent(good), good).toBe(false);
    }
  });

  it("names the device mac, phone or other, and the country from Cloudflare", () => {
    expect(deviceOf(mac)).toBe("mac");
    expect(deviceOf(iphone)).toBe("phone");
    expect(deviceOf("Mozilla/5.0 (iPad; CPU OS 18_1 like Mac OS X)")).toBe("phone");
    expect(deviceOf("Mozilla/5.0 (Linux; Android 15) Mobile")).toBe("phone");
    expect(deviceOf(windows)).toBe("other");
    expect(deviceOf(null)).toBe("other");
    expect(countryOf(ask(mac, "1.2.3.4", "US"))).toBe("US");
    expect(countryOf(ask(mac, "1.2.3.4", "<b>"))).toBe("unknown");
    expect(countryOf(new Request("https://x.example/"))).toBe("unknown");
  });
});

describe("sendSiteEvent", () => {
  it("sends nothing with no key, on the test server, or for a bot", async () => {
    expect(await sendSiteEvent(env, ask(), "site_visit", { page: "beta" }, deps())).toBe("off");
    expect(await sendSiteEvent({ ...on, TEST_SERVER: "1" } as Env, ask(), "site_visit", { page: "beta" }, deps())).toBe("off");
    expect(await sendSiteEvent(on, ask("curl/8.4.0"), "site_visit", { page: "beta" }, deps())).toBe("bot");
    expect(await sendSiteEvent(on, ask(null), "site_visit", { page: "beta" }, deps())).toBe("bot");
    expect(sent).toHaveLength(0);
  });

  it("sends one event to PostHog with no person data", async () => {
    expect(await sendSiteEvent(on, ask(), "link_open", { link: "hn", country: "JP" }, deps())).toBe("sent");
    expect(sent).toHaveLength(1);
    const [{ url, body }] = sent;
    expect(url).toBe(posthogHost);
    expect(body.api_key).toBe("phc_test");
    expect(body.batch).toHaveLength(1);
    expect(body.batch[0].event).toBe("link_open");
    expect(body.batch[0].timestamp).toBe(new Date(clock).toISOString());
    const p = body.batch[0].properties;
    expect(Object.keys(p).sort()).toEqual(["$geoip_disable", "$process_person_profile", "country", "distinct_id", "link"]);
    expect(p.$process_person_profile).toBe(false);
    expect(p.$geoip_disable).toBe(true);
    expect(p.distinct_id).toMatch(/^[0-9a-f]{64}$/);
    expect(JSON.stringify(body)).not.toContain("203.0.113.7");
    expect(JSON.stringify(body)).not.toContain("Macintosh");
  });

  it("keeps one visitor id a day per network and user agent, and a new one the next day", async () => {
    await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps());
    await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps());
    await sendSiteEvent(on, ask(iphone), "site_visit", { page: "beta" }, deps());
    clock += 24 * 60 * 60_000;
    await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps());
    const ids = props().map((p) => p.distinct_id);
    expect(ids[0]).toBe(ids[1]);
    expect(ids[2]).not.toBe(ids[0]);
    expect(ids[3]).not.toBe(ids[0]);
  });

  it("drops events past the network's limit of the day, per kind", async () => {
    for (let i = 0; i < perNetworkDay.download_pressed; i++) {
      expect(await sendSiteEvent(on, ask(), "download_pressed", { link: "direct" }, deps())).toBe("sent");
    }
    expect(await sendSiteEvent(on, ask(), "download_pressed", { link: "direct" }, deps())).toBe("limit");
    expect(await sendSiteEvent(on, ask(iphone), "download_pressed", { link: "direct" }, deps())).toBe("limit");  // the same network
    expect(await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps())).toBe("sent");  // another kind
    expect(await sendSiteEvent(on, ask(mac, "198.51.100.9"), "download_pressed", { link: "direct" }, deps())).toBe("sent");  // another network
    clock += 24 * 60 * 60_000;
    expect(await sendSiteEvent(on, ask(), "download_pressed", { link: "direct" }, deps())).toBe("sent");  // the next day
    expect(sent).toHaveLength(perNetworkDay.download_pressed + 3);
  });

  it("drops events past the day's cap, all networks together", async () => {
    expect(defaultDayCap).toBe(30_000);
    const small = { ...on, SITE_EVENTS_DAY: "2" } as Env;
    expect(await sendSiteEvent(small, ask(mac, "192.0.2.1"), "site_visit", { page: "beta" }, deps())).toBe("sent");
    expect(await sendSiteEvent(small, ask(mac, "192.0.2.2"), "site_visit", { page: "beta" }, deps())).toBe("sent");
    expect(await sendSiteEvent(small, ask(mac, "192.0.2.3"), "site_visit", { page: "beta" }, deps())).toBe("full");
    clock += 24 * 60 * 60_000;
    expect(await sendSiteEvent(small, ask(mac, "192.0.2.3"), "site_visit", { page: "beta" }, deps())).toBe("sent");
    expect(sent).toHaveLength(3);
  });

  it("deletes limit rows older than 2 days", async () => {
    await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps());
    clock += 3 * 24 * 60 * 60_000;
    await sendSiteEvent(on, ask(mac, "198.51.100.9"), "site_visit", { page: "beta" }, deps());
    const days = (await env.DB.prepare("SELECT day FROM site_event_tries UNION ALL SELECT day FROM site_event_days").all<{ day: string }>()).results;
    expect(new Set(days.map((d) => d.day))).toEqual(new Set([new Date(clock).toISOString().slice(0, 10)]));
  });

  it("counts each failed send per day with its last status (0: no answer), and never stores the key or body", async () => {
    const failures = async () => env.DB.prepare("SELECT day, n, failed, last_status FROM site_event_days").first<Record<string, unknown>>();
    expect(await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps())).toBe("sent");
    expect(await failures()).toMatchObject({ n: 1, failed: 0, last_status: null });
    answer = () => Promise.resolve(new Response("bad key", { status: 401 }));
    expect(await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps())).toBe("failed");
    expect(await failures()).toMatchObject({ n: 2, failed: 1, last_status: 401 });
    answer = () => Promise.reject(new DOMException("timed out", "TimeoutError"));
    expect(await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps())).toBe("failed");
    expect(await failures()).toMatchObject({ n: 3, failed: 2, last_status: 0 });
    const throws = (() => { throw new TypeError("Illegal invocation"); }) as unknown as typeof fetch;  // a throw before any answer
    expect(await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, { ...deps(), fetcher: throws })).toBe("failed");
    expect(await failures()).toMatchObject({ n: 4, failed: 3, last_status: 0 });
    const all = JSON.stringify((await env.DB.prepare("SELECT * FROM site_event_days").all()).results);
    expect(all).not.toContain("phc_test");
  });

  it("trims the key, as the app does", async () => {
    expect(await sendSiteEvent({ ...env, POSTHOG_KEY: " phc_test\n" } as Env, ask(), "site_visit", { page: "beta" }, deps())).toBe("sent");
    expect(sent[0].body.api_key).toBe("phc_test");
    expect(await sendSiteEvent({ ...env, POSTHOG_KEY: " \n" } as Env, ask(), "site_visit", { page: "beta" }, deps())).toBe("off");
  });

  it("drops a PostHog failure or a throw, with no retry", async () => {
    answer = () => Promise.resolve(new Response("no", { status: 500 }));
    expect(await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps())).toBe("failed");
    answer = () => Promise.reject(new Error("down"));
    expect(await sendSiteEvent(on, ask(), "site_visit", { page: "beta" }, deps())).toBe("failed");
    expect(sent).toHaveLength(2);
    const broken = { ...on, DB: { batch: () => Promise.reject(new Error("db")), prepare: () => ({ bind: () => ({}) }) } } as unknown as Env;
    expect(await sendSiteEvent(broken, ask(), "site_visit", { page: "beta" }, deps())).toBe("failed");
  });
});

describe("site_visit", () => {
  it("takes only the five pages, and a link only when it was opened today's way", async () => {
    expect(await siteVisit(on, ask(), { page: "admin" }, deps())).toBe("bad");
    expect(await siteVisit(on, ask(), {}, deps())).toBe("bad");
    expect(sent).toHaveLength(0);
    await countLinkOpen(env.DB, "hn", "192.0.2.50", clock, sha256, token);
    for (const page of ["beta", "home", "activate", "launch", "iphone"]) expect(await siteVisit(on, ask(), { page, link: "hn" }, deps())).toBe("sent");
    expect(await siteVisit(on, ask(iphone, "198.51.100.9", "US"), { page: "beta", link: "r/neveropened" }, deps())).toBe("sent");
    expect(await siteVisit(on, ask(windows, "198.51.100.10", "DE"), { page: "beta", link: "<script>" }, deps())).toBe("sent");
    const all = props().map(({ distinct_id: _, ...p }) => p);
    expect(all[0]).toEqual({ $process_person_profile: false, $geoip_disable: true, page: "beta", link: "hn", device: "mac", country: "JP" });
    expect(all.map((p) => p.page)).toEqual(["beta", "home", "activate", "launch", "iphone", "beta", "beta"]);
    expect(all.slice(5).map((p) => [p.link, p.device, p.country])).toEqual([["direct", "phone", "US"], ["direct", "other", "DE"]]);
  });
});

describe("the Worker", () => {
  const html = '<html><body class="one hm loading"><div id="spots" class="spots"></div></body></html>';
  const assets = { fetch: async (r: Request) => new URL(r.url).pathname.startsWith("/beta")
    ? new Response(html, { headers: { "Content-Type": "text/html" } }) : new Response("Not found", { status: 404 }) } as unknown as Fetcher;
  let posted: Sent[] = [];

  beforeEach(() => {
    posted = [];
    // Like the Workers runtime: the global fetch called as a method of another object
    // (`deps.fetcher(...)`) throws "Illegal invocation". The live site_visit sends were lost this way.
    vi.spyOn(globalThis, "fetch").mockImplementation(async function (this: unknown, url, init) {
      if (this !== undefined && this !== globalThis) throw new TypeError("Illegal invocation: function called with incorrect `this` reference.");
      if (String(url) === posthogHost) posted.push({ url: String(url), body: JSON.parse(String(init?.body)) });
      return new Response("{}", { status: 200 });
    });
  });
  afterEach(() => { vi.restoreAllMocks(); });

  async function visit(url: string, init: RequestInit = {}, vars: Partial<Env> = { POSTHOG_KEY: "phc_test" }) {
    const worker = (await import("../src/index")).default;
    const work: Promise<unknown>[] = [];
    const ctx = { waitUntil: (p: Promise<unknown>) => work.push(p), passThroughOnException: () => {} } as unknown as ExecutionContext;
    const headers = { "CF-Connecting-IP": "203.0.113.7", "User-Agent": mac, ...(init.headers as Record<string, string> ?? {}) };
    const answer = await worker.fetch(new Request(url, { redirect: "manual", ...init, headers }), { ...env, ASSETS: assets, ...vars } as Env, ctx);
    await Promise.all(work);
    return answer;
  }
  const post = (path: string, body: object, headers: Record<string, string> = {}) => visit(`https://api.getmypod.app${path}`,
    { method: "POST", body: JSON.stringify(body), headers: { Origin: "https://getmypod.app", "Content-Type": "text/plain;charset=UTF-8", ...headers } });
  const events = (): Record<string, unknown>[] => posted.map((p) => ({ event: p.body.batch[0].event, ...p.body.batch[0].properties, distinct_id: undefined }));

  it("site_visit comes from the page script's POST, never from the HTML GET", async () => {
    expect((await visit("https://getmypod.app/beta")).status).toBe(200);
    expect(posted).toHaveLength(0);
    const answer = await post(visitPath, { page: "beta" });
    expect(await answer.json()).toEqual({ result: "ok" });
    expect(answer.headers.get("Access-Control-Allow-Origin")).toBe("https://getmypod.app");
    expect(events()).toMatchObject([{ event: "site_visit", page: "beta", link: "direct", device: "mac" }]);
    await post(visitPath, { page: "beta" }, { "User-Agent": "curl/8.4.0" });
    expect(posted).toHaveLength(1);  // a bot gets the same answer and sends nothing
  });

  it("link_open goes with a short-link redirect that counted, not with HEAD or a key past the caps", async () => {
    expect((await visit("https://getmypod.app/hn")).status).toBe(302);
    await visit("https://getmypod.app/hn", { method: "HEAD" });
    for (const name of ["aa", "bb", "cc"]) await visit(`https://getmypod.app/r/${name}`);  // r/cc: the network's 4th new key today
    await visit("https://getmypod.app/hn");  // seen today: the open still went to D1 before, so it goes again
    expect(events()).toMatchObject([{ event: "link_open", link: "hn" }, { link: "r/aa" }, { link: "r/bb" }, { link: "hn" }]);
    expect(posted).toHaveLength(4);
  });

  it("download_pressed goes with every Download press; the D1 count only with a short link", async () => {
    expect(await (await post(downloadPath, {})).json()).toEqual({ result: "direct" });
    await visit("https://getmypod.app/hn");
    expect(await (await post(downloadPath, { link: "hn" })).json()).toEqual({ result: "ok" });
    expect(await (await post(linkDownloadPath, { link: "hn" })).json()).toEqual({ result: "seen" });  // a page from before /v1/download
    expect(await (await post(downloadPath, { link: "r/neveropened" })).json()).toEqual({ result: "full" });
    const downloads = events().filter((e) => e.event === "download_pressed");
    expect(downloads.map((e) => e.link)).toEqual(["direct", "hn", "hn", "direct"]);
    expect(downloads[0]).toMatchObject({ device: "mac" });
    const counted = (await env.DB.prepare("SELECT SUM(count) AS n FROM link_downloads").first<{ n: number }>())!.n;
    expect(counted).toBe(1);
  });

  it("a visit through the real route reaches PostHog, and the day counts it as sent, not failed", async () => {
    expect(await (await post(visitPath, { page: "beta" })).json()).toEqual({ result: "ok" });
    expect(events()).toMatchObject([{ event: "site_visit", page: "beta" }]);
    const day = await env.DB.prepare("SELECT n, failed, last_status FROM site_event_days").first();
    expect(day).toEqual({ n: 1, failed: 0, last_status: null });
  });

  it("sends nothing without POSTHOG_KEY, and the pages answer the same", async () => {
    const vars = {};
    expect(await (await visit(`https://api.getmypod.app${visitPath}`, { method: "POST", body: '{"page":"beta"}' }, vars)).json()).toEqual({ result: "ok" });
    expect((await visit("https://getmypod.app/hn", {}, vars)).status).toBe(302);
    expect(posted).toHaveLength(0);
  });
});
