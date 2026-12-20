/// <reference types="vite/client" />
import { describe, expect, it, vi } from "vitest";
import headers from "../public/_headers?raw";
import page from "../public/beta.html?raw";
import privacy from "../public/privacy/index.html?raw";
import { apiBase, dmgURL, edits, fill, formLine, formPath, formState, inviteCard, inviteID, loadingFill, parseBeta, siteKey, withState, votedFrom, voteItems, voteKept, voteState, withLimit, parseShares, ranked, colorFrom, withVote } from "../public/beta-page/logic.js";

/** The Content-Security-Policy that public/_headers gives `path`. */
function policy(path: string): string {
  const blocks = headers.split(/\n(?=\S)/);
  const block = blocks.find((b) => b.split("\n")[0].trim() === path);
  const line = block?.split("\n").find((l) => l.trim().startsWith("Content-Security-Policy:"));
  return line?.split("Content-Security-Policy:")[1].trim() ?? "";
}

async function hash(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return `'sha256-${btoa(String.fromCharCode(...new Uint8Array(digest)))}'`;
}

/** One directive's sources, such as `script-src`. */
function sources(csp: string, name: string): string[] {
  const directive = csp.split(";").map((d) => d.trim()).find((d) => d.startsWith(name + " "));
  return directive?.split(/\s+/).slice(1) ?? [];
}

const inline = (html: string, tag: string) => [...html.matchAll(new RegExp(`<${tag}>([\\s\\S]*?)</${tag}>`, "g"))].map((m) => m[1]);

