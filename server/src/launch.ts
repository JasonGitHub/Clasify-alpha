// CLA-175: the launch page for "/". Its files are in public/launch/ and are never public under
// /launch/. Only where LAUNCH_PAGE is "1" (live since Jason's OK, 21:54 JST 12-06, and the test server) does "/" serve
// it, and do its own files answer at the root paths the page asks for (covers/, paw/, og.png...).
// Without the switch, everything stays as before: "/" goes to /beta, and those paths are 404.
// The "thank you" page (/thanks, Stripe's success_url) is not behind the switch: a buyer must land
// on it whenever payment pages can be made (Jason's live test with a 100% code, 11-24).
import { seatsStopped } from "./macs";
import { parseBeta } from "../public/beta-page/logic.js";
import { betaStepSelector, downloadHref, downloadSelector } from "../public/launch-page/logic.js";
import { beta, testBuild } from "./beta";
import { launchScripts, launchStyles } from "./launch-hashes";
import { launchDownload, launchFeedOn } from "./launchfeed";
import { inviteOf } from "./invitelinks";
import { fillWait } from "./page";
import { toolAgent } from "./siteevents";

/** The switch. Only "1" turns the launch page on. */
export function launchOn(env: Env): boolean {
  return env.LAUNCH_PAGE === "1";
}

/** The paths that run the Worker before the static files on live: run_worker_first in wrangler.jsonc. */
export const workerFirstPaths = ["/", "/beta", "/beta/", "/launch", "/launch/*", "/thanks"];

export function workerFirst(path: string): boolean {
  return workerFirstPaths.some((p) => p.endsWith("/*") ? path.startsWith(p.slice(0, -1)) : path === p);
}

/** The iPhone page (public/iphone/). */
export const phonePath = "/iphone/";
/**
 * The Mac page's own address, on every device (Jason 13:24 JST 01-02). No slash at the end: the page asks
 * for its files next to itself. Search engines keep "/" (the page's canonical link). "/?for=mac" still works.
 */
export const macPath = "/mac";

/**
 * "/" opens the page that fits the device: a Mac gets the Mac page; an iPhone, Android, Windows or Linux
 * gets the iPhone page (Jason 15:45 and 15:51 JST 12-31). Always the Mac page for: a link from our own
 * site (the iPhone | Mac switch, the guides), an invite link, and crawlers and tools, so search engines
 * keep "/" as the Mac page.
 */
export function opensPhonePage(request: Request): boolean {
  const ua = request.headers.get("User-Agent");
  return isFreshVisit(request) && !toolAgent(ua) && /iPhone|iPad|iPod|Android|Mobile|Windows|Linux|X11|CrOS/.test(ua ?? "");
}

/** Both answers of "/" depend on these: a browser must not reuse the page of another kind of visit. */
export const homeVary = "User-Agent, Sec-Fetch-Site";

/** Not from our own site, not asked for the Mac page by name, not an invite link. */
function isFreshVisit(request: Request): boolean {
  return new URL(request.url).pathname !== macPath && request.headers.get("Sec-Fetch-Site") !== "same-origin"
    && new URL(request.url).searchParams.get("for") !== "mac" && !inviteOf(request.url);
}

/**
 * An iPad says "Macintosh" to the server; only its touch screen tells. The Worker puts this first in the
 * head of a fresh visit, so the Mac page never shows before the iPhone page.
 */
export const tabletScript = 'if(/Macintosh/.test(navigator.userAgent)&&navigator.maxTouchPoints>1){document.documentElement.style.display="none";location.replace("/iphone/"+location.search)}';
/** Its CSP hash; test/device.test.ts checks it. */
export const tabletHash = "'sha256-Po/9XKfeOm/JtWNPjbuuinSETT7L5MiD6CzjaVKnWVs='";

/** Where the launch page's files are. */
export const launchDir = "/launch";

/**
 * The page's CSP: the beta page's hosts, and its inline scripts and styles by hash only. The Worker
 * sends it, not public/_headers: with all the style hashes the line is too long for that file.
 * After a new index.html: node scripts/csp-hashes.mjs (writes src/launch-hashes.ts).
 */
export const launchCSP = [
  "default-src 'none'",
  `script-src 'self' https://challenges.cloudflare.com https://static.cloudflareinsights.com ${launchScripts.join(" ")} ${tabletHash}`,
  "frame-src https://challenges.cloudflare.com",
  "connect-src 'self' https://api.getmypod.app https://cloudflareinsights.com",
  `style-src 'self' 'unsafe-hashes' ${launchStyles.join(" ")}`,
  "img-src 'self' data:",
  "media-src 'self'",
  "base-uri 'none'",
  "form-action 'none'",
  "frame-ancestors 'none'",
].join("; ");

