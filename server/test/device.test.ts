import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { launchCSP, macPath, tabletHash, tabletScript } from "../src/launch";

// "/" opens the page that fits the device (Jason 15:45 and 15:51 JST 12-31).

const safari = "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1";
const ua = {
  mac: `Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) ${safari} Safari/605.1.15`,
  iphone: `Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) ${safari} Mobile/15E148 Safari/604.1`,
  oldIphone: "Mozilla/5.0 (iPhone; CPU iPhone OS 15_8 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1",
  ipad: `Mozilla/5.0 (iPad; CPU OS 18_1 like Mac OS X) ${safari} Mobile/15E148 Safari/604.1`,
  android: "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36",
  windows: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36",
  linux: "Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0",
};
const google = "Mozilla/5.0 (Linux; Android 6.0.1; Nexus 5X Build/MMB29P) AppleWebKit/537.36 Chrome/140.0.0.0 Mobile Safari/537.36 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)";

const assets = { fetch: async () => new Response("<html><head><title>Mac</title></head><body></body></html>", { headers: { "Content-Type": "text/html" } }) } as unknown as Fetcher;
async function open(path: string, agent: string | null, from?: string, method = "GET", vars: Partial<Env> = {}) {
  const worker = (await import("../src/index")).default;
  const headers = new Headers(from ? { "Sec-Fetch-Site": from } : {});
  if (agent !== null) headers.set("User-Agent", agent);
  const answer = await worker.fetch(new Request(`https://getmypod.app${path}`, { method, headers, redirect: "manual" }), { ...env, LAUNCH_PAGE: "1", ASSETS: assets, ...vars } as Env);
  return { status: answer.status, to: answer.headers.get("Location"), headers: answer.headers, text: await answer.text() };
}

beforeEach(async () => {
  await env.DB.prepare("INSERT INTO beta_feed (id, build, url, checked_at) VALUES (1, NULL, NULL, ?) ON CONFLICT(id) DO UPDATE SET build = NULL, url = NULL, checked_at = excluded.checked_at").bind(Date.now()).run();
});

describe('"/" opens the page that fits the device', () => {
  for (const name of ["iphone", "oldIphone", "ipad", "android", "windows", "linux"] as const) {
    it(`${name}: the iPhone page, with the query kept`, async () => {
      for (const from of [undefined, "none", "cross-site"]) expect(await open("/", ua[name], from)).toMatchObject({ status: 302, to: "/iphone/" });
      const answer = await open("/?from=r%2Fipodclassic", ua[name], "cross-site");
      expect(answer.to).toBe("/iphone/?from=r%2Fipodclassic");
      expect([answer.headers.get("Cache-Control"), answer.headers.get("Vary")]).toEqual(["no-store", "User-Agent, Sec-Fetch-Site"]);
      expect((await open("/", ua[name], undefined, "HEAD")).to).toBe("/iphone/");
    });
    it(`${name}: the Mac page for the switch, our own links and an invite`, async () => {
      for (const path of [macPath, "/?for=mac"]) for (const from of [undefined, "cross-site"]) expect((await open(path, ua[name], from)).status, path).toBe(200);
      expect((await open("/", ua[name], "same-origin")).status).toBe(200);
      expect((await open("/?invite=sam", ua[name], "cross-site")).status).toBe(200);
    });
  }

  it("a Mac, a crawler, a tool and an unknown agent get the Mac page", async () => {
    for (const agent of [ua.mac, google, "facebookexternalhit/1.1", "curl/8.7.1", "", null]) expect((await open("/", agent)).status, String(agent)).toBe(200);
  });

  it("an iPad that says Macintosh: the page's first script sends it on, on a fresh visit only", async () => {
    const page = await open("/", ua.mac);
    expect(page.headers.get("Vary")).toBe("User-Agent, Sec-Fetch-Site");  // kept 30 s: never for another kind of visit
    expect(page.text).toContain(`<head><script>${tabletScript}</script>`);
    for (const path of [macPath, "/?for=mac"]) expect((await open(path, ua.mac)).text, path).not.toContain(tabletScript);
    expect((await open("/", ua.mac, "same-origin")).text).not.toContain(tabletScript);
    const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(tabletScript));
    expect(tabletHash).toBe(`'sha256-${btoa(String.fromCharCode(...new Uint8Array(digest)))}'`);
    expect(launchCSP).toContain(tabletHash);
  });

  it("/mac is the Mac page itself, with its wiring; /mac/ goes to it with the query kept", async () => {
    const page = await open(macPath, ua.iphone, "none");
    expect(page.text).toContain("<title>Mac</title>");
    expect(page.text).toContain("/launch-page/wire.js");
    expect(page.headers.get("Content-Security-Policy")).toBe(launchCSP);
    expect(await open("/mac/?from=x", ua.iphone)).toMatchObject({ status: 308, to: "/mac?from=x" });
    expect((await open(macPath, ua.mac, undefined, "GET", { LAUNCH_PAGE: "" })).status).toBe(404);
  });

  it("no other path moves, and nothing moves with the launch page off", async () => {
    for (const path of ["/beta", "/thanks", "/og.png"]) expect((await open(path, ua.iphone)).to, path).toBeNull();
    expect((await open("/", ua.iphone, undefined, "GET", { LAUNCH_PAGE: "" })).to).toBe("/beta");
  });
});
