/// <reference types="vite/client" />
import { env } from "cloudflare:test";
import { describe, expect, it } from "vitest";
import headers from "../public/_headers?raw";
import launchHtml from "../public/launch/index.html?raw";
import robots from "../public/robots.txt?raw";
import sitemap from "../public/sitemap.xml?raw";
import llms from "../public/llms.txt?raw";
import notFoundHtml from "../public/404.html?raw";
import { notFoundCSP } from "../src/index";

// SEO (Jason's SEO thread, 12-10): sitemap, robots, structured data, noindex, and the HTML 404 page.

/** Every file in public/, by its served path. */
const files = new Set(Object.keys(import.meta.glob("../public/**", { eager: false })).map((f) => f.slice("../public".length)));
const texts = import.meta.glob("../public/*.txt", { eager: true, query: "?raw", import: "default" }) as Record<string, string>;

function assets() {
  return { fetch: async (input: RequestInfo | URL, init?: RequestInit) => {
    const r = new Request(input as RequestInfo, init);
    const path = new URL(r.url).pathname;
    // As live Workers assets: a .html path answers with a 307 to the path without it.
    if (path === "/404.html") return new Response(null, { status: 307, headers: { Location: "/404" } });
    if (path === "/404") return new Response(r.method === "HEAD" ? null : notFoundHtml, { headers: { "Content-Type": "text/html" } });
    return new Response("not found", { status: 404 });
  } } as unknown as Fetcher;
}

async function ask(url: string, method = "GET") {
  const worker = (await import("../src/index")).default;
  return worker.fetch(new Request(url, { method, redirect: "manual" }), { ...env, ASSETS: assets() } as Env);
}

describe("search engine files", () => {
  it("robots.txt names the sitemap and keeps purchase and activation pages out", () => {
    expect(robots).toContain("Sitemap: https://getmypod.app/sitemap.xml");
    for (const path of ["/thanks", "/v1/"]) expect(robots).toContain(`Disallow: ${path}`);
    for (const path of ["/activate/", "/join/", "/beta"]) expect(robots).not.toContain(`Disallow: ${path}`);  // noindex must be readable
    expect(robots).not.toMatch(/Disallow: \/\s*$/m);
  });

  it("the sitemap lists only pages that exist, never the beta, join, activation, thanks or short links", () => {
    const locs = [...sitemap.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => new URL(m[1]));
    expect(locs.map((u) => u.pathname)).toContain("/");
    for (const url of locs) {
      expect(url.origin).toBe("https://getmypod.app");
      const path = url.pathname;
      expect(path === "/" || files.has(path + "index.html"), path).toBe(true);
      expect(path).not.toMatch(/^\/(beta|join|activate|thanks|r\/|hn|x$)/);
    }
  });

  it("llms.txt links only our own pages", () => {
    for (const m of llms.matchAll(/\((https?:[^)]+)\)/g)) expect(new URL(m[1]).hostname).toBe("getmypod.app");
  });

  it("the IndexNow key file holds its own name", () => {
    const keys = Object.entries(texts).filter(([f]) => /\/[0-9a-f]{32}\.txt$/.test(f));
    expect(keys.length).toBe(1);
    const [file, body] = keys[0];
    expect(body.trim()).toBe(file.slice(file.lastIndexOf("/") + 1, -4));
  });

  it("noindex on the beta page, Join and activation pages", () => {
    for (const rule of ["/beta", "/join/*", "/activate/*"]) {
      const block = headers.split(/\n(?=\S)/).find((b) => b.startsWith(rule + "\n"));
      expect(block, rule).toContain("X-Robots-Tag: noindex");
    }
  });
});

describe("structured data on the launch page", () => {
  const block = launchHtml.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/);
  const data = JSON.parse(block?.[1] ?? "null") as { "@graph": Array<Record<string, unknown>> };
  const app = data["@graph"].find((n) => n["@type"] === "SoftwareApplication") as { offers: { price: string; priceCurrency: string }; operatingSystem: string };

  it("is valid JSON with the app, the company and the site", () => {
    expect(data["@graph"].map((n) => n["@type"]).sort()).toEqual(["Organization", "SoftwareApplication", "WebSite"]);
    expect(app.operatingSystem).toContain("macOS 15");
  });

  it("has the same price as the page", () => {
    const shown = launchHtml.match(/<p class="vbig price">\$([0-9.]+)<\/p>/)?.[1];
    expect(shown).toBeTruthy();
    expect(app.offers).toMatchObject({ price: shown, priceCurrency: "USD" });
    for (const m of launchHtml.matchAll(/Buy myPod · \$([0-9.]+)/g)) expect(m[1]).toBe(shown);
  });

  it("has a title and description with the words people search for", () => {
    expect(launchHtml).toMatch(/<title>myPod: [^<]*music player[^<]*Mac<\/title>/);
    const description = launchHtml.match(/<meta name="description" content="([^"]+)">/)?.[1] ?? "";
    expect(description.length).toBeLessThanOrEqual(170);
    for (const word of ["Spotify", "Apple Music", "Mac"]) expect(description).toContain(word);
  });

  it("the API host is noindex", () => {
    expect(headers).toMatch(/^https:\/\/api\.getmypod\.app\/\*\n {2}X-Robots-Tag: noindex/m);
  });

  it("has a canonical address", () => {
    expect(launchHtml).toContain('<link rel="canonical" href="https://getmypod.app/">');
  });
});

describe("the HTML not-found page", () => {
  it("a missing page on the site gets the HTML page with status 404", async () => {
    for (const method of ["GET", "HEAD"]) {
      const page = await ask("https://getmypod.app/no-such-page", method);
      expect(page.status).toBe(404);
      expect(page.headers.get("Content-Type")).toContain("text/html");
      expect(page.headers.get("Content-Security-Policy")).toBe(notFoundCSP);
      if (method === "GET") expect(await page.text()).toContain('<meta name="robots" content="noindex">');
    }
  });

  it("the API keeps its JSON answer: /v1/, the API host and other methods", async () => {
    for (const [url, method] of [["https://getmypod.app/v1/nothing", "GET"], ["https://api.getmypod.app/no-such-page", "GET"], ["https://getmypod.app/no-such-page", "POST"]]) {
      const answer = await ask(url, method);
      expect(answer.status, url + method).toBe(404);
      expect(await answer.json()).toEqual({ error: "not found" });
    }
  });

  it("needs no inline script or style", () => {
    expect(notFoundHtml).not.toMatch(/<script|<style|\sstyle="/);
    expect(files.has("/site/site.css")).toBe(true);
  });
});