/**
 * The wiring the Worker adds to the design: wire.js and its few styles (wire.css). wire.js loads the
 * bot check only when the form is sent.
 */
export const launchWiring = '<link rel="stylesheet" href="/launch-page/wire.css"><script type="module" src="/launch-page/wire.js"></script>';

/** `work` within `fillWait`, or null. */
async function inTime<T>(work: Promise<T>): Promise<T | null> {
  let timer: ReturnType<typeof setTimeout> | null = null;
  const late = new Promise<null>((resolve) => { timer = setTimeout(() => resolve(null), fillWait); });
  const answer = await Promise.race([work, late]).catch(() => null);
  clearTimeout(timer);
  return answer;
}

/** The beta answer (the newest build and the seats) within `fillWait`, or null. */
async function betaNow(env: Env, fetcher: typeof fetch, later?: (work: Promise<unknown>) => void) {
  const answer = await inTime(beta(env.DB, Number(env.CAP), fetcher, Date.now(), testBuild(env), later, seatsStopped(env)));
  return answer ? parseBeta(answer) : null;
}

/**
 * The launch build within `fillWait` (LAUNCH_FEED "1" only): its DMG, null (no launch build: the beta
 * rules apply), or "late" (no answer in time: the page leaves the link to its own script, which asks again).
 */
async function launchNow(env: Env, fetcher: typeof fetch): Promise<string | null | "late"> {
  if (!launchFeedOn(env)) return null;
  const answer = await inTime(launchDownload(env, fetcher, Date.now()).then((url) => ({ url })));
  return answer ? answer.url : "late";
}

/**
 * A page file from /launch/, changed by `rewriter` (GET only), with its CSP and the beta page's other
 * page headers. Sent in one piece with its length, like the beta page, so nothing moves after the
 * first paint.
 */
async function servePage(request: Request, file: Response, rewriter: HTMLRewriter, csp: string, cache: string): Promise<Response> {
  if (!file.ok) return file;
  const out = request.method === "GET" ? rewriter.transform(file) : file;
  const body = request.method === "GET" ? await out.arrayBuffer() : null;
  const page = new Response(body, out);
  page.headers.set("Content-Security-Policy", csp);
  page.headers.set("Referrer-Policy", "no-referrer");
  page.headers.set("X-Content-Type-Options", "nosniff");
  page.headers.set("Cache-Control", cache);
  if (body) page.headers.set("Content-Length", String(body.byteLength));
  page.headers.delete("ETag");
  page.headers.delete("Last-Modified");
  return page;
}

/**
 * The launch page with the wiring. "Try it first" comes with the current build when the beta
 * answer is there within `fillWait` (else wire.js fills it).
 */
async function launchPage(request: Request, env: Env, assets: Fetcher, url: URL, fetcher: typeof fetch,
  later?: (work: Promise<unknown>) => void): Promise<Response> {
  const file = await assets.fetch(new Request(new URL(launchDir + "/" + url.search, url), request));
  const launch = file.ok && request.method === "GET" ? await launchNow(env, fetcher) : "late";
  const href = launch === "late" ? null : launch ?? downloadHref((await betaNow(env, fetcher, later)) ?? undefined);
  let rewriter = new HTMLRewriter();
  if (isFreshVisit(request)) rewriter = rewriter.on("head", { element(el) { el.prepend(`<script>${tabletScript}</script>`, { html: true }); } });
  rewriter = rewriter.on("body", { element(el) { el.append(launchWiring, { html: true }); } });
  // `data-download` stays after the href changes, so wire.js still knows a Download press (PostHog).
  rewriter = rewriter.on(downloadSelector, { element(el) { el.setAttribute("data-download", ""); if (href) el.setAttribute("href", href); } });
  // The launch build asks for no email at the start: its Install list has 3 steps. Late: wire.js decides.
  if (launch !== null && launch !== "late") rewriter = rewriter.on(betaStepSelector, { element(el) { el.remove(); } });
  const page = await servePage(request, file, rewriter, launchCSP, href ? "max-age=30" : "no-cache");
  if (page.ok) page.headers.set("Vary", homeVary);
  return page;
}

/** Where Stripe sends the buyer back (src/stripe.ts success_url). The file is launch/thanks.html. */
export const thanksPath = "/thanks";
/** The Black myPod on the thanks page (public/launch/color-black.png). */
export const thanksDevice = "/color-black.png";
/** The Silver myPod on the guides and the press page (public/launch/color-silver.png). */
export const pagesDevice = "/color-silver.png";