describe("beta page CSP (CLA-172)", () => {
  it("allows each inline script and style of the page by its hash, and nothing else inline", async () => {
    const csp = policy("/beta");
    expect(csp).toContain("default-src 'none'");
    // 'self': a test address, and the Web Analytics beacon's /cdn-cgi/rum on getmypod.app.
    expect(sources(csp, "connect-src")).toEqual(["'self'", "https://api.getmypod.app", "https://cloudflareinsights.com"]);
    expect(sources(csp, "frame-ancestors")).toEqual(["'none'"]);
    expect(csp).not.toContain("unsafe-inline");
    expect(csp).not.toContain("unsafe-eval");
    // The only scripts with a source: Turnstile and the page's own module.
    expect([...page.matchAll(/<script\s[^>]*>/g)].map((m) => m[0])).toEqual([
      '<script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit" async defer>',
      '<script type="module" src="beta-page/page.js">',
    ]);
    const scripts = inline(page, "script");
    expect(scripts.length).toBeGreaterThan(0);
    for (const s of scripts) expect(sources(csp, "script-src")).toContain(await hash(s));
    for (const s of inline(page, "style")) expect(sources(csp, "style-src")).toContain(await hash(s));
    // Style attributes written in the page itself (not built by a script).
    for (const m of page.matchAll(/<[a-z][^>]*\sstyle="([^"]*)"/g)) {
      expect(sources(csp, "style-src")).toContain(await hash(m[1]));
    }
  });

  const sha256 = async (s: string) =>
    [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)))].map((b) => b.toString(16).padStart(2, "0")).join("");

  it("keeps the privacy page byte for byte as frozen, except the canonical line and the links", async () => {
    // Jason's rule: the privacy words are frozen; any change needs his approval first.
    // This is the SHA-256 of design-review/beta-page/simple-frozen/privacy/index.html. The frozen
    // file links the icons with "../"; the site uses root paths (/favicon.ico etc.). Its two links
    // back to the beta page go to "../beta", where the page is now (Jason OK 20:25 JST 11-23).
    // Changed with Jason's approval 22:43 JST 12-20: the date line and one line for the iPhone
    // app at the end of "Your music". The hashes below are of the page with those two edits.
    const frozen = privacy
      .replace('<link rel="canonical" href="https://getmypod.app/privacy/">\n', "")
      .replace(/="\/(favicon\.ico|favicon-32\.png|apple-touch-icon\.png)"/g, '="../$1"')
      .replaceAll('href="../beta"', 'href="../index.html"');
    expect(await sha256(frozen)).toBe("c486a49d384aa8dced4f656842c8d33cc51cce5f33a9d4b913b55e2611ce1d89");
  });

  it("keeps the privacy page's visible words as Jason approved them", async () => {
    const words = privacy.replace(/<style[\s\S]*?<\/style>/g, "").replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim();
    expect(await sha256(words)).toBe("07c23b047c193851e0fc3ad0598bc3b40536db386e979ee6ffe9848c9ba12d43");
  });

  it("shows only the name top left and links the icons from the root on both pages", () => {
    for (const html of [page, privacy]) {
      expect(html).toMatch(/class="brand"[^>]*>myPod <span>BETA<\/span>/);
      expect(html).not.toContain("mypod-wheel");
      expect(html).toContain('<link rel="icon" href="/favicon.ico" sizes="any">');
      expect(html).toContain('<link rel="icon" type="image/png" sizes="32x32" href="/favicon-32.png">');
      expect(html).toContain('<link rel="apple-touch-icon" href="/apple-touch-icon.png">');
      expect(html).not.toContain("cappy-head");
    }
  });

  it("allows the privacy page's inline style by its hash, and no script but the Web Analytics beacon", async () => {
    const csp = policy("/privacy/*");
    expect(sources(csp, "script-src")).toEqual(["https://static.cloudflareinsights.com"]);
    for (const s of inline(privacy, "style")) expect(sources(csp, "style-src")).toContain(await hash(s));
    expect(privacy).not.toContain("<script");
  });

  it("keeps the activation page's policy as it was, plus the Web Analytics beacon", () => {
    const csp = policy("/activate/*");
    expect(csp).toContain("style-src 'self';");
    expect(sources(csp, "script-src")).toEqual(["'self'", "https://challenges.cloudflare.com", "https://static.cloudflareinsights.com"]);
    expect(sources(csp, "connect-src")).toEqual(["'self'", "https://api.getmypod.app", "https://cloudflareinsights.com"]);
  });

  it("lets Cloudflare Web Analytics run on all three pages, and nothing more (Jason OK 19:05 JST 11-23)", () => {
    for (const path of ["/beta", "/privacy/*", "/activate/*"]) {
      const csp = policy(path);
      expect(sources(csp, "script-src")).toContain("https://static.cloudflareinsights.com");
      expect(sources(csp, "connect-src")).toEqual(expect.arrayContaining(["'self'", "https://cloudflareinsights.com"]));
      expect(csp).not.toContain("unsafe-inline");
      expect(csp).not.toContain("unsafe-eval");
    }
    expect(page).not.toContain("cloudflareinsights");  // Cloudflare adds the beacon; our HTML has no tag or token
    expect(privacy).not.toContain("cloudflareinsights");
  });
});

