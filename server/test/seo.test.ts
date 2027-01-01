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

describe("content pages (/apple-music/, /mac-music/, /faq/, /press/, /ja/, /de/)", () => {
  const pages = import.meta.glob(["../public/apple-music/index.html", "../public/mac-music/index.html", "../public/faq/index.html", "../public/press/index.html", "../public/ja/index.html", "../public/de/index.html"], { eager: true, query: "?raw", import: "default" }) as Record<string, string>;
  const entries = Object.entries(pages).map(([f, html]) => [f.slice("../public".length, -"index.html".length), html] as const);

  it("are all in the sitemap and linked from the home page", () => {
    expect(entries).toHaveLength(6);
    for (const [path] of entries) {
      expect(sitemap).toContain(`<loc>https://getmypod.app${path}</loc>`);
      expect(launchHtml).toContain(`href="${path}"`);
    }
  });

  it("each has a title, description, canonical, valid JSON-LD and no inline script or style", () => {
    for (const [path, html] of entries) {
      expect(html, path).toMatch(/<title>[^<]{20,70}<\/title>/);
      expect(html, path).toMatch(/<meta name="description" content="[^"]{80,200}">/);
      expect(html, path).toContain(`<link rel="canonical" href="https://getmypod.app${path}">`);
      const ld = html.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)?.[1];
      expect(() => JSON.parse(ld ?? ""), path).not.toThrow();
      expect(html.replace(/<script type="application\/ld\+json">[\s\S]*?<\/script>/, ""), path).not.toMatch(/<script|<style|\sstyle="/);
      const block = headers.split(/\n(?=\S)/).find((b) => b.startsWith(path + "*\n"));
      expect(block, path).toContain("Content-Security-Policy: default-src 'none'");
    }
  });

  it("every link and picture on them exists, and the price is the home page's", () => {
    const shown = launchHtml.match(/<p class="vbig price">\$([0-9.]+)<\/p>/)?.[1];
    for (const [path, html] of entries) {
      for (const m of html.matchAll(/\s(?:href|src)="(\/[^"#]*)/g)) {
        const p = m[1];
        const found = files.has(p) || files.has(p + "index.html") || files.has("/launch" + p) || p === "/";
        expect(found, `${path} -> ${p}`).toBe(true);
      }
      for (const m of html.matchAll(/\$([0-9]+\.[0-9]{2})/g)) expect(m[1], path).toBe(shown);
      expect(html.toLowerCase(), path).not.toMatch(/\bfree\b|open source/);
    }
  });

  it("each has its own share picture", async () => {
    for (const [path, html] of entries) {
      const pic = html.match(/<meta property="og:image" content="https:\/\/getmypod\.app(\/site\/og-[a-z-]+\.jpg)">/)?.[1];
      expect(pic, path).toBeTruthy();
      expect(html, path).toContain(`<meta name="twitter:image" content="https://getmypod.app${pic}">`);
      expect(files.has(pic!), pic).toBe(true);
    }
    const sizes = import.meta.glob("../public/site/og-*.jpg", { eager: true, query: "?url", import: "default" });
    expect(Object.keys(sizes).length).toBeGreaterThanOrEqual(3);
  });

  it("the FAQ page's questions are its FAQPage data", () => {
    const faq = entries.find(([p]) => p === "/faq/")![1];
    const ld = JSON.parse(faq.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)![1]) as { "@graph": Array<{ "@type": string; mainEntity?: Array<{ name: string }> }> };
    const questions = ld["@graph"].find((n) => n["@type"] === "FAQPage")!.mainEntity!.map((q) => q.name);
    const shown = [...faq.matchAll(/<h3>([^<]+)<\/h3>/g)].map((m) => m[1].replace(/&#x27;/g, "'"));
    expect(shown).toEqual(questions);
  });

});

describe("guides (/guides/<name>/)", () => {
  const guides = Object.entries(import.meta.glob("../public/guides/*/index.html", { eager: true, query: "?raw", import: "default" }) as Record<string, string>)
    .map(([f, html]) => [f.slice("../public".length, -"index.html".length), html] as const);
  const block = headers.split(/\n(?=\S)/).find((b) => b.startsWith("/guides/*\n"));

  it("one CSP block covers them all, and each is in the sitemap and linked from a page", () => {
    expect(guides.length).toBeGreaterThanOrEqual(1);
    expect(block).toContain("Content-Security-Policy: default-src 'none'");
    for (const [path] of guides) {
      expect(sitemap).toContain(`<loc>https://getmypod.app${path}</loc>`);
      expect(llms).toContain(`https://getmypod.app${path}`);
    }
  });

  it("the guides index lists every guide, and the home page and the sitemap link to it", () => {
    const hub = files.has("/guides/index.html");
    expect(hub).toBe(true);
    const html = (import.meta.glob("../public/guides/index.html", { eager: true, query: "?raw", import: "default" }) as Record<string, string>)["../public/guides/index.html"];
    for (const [path] of guides) expect(html, path).toContain(`href="${path}"`);
    expect(html).toContain('<link rel="canonical" href="https://getmypod.app/guides/">');
    expect(sitemap).toContain("<loc>https://getmypod.app/guides/</loc>");
    expect(launchHtml).toContain('href="/guides/"');
    expect(html.replace(/<script type="application\/ld\+json">[\s\S]*?<\/script>/, "")).not.toMatch(/<script|<style|\sstyle="/);
  });

  it("each has a title, description, canonical, Article data, own share picture, no inline script or style, no fixed price in the text", () => {
    const home = launchHtml.match(/<p class="vbig price">\$([0-9.]+)<\/p>/)?.[1];
    for (const [path, html] of guides) {
      expect(html, path).toMatch(/<title>[^<]{20,70}<\/title>/);
      expect(html, path).toMatch(/<meta name="description" content="[^"]{80,200}">/);
      expect(html, path).toContain(`<link rel="canonical" href="https://getmypod.app${path}">`);
      const ld = JSON.parse(html.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)![1]) as { "@graph": Array<{ "@type": string }> };
      expect(ld["@graph"].map((n) => n["@type"]), path).toContain("Article");
      const pic = html.match(/<meta property="og:image" content="https:\/\/getmypod\.app(\/site\/og-[a-z-]+\.jpg)">/)?.[1];
      expect(pic && files.has(pic), path).toBe(true);
      expect(html.replace(/<script type="application\/ld\+json">[\s\S]*?<\/script>/, ""), path).not.toMatch(/<script|<style|\sstyle="/);
      const prices = [...html.matchAll(/\$([0-9]+\.[0-9]{2})/g)].map((m) => m[1]);
      for (const p of prices) expect(p, path).toBe(home);
      expect(html.match(/<main[\s\S]*<\/main>/)?.[0] ?? "", path).not.toMatch(/\$[0-9]/);  // the price only on the buttons
      expect(html.toLowerCase(), path).not.toMatch(/\bfree\b|open source/);
      for (const m of html.matchAll(/\s(?:href|src)="(\/[^"#]*)/g)) {
        const p = m[1];
        expect(files.has(p) || files.has(p + "index.html") || files.has("/launch" + p) || p === "/", `${path} -> ${p}`).toBe(true);
      }
    }
  });
});

describe("myPod for iPhone (/iphone/ and /iphone/own-music/)", () => {
  const raw = import.meta.glob("../public/iphone/**/*.{html,css,js}", { eager: true, query: "?raw", import: "default" }) as Record<string, string>;
  const pages = Object.entries(raw).filter(([f]) => f.endsWith("/index.html")).map(([f, html]) => [f.slice("../public".length, -"index.html".length), html] as const);
  const store = "https://apps.apple.com/app/id6840238201";

  it("both pages are in the sitemap, with their own title, description, canonical and share picture", () => {
    expect(pages.map(([path]) => path).sort()).toEqual(["/iphone/", "/iphone/own-music/"]);
    for (const [path, html] of pages) {
      expect(sitemap).toContain(`<loc>https://getmypod.app${path}</loc>`);
      expect(html, path).toMatch(/<title>[^<]{20,70}<\/title>/);
      expect(html, path).toMatch(/<meta name="description" content="[^"]{80,200}">/);
      expect(html, path).toContain(`<link rel="canonical" href="https://getmypod.app${path}">`);
      const pic = html.match(/<meta property="og:image" content="https:\/\/getmypod\.app([^"]+)">/)?.[1] ?? "";
      expect(files.has(pic), pic).toBe(true);
    }
  });

  it("run under their CSP: no inline script or style, and every file they name exists", () => {
    const block = headers.split(/\n(?=\S)/).find((b) => b.startsWith("/iphone/*\n"));
    expect(block).toContain("Content-Security-Policy: default-src 'none'; script-src 'self'");
    expect(block).toContain("media-src 'self'");
    for (const [path, html] of pages) {
      expect(html, path).not.toMatch(/<script>|<style|\sstyle="|\son[a-z]+="/);
      for (const m of html.matchAll(/\s(?:href|src|poster|data-src)="(\/[^"#?]*)/g)) {
        const p = m[1];
        expect(p === "/" || files.has(p) || files.has(p + "index.html") || files.has("/launch" + p), `${path} -> ${p}`).toBe(true);
      }
    }
    for (const [f, css] of Object.entries(raw).filter(([f]) => f.endsWith(".css"))) {
      for (const m of css.matchAll(/url\(([^)]+)\)/g)) expect(files.has("/iphone/" + m[1]), `${f} -> ${m[1]}`).toBe(true);
    }
    expect(raw["../public/iphone/scene.js"]).not.toContain('style="');  // the CSP blocks it, also from innerHTML
  });

  it("the iPhone page, not the guide, sends its visit to the API, and the CSP lets it", () => {
    const block = headers.split(/\n(?=\S)/).find((b) => b.startsWith("/iphone/*\n"));
    expect(block).toMatch(/connect-src 'self' https:\/\/api\.getmypod\.app /);
    const tag = '<script type="module" src="/iphone/visit.js"></script>';
    expect(pages.filter(([, html]) => html.includes(tag)).map(([path]) => path)).toEqual(["/iphone/"]);
    expect(raw["../public/iphone/visit.js"]).toContain('sendSiteEvent(apiBase(location.hostname) + visitPath, { page: "iphone", link: from });');
  });

  it("the next clip loads one step ahead, and its first picture stands behind it (CLA-458; the fade is checked in the browser, CSS files read as empty here)", () => {
    const js = raw["../public/iphone/scene.js"];
    expect(js).toContain('v.preload = "auto"; v.src = v.dataset.src');
    expect(js).toContain('v.style.background = `url("${v.poster}") center/cover`');
    for (const [path, html] of pages) expect(html, path).toMatch(/poster="\/iphone\/img\/flow-0\.jpg" data-src="\/iphone\/img\/flow\.mp4"/);
  });

  it("the page knows the step it comes from: the iPhone changes its screen off the page at the Duo, step 6 (CLA-459)", () => {
    expect(raw["../public/iphone/scene.js"]).toContain("stage.dataset.f = now; now = i; stage.dataset.s = i;");
    const html = pages.find(([path]) => path === "/iphone/")?.[1] ?? "";
    expect(html.match(/<video[^>]*data-v="6"[^>]*>/)?.[0]).toContain('data-src="/iphone/img/duo.mp4"');
  });

  it("the iPhone that leaves at the Duo keeps the clip of the step before it, and each step number in the style sheet is a step of the page", () => {
    const html = pages.find(([path]) => path === "/iphone/")?.[1] ?? "", css = (env as unknown as { IPHONE_CSS: string }).IPHONE_CSS;
    const clip = (name: string) => Number(html.match(new RegExp(`<video[^>]*data-v="(\\d)"[^>]*/iphone/img/${name}\\.mp4"`))?.[1]);
    const duo = clip("duo");
    expect(clip("cd")).toBe(duo - 1);
    expect([...css.matchAll(/\[data-s="(\d)"\] video\[data-v="(\d)"\]\{opacity:1\}/g)].map((m) => [Number(m[1]), Number(m[2])])).toEqual([[duo, clip("cd")]]);
    expect([...css.matchAll(/data-f="(\d)"/g)].map((m) => Number(m[1]))).toEqual([duo]);
    const last = html.match(/<section class="t[ "]/g)!.length - 1;
    expect(Math.max(...[...css.matchAll(/data-s="(\d)"/g)].map((m) => Number(m[1])))).toBe(last);
  });

  it("the iPhone page has one clip or picture for each step, the iPhone Duo between the CD and the colors", () => {
    const html = pages.find(([path]) => path === "/iphone/")?.[1] ?? "";
    const steps = [...html.matchAll(/<section class="t[ "][\s\S]*?<h[12]>(.*?)<\/h[12]>/g)].map((m) => m[1].replace("<br>", " "));
    expect(steps).toEqual(["Your iPod is back. On your iPhone.", "One wheel does it all.", "Slide to hold.", "Every album, right there.", "Turn it sideways.", "Just like a CD.", "Now open it.", "Pick your colors.", "Yours to keep."]);
    const shown = [...html.matchAll(/data-v="([\d ]+)"/g)].flatMap((m) => m[1].split(" ").map(Number)).sort((x, y) => x - y);
    expect(shown).toEqual(steps.map((_, i) => i));
  });

  it("every store button opens our app, and no page names the iPhone price (Jason 22:32 JST 12-30: it changes)", () => {
    for (const [path, html] of pages) {
      const links = [...html.matchAll(/href="(https:\/\/apps\.apple\.com[^"]*)"/g)].map((m) => m[1]);
      expect(links.length, path).toBeGreaterThan(0);
      for (const link of links) expect(link).toBe(store);
      expect(html, path).not.toMatch(/\$\d/);
    }
    const section = launchHtml.match(/<section class="ipc"[\s\S]*?<\/section>/)?.[0] ?? "";
    expect(section).toContain(store);
    expect(section).not.toMatch(/\$\d/);
  });

  it("the iPhone and Mac pages link to each other with one switch, and each marks itself", () => {
    const iphone = pages.find(([path]) => path === "/iphone/")?.[1] ?? "";
    expect(iphone).toContain('<a href="#" aria-current="page">iPhone</a><a href="/?for=mac">Mac</a>');
    expect(launchHtml).toContain('<a href="/iphone/">iPhone</a><a href="#" aria-current="page">Mac</a>');
  });
});
