// CLA-172: the beta page comes with its live parts already in it (the button or the form,
// "Beta N", the count and the bar), so the first picture is the final one. The rules and the
// changes are logic.js's, the same ones page.js uses, so the server and the page cannot differ.
import { seatsStopped } from "./macs";
import { edits, fill, inviteCard, inviteID, parseBeta, withState, type Fill } from "../public/beta-page/logic.js";
import { beta, testBuild } from "./beta";

/**
 * How long the page waits for the count (one D1 batch, src/beta.ts). Slower, and the page comes as
 * it is (body.loading) and asks itself. A whole page a little later is better than a late button,
 * so this covers a cold start far from the database; the fallback is for errors.
 */
export const fillWait = 1500;

/** How long the rewrite of the whole page may take before the plain page goes out instead. */
export const rewriteWait = 2000;

/** Where the beta page is (public/beta.html; Jason OK 20:25 JST 11-23). */
export const betaPath = "/beta";

/** The page paths the Worker fills. Every other asset goes out as it is. */
export function isBetaPage(request: Request): boolean {
  return request.method === "GET" && new URL(request.url).pathname === betaPath;
}

/**
 * The paths that send people to the beta page: "/" until the launch page is there, "/beta/" (one
 * form only), and "/index.html", the page's old file. Always a 302, never a 301: browsers keep a
 * 301 for good, and "/" gets its own page later. The query string goes along.
 */
const toBeta = new Set(["/", "/beta/", "/index.html"]);

export function betaRedirect(request: Request): Response | null {
  const url = new URL(request.url);
  if (!toBeta.has(url.pathname)) return null;
  return new Response(null, { status: 302, headers: { Location: betaPath + url.search, "Cache-Control": "no-store" } });
}

/**
 * The beta page, filled. Without an answer in `fillWait` (or with an error) the page goes out as
 * it is, and page.js loads the count as before. Never a 500 for the page.
 */
export async function betaPage(request: Request, env: Env, assets: Fetcher, fetcher: typeof fetch = fetch,
  later?: (work: Promise<unknown>) => void): Promise<Response> {
  // No conditional request: a 304 would bring back an older copy of the page.
  const plain = new Headers(request.headers);
  plain.delete("If-None-Match");
  plain.delete("If-Modified-Since");
  const asset = () => assets.fetch(new Request(request.url, { method: "GET", headers: plain }));
  const page = await asset();
  if (!page.ok || !(page.headers.get("Content-Type") ?? "").startsWith("text/html")) return page;
  let timer: ReturnType<typeof setTimeout> | null = null;
  const late = new Promise<null>((resolve) => { timer = setTimeout(() => resolve(null), fillWait); });
  const answer = await Promise.race([beta(env.DB, Number(env.CAP), fetcher, Date.now(), testBuild(env), later, seatsStopped(env)), late]).catch(() => null);
  clearTimeout(timer);
  if (!answer) return page;
  // The rewrite reads the whole page. If it fails or stalls, the first body is used up: send the
  // plain page again. Never a 500, never a hang.
  let stall: ReturnType<typeof setTimeout> | null = null;
  const stalled = new Promise<null>((resolve) => { stall = setTimeout(() => resolve(null), rewriteWait); });
  const f = fill(parseBeta(answer));
  const card = inviteCard(inviteID(new URL(request.url).searchParams.get("invite")), f.state);
  const out = await Promise.race([filled(page, f, card), stalled]).catch(() => null);
  clearTimeout(stall);
  return out ?? asset();
}

/**
 * The page with one fill written in. Same headers (the CSP), but kept 30 s at most, with no validator.
 * It goes out in one piece with its length, as the plain asset does: a page sent in pieces lets the
 * browser paint the hero half-parsed, and the next frame moves it.
 */
export async function filled(page: Response, f: Fill, card: "open" | "full" | null = null): Promise<Response> {
  let rewriter = new HTMLRewriter();
  // A valid ?invite= shows the welcome card in the first picture (page.js only wires it). Classes
  // and one removed attribute: the id never goes into the page.
  if (card) {
    const add = (el: Element, name: string) => el.setAttribute("class", [el.getAttribute("class"), name].filter(Boolean).join(" "));
    rewriter = rewriter
      .on("html", { element(el) { add(el, "inv"); } })
      .on("#inv", { element(el) { el.removeAttribute("hidden"); add(el, card); } });
  }
  for (const e of edits(f)) {
    rewriter = rewriter.on(e.selector, {
      element(el) {
        if (e.state) el.setAttribute("class", withState(el.getAttribute("class") ?? "", e.state));
        else if (e.attr) e.value == null ? el.removeAttribute(e.attr) : el.setAttribute(e.attr, e.value);
        else if (e.html !== undefined) el.setInnerContent(e.html, { html: true });
        else if (e.text !== undefined) el.setInnerContent(e.text);
      },
    });
  }
  const out = rewriter.transform(page);
  const body = await out.arrayBuffer();
  const answer = new Response(body, out);
  answer.headers.set("Cache-Control", "max-age=30");
  answer.headers.set("Content-Length", String(body.byteLength));
  answer.headers.delete("ETag");
  answer.headers.delete("Last-Modified");
  return answer;
}