describe("beta page live parts (CLA-172)", () => {
  const live = { taken: 19, cap: 25, full: false, build: 400, url: "https://dl.getmypod.app/beta/myPod-beta-400.dmg" };

  it("has no test slider and loads its live parts from one module", () => {
    expect(page).not.toContain("tslide");
    expect(page).not.toContain("URLSearchParams");
    expect(page).toContain('<script type="module" src="beta-page/page.js"></script>');
    expect(page).toContain('<link rel="canonical" href="https://getmypod.app/beta">');
    expect(privacy).toContain('<link rel="canonical" href="https://getmypod.app/privacy/">');
  });

  it("keeps the DMG link only on https://dl.getmypod.app", () => {
    expect(dmgURL(live.url)).toBe(live.url);
    for (const bad of [null, 3, "", "nope", "https://dl.getmypod.app/", "http://dl.getmypod.app/beta/a.dmg",
      "https://dl.getmypod.app.evil.com/beta/a.dmg", "https://evil.com/beta/a.dmg", "https://x@dl.getmypod.app/beta/a.dmg",
      "https://dl.getmypod.app:8443/beta/a.dmg", "javascript:alert(1)"]) {
      expect(dmgURL(bad)).toBeNull();
    }
  });

  it("reads the answer, and refuses a bad one", () => {
    expect(parseBeta(live)).toEqual(live);
    expect(parseBeta({ ...live, url: null })).toEqual({ ...live, build: null, url: null });  // no link: no version either
    expect(parseBeta({ ...live, build: null })).toEqual({ ...live, build: null, url: null });
    expect(parseBeta({ ...live, url: "https://evil.com/a.dmg" })).toEqual({ ...live, build: null, url: null });
    expect(parseBeta({ ...live, taken: 25, full: false })?.full).toBe(true);
    for (const bad of [null, "x", {}, { ...live, taken: -1 }, { ...live, cap: 0 }, { ...live, taken: "3" }]) expect(parseBeta(bad)).toBeNull();
  });

  it("shows the count, the bar, the button and the version for each answer", () => {
    const bar = (w: string) => `<rect width="${w}" height="8" rx="4" fill="url(#bf)"/>`;
    // Open: the button with its link, "Beta N", the count and the bar (or "Limited beta" under 18; never the cap).
    const open = fill(parseBeta(live));
    expect(open).toMatchObject({ state: "open", kind: "link", download: live.url, version: "Beta 400", spotsClass: "spots" });
    expect(open.spots).toContain("<p><b>Limited beta</b> · 76% full</p>");
    expect(open.spots).not.toContain("25");
    expect(open.spots).toContain(bar("76%"));
    expect(fill(parseBeta({ ...live, taken: 3 }))).toMatchObject({ state: "open", download: live.url, spots: "<p><b>Limited beta</b></p>" });
    expect(fill(parseBeta({ ...live, taken: 17 })).spots).toBe("<p><b>Limited beta</b></p>");
    expect(fill(parseBeta({ ...live, taken: 18 })).spots).toContain(bar("72%"));
    expect(fill(parseBeta({ ...live, taken: 1, cap: 3 })).spots).toBe("<p><b>Limited beta</b></p>");
    // Full: the waitlist on every screen, no link, no version.
    const full = fill(parseBeta({ ...live, taken: 25, full: true }));
    expect(full).toMatchObject({ state: "full", kind: "waitlist", download: null, version: "", spotsClass: "spots full" });
    expect(full.spots).toContain(bar("100%"));
    expect(full.spots).toContain("<p><b>Limited beta</b> · 100% full</p>");
    expect(fill(parseBeta({ ...live, taken: 25, build: null, url: null }))).toMatchObject({ state: "full", kind: "waitlist" });
    // No build or url: the count stays, then "on its way": no link, no version.
    expect(fill(parseBeta({ ...live, build: null, url: null }))).toMatchObject({ state: "soon", download: null, version: "" });
    // No answer: "Limited beta", then the same line.
    expect(fill(null)).toMatchObject({ state: "soon", download: null, version: "", spots: "<p><b>Limited beta</b></p>" });
  });

  it("makes the same changes for the server and the page", () => {
    const f = fill(parseBeta(live));
    expect(edits(f)).toEqual([
      { selector: "body", state: "open" },
      { selector: ".row > a.cta", attr: "href", value: live.url },
      { selector: ".row > .bver b", text: "Beta 400" },
      { selector: "#wl button", text: "Email me the link" },
      { selector: "#wl .ok", text: "Sent. Open it on your Mac." },
      { selector: "#spots", attr: "class", value: "spots" },
      { selector: "#spots", html: f.spots },
    ]);
    expect(edits(fill(parseBeta({ ...live, taken: 25 })))[3]).toEqual({ selector: "#wl button", text: "Save me a spot" });
    expect(withState("one hm loading", "open")).toBe("one hm open");
    expect(withState("one hm open full", "soon")).toBe("one hm soon");
  });
});

