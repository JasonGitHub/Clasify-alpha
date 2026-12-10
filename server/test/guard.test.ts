import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { handle } from "../src/activation";
import type { Mailer } from "../src/mailer";
import { turnstile } from "../src/turnstile";

let clock = 1_000_000;
let sent = 0;
const mailer: Mailer = { send: async () => (sent++, "sent") };
const hour = 3_600_000;
const mac = (n: number) => `guard-${n}`.padEnd(40, "x");

async function call(path: string, opts: { device?: string; body?: object }) {
  const headers: Record<string, string> = opts.device ? { Authorization: `Device ${opts.device}` } : {};
  const request = new Request(`https://api.example${path}`, { method: "POST", headers, body: opts.body ? JSON.stringify(opts.body) : undefined });
  const response = await handle(request, env, { now: () => clock, mailer, human: async (t) => t === "person" });
  return { status: response.status, json: await response.json() as Record<string, unknown> };
}
async function status(device: string) {
  const request = new Request("https://api.example/v1/status", { headers: { Authorization: `Device ${device}` } });
  return (await handle(request, env, { now: () => clock, mailer, human: async () => true })).json();
}
async function join(device: string, email: string, bot = "person") {
  const code = (await call("/v1/open", { device })).json.code;
  const { code: _next, ...answer } = (await call("/v1/start", { body: { code, email, turnstile: bot } })).json;
  return answer;
}

