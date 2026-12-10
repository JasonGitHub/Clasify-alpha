import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { downloadPath, launchRoute } from "../src/launch";
import { forgetLaunch, launchFeedURL } from "../src/launchfeed";

// CLA-216: https://getmypod.app/download is a link that never changes, for sites that list myPod.
// It answers 302 to the launch feed's DMG, or to "/" when there is none. It counts nothing.
const dmg = "https://dl.getmypod.app/launch/myPod-601.dmg";
const on = { ...env, LAUNCH_FEED: "1" } as Env;
const noAssets = { fetch: async () => { throw new Error("no file is read"); } } as unknown as Fetcher;
const feed = (status: number, body: unknown) => (async (input: RequestInfo | URL) => {
  expect(String(input)).toBe(launchFeedURL);
  return new Response(typeof body === "string" ? body : JSON.stringify(body), { status });
}) as typeof fetch;
const ask = (vars: Env, fetcher: typeof fetch, method = "GET", later?: (work: Promise<unknown>) => void) =>
  launchRoute(new Request("https://getmypod.app" + downloadPath, { method }), vars, noAssets, fetcher, later);

beforeEach(() => forgetLaunch());

describe("/download", () => {
  it("goes to the launch build's DMG, is never cached or listed, and counts nothing", async () => {
    for (const method of ["GET", "HEAD"]) {
      forgetLaunch();
      const work: Promise<unknown>[] = [];
      const answer = await ask(on, feed(200, { build: 601, url: dmg }), method, (w) => work.push(w));
      expect(answer?.status).toBe(302);
      expect(answer?.headers.get("Location")).toBe(dmg);
      expect(answer?.headers.get("Cache-Control")).toBe("no-store");
      expect(answer?.headers.get("X-Robots-Tag")).toBe("noindex");
      expect(work).toHaveLength(0);  // no event, no count
    }
  });

  it("goes to the home page when there is no good feed: an error, a 404, a 500, a bad file, the switch off", async () => {
    const broken = (async () => { throw new Error("down"); }) as unknown as typeof fetch;
    for (const fetcher of [broken, feed(404, ""), feed(500, ""), feed(200, "not json"), feed(200, { build: 0, url: dmg })]) {
      forgetLaunch();
      const answer = await ask(on, fetcher);
      expect(answer?.status).toBe(302);
      expect(answer?.headers.get("Location")).toBe("/");
    }
    forgetLaunch();
    const off = await ask({ ...env, LAUNCH_FEED: "0" } as Env, feed(200, { build: 601, url: dmg }));
    expect(off?.headers.get("Location")).toBe("/");
  });

  it("never goes to another host or folder, whatever the feed says", async () => {
    for (const url of ["https://evil.example/launch/myPod-601.dmg", "http://dl.getmypod.app/launch/myPod-601.dmg", "https://dl.getmypod.app/beta/x.dmg",
      "https://dl.getmypod.app/launch/myPod-601.dmg?to=https://evil.example", "https://dl.getmypod.app@evil.example/launch/a.dmg", "//evil.example", "javascript:alert(1)"]) {
      forgetLaunch();
      const answer = await ask(on, feed(200, { build: 601, url }));
      expect(answer?.headers.get("Location"), url).toBe("/");
    }
  });

  it("is GET and HEAD only: a POST gets the Worker's 404", async () => {
    expect(await ask(on, feed(200, { build: 601, url: dmg }), "POST")).toBeNull();
    const worker = (await import("../src/index")).default;
    const posted = await worker.fetch(new Request("https://getmypod.app" + downloadPath, { method: "POST" }), on);
    expect(posted.status).toBe(404);
  });
});