describe("beta page forms (CLA-172)", () => {
  it("shows one state for each answer, and no answer is offline", () => {
    for (const r of ["ok", "busy", "bot", "bad"]) expect(formState({ result: r })).toBe(r);
    for (const bad of [null, undefined, "ok", {}, { result: "full" }, { error: "x" }]) expect(formState(bad)).toBe("offline");
    expect(formLine("ok", "waitlist")).toBe("You’re on the list. We’ll write to you.");
    expect(formLine("ok", "link")).toBe("Sent. Open it on your Mac.");
    const lines = new Set((["busy", "bot", "bad", "offline"] as const).map((st) => formLine(st, "link")));
    expect(lines.size).toBe(4);
    expect(formPath).toEqual({ waitlist: "/v1/waitlist", link: "/v1/link" });
  });

  it("uses the real API and Turnstile key only on getmypod.app", () => {
    expect(apiBase("getmypod.app")).toBe("https://api.getmypod.app");
    expect(siteKey("getmypod.app")).toBe("0x4AAAAAAGIRWYxmCoZOyxc0");
    for (const host of ["www.getmypod.app", "localhost", "example.workers.dev", "getmypod.app.evil.com"]) {
      expect(apiBase(host)).toBe("");  // the page's own origin
      expect(siteKey(host)).toBe("1x00000000000000000000AA");  // Cloudflare's always-pass test key
    }
  });

  it("keeps one vote per item per browser, for the five items only", () => {
    expect(Object.values(voteItems)).toEqual(["local-music", "nano", "radio", "like-from-wheel", "more-colors"]);
    for (const title of Object.keys(voteItems)) expect(page).toContain(`<h3>${title}</h3>`);
    // "Your own music files" (Jason 13:47 JST 11-25) and the Nano (Jason 20:42 JST 12-06) are built:
    // their cards show a tick, not a vote button.
    expect([...page.matchAll(/<button class="vb[^"]*" type="button">/g)]).toHaveLength(3);
    expect(page).toContain('<h3>Your own music files</h3><p>Play the songs on your Mac, next to Spotify and Apple Music.</p><p class="built">');
    expect(page).toContain('<a class="vb" href="mailto:feedback@getmypod.app?subject=myPod%20idea">Send an idea</a>');
    expect([...votedFrom(null)]).toEqual([]);
    expect([...votedFrom("not json")]).toEqual([]);
    expect([...votedFrom('{"nano":1}')]).toEqual([]);
    expect([...votedFrom('["nano","x","radio",3]')]).toEqual(["nano", "radio"]);
    expect(withVote(null, "nano")).toBe('["nano"]');
    expect(withVote('["radio","nano"]', "nano")).toBe('["nano","radio"]');
    expect(voteState({ result: "ok" })).toBe("ok");
    expect(voteState({ result: "busy" })).toBe("busy");
    expect(voteState({ result: "bad" })).toBe("bad");
    // CLA-198: "bot" = the bot check failed or could not run: the button comes back, unsaved.
    expect(voteState({ result: "bot" })).toBe("bot");
    expect(voteKept("bot")).toBe(false);
    for (const a of [null, {}, { result: "nope" }, "ok"]) expect(voteState(a)).toBe("offline");
    // "busy" = this network already voted for this item today: the vote stays on.
    expect(voteKept("ok")).toBe(true);
    expect(voteKept("busy")).toBe(true);
    expect(voteKept("bad")).toBe(false);
    expect(voteKept("offline")).toBe(false);
  });

  it("ranks the open cards by share, and shows the % only after a vote", () => {
    // Each open card ranks in the grid; its bar starts hidden.
    for (const v of ["radio", "like-from-wheel", "more-colors"]) {
      expect(page).toMatch(new RegExp(`<div class="vgrid">.*?<div class="sc" data-v="${v}">.*?<div class="vr" hidden><span class="tr"><i></i></span><b></b></div><button class="vb"`, "s"));
    }
    // The built cards (Your own music files, the Nano) share the top row, with no vote button.
    expect(page).not.toContain('data-v="local-music"');
    expect(page).not.toContain('data-v="nano"');
    for (const title of ["Your own music files", "Nano"]) {
      expect(page).toMatch(new RegExp(`<div class="soon2">.*?<p class="sl done">now in the beta</p><h3>${title}</h3><p>[^<]*</p><p class="built">`, "s"));
    }
    expect(page).toContain('<span class="rk" hidden> Ranked by your votes so far.</span>');
    expect(parseShares({ shares: { nano: 23, "more-colors": 31, x: 5, radio: 1.5, "like-from-wheel": 101 }, top: "more-colors" }))
      .toEqual({ shares: new Map([["nano", 23], ["more-colors", 31]]), top: "more-colors" });
    expect(parseShares({ shares: { nano: 50, radio: 50 }, top: "x" })?.top).toBeNull();
    for (const a of [null, {}, { shares: {} }, { shares: [] }, { shares: { x: 3 } }]) expect(parseShares(a)).toBeNull();
    const page4 = ["nano", "radio", "like-from-wheel", "more-colors"] as const;
    const map = (n: number, r: number, l: number, m: number) => new Map([["nano", n], ["radio", r], ["like-from-wheel", l], ["more-colors", m]] as const);
    expect(ranked(page4, { shares: map(23, 23, 23, 31), top: "more-colors" }))
      .toEqual({ order: ["more-colors", "nano", "radio", "like-from-wheel"], top: "more-colors" });
    // No leader from the server (a tie): no "most wanted", even when rounding made one share bigger.
    expect(ranked(page4, { shares: map(34, 33, 33, 0), top: null }))
      .toEqual({ order: ["nano", "radio", "like-from-wheel", "more-colors"], top: null });
    // "Which color first?": hidden in the More colors card until this browser voted for it.
    expect(page).toMatch(/<div class="sc" data-v="more-colors">.*?<div class="fu" hidden><p>Which color first\?<\/p><div class="fc">(<button type="button" data-c="color-(pink|blue|green|red)" aria-pressed="false"><img src="beta-page\/nano\/\2\.webp" width="40" height="53" alt="">(Pink|Blue|Green|Red)<\/button>){4}<\/div><\/div><\/div><\/div>/s);
    expect(colorFrom("color-red")).toBe("color-red");
    for (const raw of [null, "", "red", "color-black", '"color-red"']) expect(colorFrom(raw)).toBeNull();
  });

  it("stops waiting for the bot check after the limit, so the button works again", async () => {
    vi.useFakeTimers();
    try {
      const never = withLimit(new Promise<string>(() => {}), 60_000, null);
      vi.advanceTimersByTime(59_999);
      let done = false;
      void never.then(() => { done = true; });
      await Promise.resolve();
      expect(done).toBe(false);
      vi.advanceTimersByTime(1);
      expect(await never).toBeNull();
    } finally {
      vi.useRealTimers();
    }
    expect(await withLimit(Promise.resolve("tok"), 60_000, null)).toBe("tok");
    expect(await withLimit(Promise.reject(new Error("x")), 60_000, null)).toBeNull();
  });

  it("is the loading fill as it stands, so the first draw changes nothing", () => {
    const f = loadingFill();
    expect(f).toMatchObject({ state: "loading", kind: "link", download: null, version: "Beta" });
    expect(page).toContain('<body class="one hm loading">');
    expect(page).toContain(`<div id="spots" class="${f.spotsClass}">${f.spots}</div>`);
    expect(page).toContain('<a class="cta"><svg');  // no link before an answer
    expect(page).toContain('<p class="bver"><b>Beta</b>');
    expect(page).toContain('<button class="cta" type="submit">Email me the link</button><p class="ok">Sent. Open it on your Mac.</p>');
  });

  it("links only to files that are there, seen from /beta (Jason OK 20:25 JST 11-23)", () => {
    // The page's links are relative, so at /beta (no slash) they point at the root files.
    const files = new Set(Object.keys(import.meta.glob("../public/**", { eager: false })).map((f) => f.slice("../public".length)));
    const at = (from: string, link: string) => {
      const u = new URL(link, `https://getmypod.app${from}`);
      return u.host === "getmypod.app" ? u.pathname : null;
    };
    const links = (html: string) => [...html.matchAll(/\s(?:href|src)="([^"#][^"]*)"|\scontent="(https:[^"]*)"/g)].map((m) => m[1] ?? m[2])
      .filter((l) => !/^(data|mailto):/.test(l) && (/^https:\/\/getmypod\.app\//.test(l) || !/^[a-z]+:/.test(l)) && /[./]/.test(l));
    const pageLinks = links(page).map((l) => at("/beta", l));
    expect(pageLinks).toEqual(expect.arrayContaining(["/privacy/index.html", "/beta-page/page.js", "/og-beta.png", "/favicon.ico"]));
    for (const p of pageLinks) expect(files.has(p!) || p === "/beta", p!).toBe(true);
    expect(page).not.toMatch(/(href|src)="\.\.\//);  // nothing above the root
    // The privacy page's links back go to /beta, its own files at the root.
    expect(links(privacy).filter((l) => l.includes("beta")).map((l) => at("/privacy/", l))).toEqual(["/beta", "/beta"]);
    expect(files.has("/beta.html")).toBe(true);
    expect(files.has("/index.html")).toBe(false);  // "/" is the Worker's 302 to /beta
    expect(files.has("/_redirects")).toBe(false);  // the old /beta -> / redirects are gone
  });
});

describe("invite welcome card (Jason OK 02:19 JST 11-24)", () => {
  const card = (query: string, body: string) => inviteCard(inviteID(new URLSearchParams(query).get("invite")), body);

  it("shows the open card for a valid id when spots are open, and while the download is coming", () => {
    expect(card("?invite=friends-01", "one hm open")).toBe("open");
    expect(card("?invite=Friends_01", "one hm soon")).toBe("open");
  });

  it("shows the full card for a valid id when the beta is full", () => {
    expect(card("?invite=friends-01", "one hm full")).toBe("full");
  });

  it("shows no card for a bad id or no id, and none before the page has its state", () => {
    for (const q of ["?invite=", "?invite=a%20b", "?invite=<b>", `?invite=${"a".repeat(33)}`, "?x=1", ""]) {
      expect(card(q, "one hm open")).toBeNull();
      expect(card(q, "one hm full")).toBeNull();
    }
    expect(card("?invite=friends-01", "one hm loading")).toBeNull();
  });

  it("is in the page hidden, with both texts and buttons, its style and image from our own site", () => {
    const ov = page.match(/<div class="ov" id="inv"[\s\S]*?<\/a><\/div><\/div><\/div>/)?.[0] ?? "";
    expect(ov).toMatch(/^<div class="ov" id="inv" hidden role="dialog" aria-modal="true" aria-labelledby="invh">/);
    expect(ov).toContain('<h2 id="invh">You’re invited.</h2>');
    expect(ov).toContain('<p class="io">So glad you came. <br>The myPod beta is on us.</p>');
    expect(ov).toContain('<p class="if">The beta is on us, and it’s full right now. <br>Join the waitlist, and we’ll write to you.</p>');
    expect(ov).toContain('<a class="io" href="#inv">Come on in</a><a class="if" href="#inv">Join the waitlist</a>');
    expect(ov).toContain('<img src="beta-page/invite-cappy.webp" width="170" height="170" alt="">');
    expect(ov).not.toContain("style=");
    expect(page).toContain('<link rel="stylesheet" href="beta-page/invite.css">');
    expect(sources(policy("/beta"), "style-src")).toContain("'self'");
    expect(sources(policy("/beta"), "img-src")).toContain("'self'");
  });
});