beforeEach(async () => {
  clock = 1_000_000;
  sent = 0;
  await env.DB.batch(["mails", "macs", "accounts"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
});

describe("mail limits", () => {
  it("allows 3 link mails an hour to one address, from any Mac", async () => {
    for (const n of [1, 2, 3]) expect((await join(mac(n), "sam@example.com")).state).toBe("waiting");
    expect(await join(mac(4), "sam@example.com")).toEqual({ state: "busy" });
    expect(sent).toBe(3);
    expect(await status(mac(4))).toEqual({ state: "busy" });  // the app sees "Mail is busy"
    await call("/v1/start", { device: mac(1) });  // Send again over the limit
    expect(await status(mac(1))).toMatchObject({ state: "waiting", mail: 1 });  // its mail is still out
    clock += hour;
    expect((await join(mac(4), "sam@example.com")).state).toBe("waiting");
  });

  it("allows 3 an hour and 5 a day from one Mac, Send again included", async () => {
    await join(mac(1), "sam@example.com");
    await call("/v1/start", { device: mac(1) });
    await join(mac(1), "kim@example.com");
    expect(await call("/v1/start", { device: mac(1) })).toMatchObject({ json: { state: "busy" } });
    clock += hour;
    await join(mac(1), "lee@example.com");
    await join(mac(1), "ann@example.com");
    clock += hour;
    expect(await join(mac(1), "bo@example.com")).toEqual({ state: "busy" });
    expect(sent).toBe(5);
    clock += 24 * hour;
    expect((await join(mac(1), "bo@example.com")).state).toBe("waiting");
  });

  it("starts at the same time cannot pass the limit", async () => {
    const codes = await Promise.all([1, 2, 3, 4, 5].map(async (n) => (await call("/v1/open", { device: mac(n) })).json.code));
    const answers = await Promise.all(codes.map((code) => call("/v1/start", { body: { code, email: "sam@example.com", turnstile: "person" } })));
    expect(answers.filter((a) => a.json.state === "waiting")).toHaveLength(3);
    expect(sent).toBe(3);
  });
});

describe("bot check", () => {
  it("refuses a page start without a person and keeps the page code", async () => {
    const code = (await call("/v1/open", { device: mac(1) })).json.code;
    expect(await call("/v1/start", { body: { code, email: "sam@example.com", turnstile: "bot" } })).toEqual({ status: 400, json: { error: "bot" } });
    expect(await call("/v1/start", { body: { code, email: "sam@example.com" } })).toEqual({ status: 400, json: { error: "bot" } });
    expect((await call("/v1/start", { body: { code, email: "sam@example.com", turnstile: "person" } })).json.state).toBe("waiting");
    expect(sent).toBe(1);
  });

  it("asks Cloudflare with the secret and the token only, and needs success for getmypod.app", async () => {
    let body = "";
    const answer = (json: object, status = 200) => (async (_: RequestInfo | URL, init?: RequestInit) => {
      body = String(init?.body);
      return new Response(JSON.stringify(json), { status });
    }) as typeof fetch;
    expect(await turnstile("sec", "getmypod.app", answer({ success: true, hostname: "getmypod.app" }))("tok")).toBe(true);
    expect(new URLSearchParams(body).toString()).toBe("secret=sec&response=tok");
    expect(await turnstile("sec", "getmypod.app", answer({ success: true, hostname: "evil.example" }))("tok")).toBe(false);
    expect(await turnstile("sec", "getmypod.app", answer({ success: false, hostname: "getmypod.app" }))("tok")).toBe(false);
    expect(await turnstile("sec", "getmypod.app", answer({ success: true, hostname: "getmypod.app" }, 500))("tok")).toBe(false);
    expect(await turnstile("sec", "getmypod.app", (async () => { throw new Error("timeout"); }) as typeof fetch)("tok")).toBe(false);
    let asked = false;
    const never = (async () => { asked = true; return new Response("{}"); }) as typeof fetch;
    expect(await turnstile(undefined, "getmypod.app", never)("tok")).toBe(false);
    expect(asked).toBe(false);
  });
});

describe("test server (CLA-172)", () => {
  it("uses TURNSTILE_HOST only on the test server", async () => {
    const { botCheckHost } = await import("../src/index");
    const live = { ...env, PAGE_ORIGIN: "https://getmypod.app" } as Env;
    expect(botCheckHost(live)).toBe("getmypod.app");
    expect(botCheckHost({ ...live, TURNSTILE_HOST: "example.com" } as Env)).toBe("getmypod.app");  // live: ignored
    expect(botCheckHost({ ...live, TEST_SERVER: "1", TURNSTILE_HOST: "example.com" } as Env)).toBe("example.com");
    expect(botCheckHost({ ...live, TEST_SERVER: "1" } as Env)).toBe("getmypod.app");
  });

  it("marks every answer noindex, and the live Worker does not", async () => {
    const worker = (await import("../src/index")).default;
    const ask = (url: string, vars: Partial<Env>) => worker.fetch(new Request(url), { ...env, ...vars } as Env);
    expect((await ask("https://x.example/v1/nothing", { TEST_SERVER: "1" })).headers.get("X-Robots-Tag")).toBe("noindex, nofollow");
    const assets = { fetch: async () => new Response("page") } as unknown as Fetcher;
    const page = await ask("https://x.example/privacy/", { TEST_SERVER: "1", ASSETS: assets });
    expect([await page.text(), page.headers.get("X-Robots-Tag")]).toEqual(["page", "noindex, nofollow"]);
    expect((await ask("https://x.example/v1/nothing", {})).headers.get("X-Robots-Tag")).toBeNull();
  });

  it("live: fills only GET /beta, sends other methods on /beta to the files, and keeps /v1/ and unknown paths", async () => {
    const worker = (await import("../src/index")).default;
    const html = '<html><body class="one hm loading"><div id="spots" class="spots"></div></body></html>';
    const asked: string[] = [];
    const assets = { fetch: async (r: Request) => {
      const path = new URL(r.url).pathname;
      asked.push(`${r.method} ${path}`);
      if (path.endsWith(".html")) return new Response(null, { status: 307, headers: { Location: path.slice(0, -5) } });  // as live assets
      return new Response(html, { headers: { "Content-Type": "text/html" } });
    } } as unknown as Fetcher;
    const ask = (url: string, method = "GET") => worker.fetch(new Request(url, { method }), { ...env, ASSETS: assets } as Env);
    const page = await ask("https://getmypod.app/beta");
    expect(page.status).toBe(200);
    expect(await page.text()).not.toContain("loading");  // filled from the live count
    expect(page.headers.get("X-Robots-Tag")).toBeNull();
    expect((await ask("https://getmypod.app/beta", "HEAD")).status).toBe(200);
    expect(asked).toEqual(["GET /beta", "HEAD /beta"]);
    expect((await ask("https://getmypod.app/v1/beta")).headers.get("Content-Type")).toContain("application/json");
    const miss = await ask("https://getmypod.app/nothing");
    expect([miss.status, miss.headers.get("Content-Type")]).toEqual([404, "text/html; charset=utf-8"]);  // the Worker's 404, with the HTML page (SEO)
    expect(asked).toEqual(["GET /beta", "HEAD /beta", "GET /404"]);
  });

  // Jason OK 20:25 JST 11-23: the beta page is at /beta; "/" waits for the launch page.
  for (const testServer of [false, true]) {
    it(`${testServer ? "test server" : "live"}: sends "/", "/beta/" and "/index.html" to /beta with a 302, query kept`, async () => {
      const worker = (await import("../src/index")).default;
      const asked: string[] = [];
      // The root files, as the assets have them; any other path is a 404 there.
      const files = ["/privacy/", "/activate/", "/beta-page/page.js", "/og-beta.png"];
      const assets = { fetch: async (r: Request) => {
        const path = new URL(r.url).pathname;
        asked.push(path);
        return files.includes(path) ? new Response("file") : new Response("not found", { status: 404 });
      } } as unknown as Fetcher;
      const vars = { ASSETS: assets, ...(testServer ? { TEST_SERVER: "1" } : {}) };
      const ask = (url: string, method = "GET") => worker.fetch(new Request(url, { method, redirect: "manual" }), { ...env, ...vars } as Env);
      for (const [from, to] of [["/", "/beta"], ["/?from=mail", "/beta?from=mail"], ["/beta/", "/beta"], ["/beta/?a=1&b=2", "/beta?a=1&b=2"], ["/index.html", "/beta"]]) {
        for (const method of ["GET", "HEAD"]) {
          const answer = await ask(`https://getmypod.app${from}`, method);
          expect([from, method, answer.status, answer.headers.get("Location")]).toEqual([from, method, 302, to]);  // never a 301
          expect(answer.headers.get("Cache-Control")).toBe("no-store");
          expect(answer.headers.get("X-Robots-Tag")).toBe(testServer ? "noindex, nofollow" : null);
        }
      }
      // No file is read for a redirect. The test server looks for a root file first, as live's static
      // files do: "/index.html" has none.
      expect(asked).toEqual(testServer ? ["/index.html", "/index.html"] : []);
      asked.length = 0;
      // The other pages and files stay where they are.
      for (const path of ["/privacy/", "/activate/", "/beta-page/page.js", "/og-beta.png"]) {
        if (testServer) expect((await ask(`https://getmypod.app${path}`)).status, path).toBe(200);
      }
      if (testServer) expect(asked).toEqual(["/privacy/", "/activate/", "/beta-page/page.js", "/og-beta.png"]);
    });
  }
});