/**
 * The "thank you" page's CSP: its own files only (no inline script or style), and our API. No other
 * host: the page asks only our server, never Stripe.
 */
export const thanksCSP = [
  "default-src 'none'",
  "script-src 'self'",
  "connect-src 'self' https://api.getmypod.app",
  "style-src 'self'",
  "img-src 'self'",
  "base-uri 'none'",
  "form-action 'none'",
  "frame-ancestors 'none'",
].join("; ");

/**
 * The "thank you" page (card CM), with the Mac count of a purchase (PAID_MACS) and "Download for Mac"
 * set to the newest build, also when the beta is full: a buyer needs no seat. Never cached: the
 * address holds the payment's session ID.
 */
async function thanksPage(request: Request, env: Env, assets: Fetcher, url: URL, fetcher: typeof fetch,
  later?: (work: Promise<unknown>) => void): Promise<Response> {
  const file = await assets.fetch(new Request(new URL(launchDir + "/thanks", url), request));
  const launch = file.ok && request.method === "GET" ? await launchNow(env, fetcher) : "late";
  const dmg = launch === "late" ? null : launch ?? (await betaNow(env, fetcher, later))?.url ?? null;
  const macs = /^[1-9]$/.test(env.PAID_MACS) ? env.PAID_MACS : "3";
  let rewriter = new HTMLRewriter().on("[data-macs]", { element(el) { el.setInnerContent(macs); } });
  if (dmg) rewriter = rewriter.on("a[data-dl]", { element(el) { el.setAttribute("href", dmg); } });
  const page = await servePage(request, file, rewriter, thanksCSP, "no-store");
  if (page.ok) page.headers.set("X-Robots-Tag", "noindex");
  return page;
}

const notFound = () => new Response("not found", { status: 404 });

/** A link that never changes, for sites that list myPod (CLA-216): it goes to the launch build's DMG. */
export const downloadPath = "/download";

/**
 * 302 to the launch feed's DMG (only a dl.getmypod.app/launch/ file passes `launchDMG`), or to "/"
 * when there is no good link (switch off, no feed, a bad feed). Through a short feed outage the last
 * good link stays, like the home page's Download button (`launchDownload`). Never cached, never listed by a
 * search engine. It sends no event and counts nothing (a new count needs Jason's OK).
 */
async function downloadRedirect(env: Env, fetcher: typeof fetch): Promise<Response> {
  const dmg = await launchDownload(env, fetcher, Date.now()).catch(() => null);
  return new Response(null, { status: 302, headers: { Location: dmg ?? "/", "Cache-Control": "no-store", "X-Robots-Tag": "noindex" } });
}

/**
 * The launch page's part of routing, or null when it is not its business. Paths with a file at the
 * root never come here (the static files come first); the page's own files are only in /launch/.
 */
export async function launchRoute(request: Request, env: Env, assets: Fetcher, fetcher: typeof fetch = fetch,
  later?: (work: Promise<unknown>) => void): Promise<Response | null> {
  const url = new URL(request.url);
  const path = url.pathname;
  // Never public under its own folder, with or without the switch.
  if (path === launchDir || path.startsWith(launchDir + "/")) return notFound();
  if (request.method !== "GET" && request.method !== "HEAD") return null;
  if (path === downloadPath) return downloadRedirect(env, fetcher);
  // The "thank you" page, with or without the switch.
  if (path === thanksPath) return thanksPage(request, env, assets, url, fetcher, later);
  if (path.startsWith(thanksPath)) return notFound();  // /thanks.html, /thanks/: never the unfilled file
  // The device pictures of the thanks page and of the guides live with the launch page's files; serve
  // them with or without the switch.
  if (path === thanksDevice || path === pagesDevice) return assets.fetch(new Request(new URL(launchDir + path, url), request));
  if (!launchOn(env)) return null;
  if (path === "/" && opensPhonePage(request)) {
    return new Response(null, { status: 302, headers: { Location: phonePath + url.search, "Cache-Control": "no-store", Vary: homeVary } });
  }
  if (path === macPath + "/") return new Response(null, { status: 308, headers: { Location: macPath + url.search } });
  if (path === "/" || path === macPath) return launchPage(request, env, assets, url, fetcher, later);
  if (path === "/index.html") return new Response(null, { status: 302, headers: { Location: "/" + url.search, "Cache-Control": "no-store" } });
  if (path.startsWith("/v1/")) return null;
  // A file of the launch page, at the root path the page uses. No file there: not ours.
  const file = await assets.fetch(new Request(new URL(launchDir + path, url), request));
  return file.status === 404 ? null : file;
}
