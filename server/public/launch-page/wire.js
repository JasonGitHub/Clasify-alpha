// CLA-175: the launch page's live parts. The Worker loads this file into public/launch/index.html, so
// a new design drops in without edits: "Try it first" gets the current build (src/launch.ts writes it
// first; this file only fills what the server could not), "Buy myPod" opens Stripe's payment page,
// and the phones' "Email me the link" form sends the beta page's link mail with the same bot check
// and the invite id. The bot check's script loads only when the form is sent.
import { apiBase, downloadPath, formBody, formLine, formState, humanWait, inviteID, parseBeta, sendSiteEvent, siteKey, takeFrom, visitPath, withLimit } from "../beta-page/logic.js";
import { betaPage, betaStepSelector, betaWithFrom, buyResult, buySelector, downloadHref, downloadMark, downloadSelector, launchLink, toBetaPage } from "./logic.js";

const api = apiBase(location.hostname);
const invite = inviteID(new URLSearchParams(location.search).get("invite"));
/** The short-link key, as on the beta page (short links come here since 01:29 JST 12-08): this
 * visit's key for the visit and Download counts, the kept key for "Email me the link". */
const { from, kept: keptFrom } = takeFrom(location, history, () => localStorage, Date.now());

// PostHog `site_visit` (this page ran its script), and `download_pressed` for "Try it first".
sendSiteEvent(api + visitPath, { page: location.pathname === "/" || location.pathname === "/mac" ? "home" : "launch", link: from });
document.addEventListener("click", (e) => {
  const a = e.target instanceof Element ? e.target.closest(downloadMark) : null;
  const href = a?.getAttribute("href");
  if (href && !toBetaPage(href)) sendSiteEvent(api + downloadPath, { link: from });  // not the way to the beta page
});

// Links the server already sent to the beta page keep this visit's source too.
for (const a of document.querySelectorAll(downloadMark)) if (a.getAttribute("href") === betaPage) a.setAttribute("href", betaWithFrom(from));

/** "Try it first" links that the server did not fill: the beta page at once, the DMG once known. */
async function fillDownloads() {
  const links = /** @type {NodeListOf<HTMLAnchorElement>} */ (document.querySelectorAll(downloadSelector));
  if (!links.length) return;
  for (const a of links) { a.setAttribute("data-download", ""); a.setAttribute("href", betaWithFrom(from)); }
  let beta = null, launch = null;
  try {
    const r = await fetch(api + "/v1/beta", { referrerPolicy: "no-referrer", signal: AbortSignal.timeout(5000) });
    const json = await r.json();
    beta = parseBeta(json);
    launch = launchLink(json);
  } catch { /* stays on the beta page */ }
  const href = launch ?? downloadHref(beta);
  if (href) for (const a of links) a.setAttribute("href", href === betaPage ? betaWithFrom(from) : href);
  if (launch) for (const step of document.querySelectorAll(betaStepSelector)) step.remove();  // as src/launch.ts
}

const form = /** @type {HTMLFormElement | null} */ (document.getElementById("wl"));

/** @type {Promise<boolean> | null} */
let turnstileScript = null;

/** Loads Cloudflare's bot check once, at the first send. False: it did not load. */
export function loadTurnstile() {
  turnstileScript ??= new Promise((resolve) => {
    const s = document.createElement("script");
    s.src = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit";
    s.async = true;
    s.onload = () => resolve(true);
    s.onerror = () => { turnstileScript = null; resolve(false); };
    document.head.append(s);
  });
  return turnstileScript;
}

/** The Turnstile token, or null (no script, an error, or no answer in time). */
async function human() {
  if (!form || !(await withLimit(loadTurnstile(), 10_000, false))) return null;
  const w = /** @type {any} */ (window).turnstile;
  if (!w) return null;
  const box = document.createElement("div");
  box.className = "ts";
  form.after(box);
  /** @type {Promise<string | null>} */
  const token = new Promise((resolve) => {
    try {
      w.render(box, { sitekey: siteKey(location.hostname), appearance: "interaction-only",
        callback: resolve, "error-callback": () => resolve(null), "expired-callback": () => resolve(null) });
    } catch {
      resolve(null);
    }
  });
  const result = await withLimit(token, humanWait, null);
  try { w.remove?.(box); } catch { /* already gone */ }
  box.remove();
  return result;
}

/** POST /v1/link, or null with no answer in 10 s. */
async function post(/** @type {object} */ body) {
  try {
    const r = await fetch(api + "/v1/link", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
      referrerPolicy: "no-referrer", signal: AbortSignal.timeout(10000) });
    return await r.json();
  } catch {
    return null;
  }
}

if (form) {
  const input = /** @type {HTMLInputElement} */ (form.querySelector("input"));
  const button = /** @type {HTMLButtonElement} */ (form.querySelector("button"));
  const line = /** @type {HTMLElement} */ (form.querySelector(".ok"));
  const result = (/** @type {import("../beta-page/logic.js").FormState} */ state) => {
    line.textContent = formLine(state, "link");
    form.classList.toggle("done", state === "ok");
    line.style.display = state === "ok" ? "" : "block";
    form.dataset.state = state;
  };
  let sending = false;
  // The design's own submit handler only draws "Sent". This one runs first (capture on the
  // document) and stops it, then really sends.
  document.addEventListener("submit", async (e) => {
    if (e.target !== form) return;
    e.preventDefault();
    e.stopPropagation();
    if (sending) return;
    if (!input.checkValidity()) return result("bad");
    sending = true;
    button.disabled = true;
    try {
      const token = await human();
      result(token ? formState(await post(formBody(input.value.trim(), token, invite, keptFrom))) : "bot");
    } finally {
      sending = false;
      button.disabled = false;
    }
  }, true);
}

/** The line under the Buy button when checkout cannot open. The same words for every kind. */
export const buyFailLine = "Sorry, checkout isn’t open right now. Please try again later.";

/**
 * A Buy press that did not open the payment page. Every failure comes here, with its kind. The
 * button comes back, and one plain line shows under it until the next Buy press.
 * @param {HTMLAnchorElement} a
 * @param {"sales" | "busy" | "other"} _kind
 */
function buyFailed(a, _kind) {
  buying = false;
  a.removeAttribute("aria-disabled");
  a.style.opacity = "";
  const line = document.createElement("p");
  line.className = "bfail";
  line.setAttribute("role", "status");
  line.textContent = buyFailLine;
  // In the hero, the line goes under both buttons ("Try free" stays next to Buy); in the price section, under Buy.
  const hero = a.closest(".hero .row");
  (hero?.querySelector(".tryh") ?? a).after(line);
}

/** The button back to normal with no line: when the next press starts, or back from Stripe (then Buy works again). */
function buyReset(/** @type {HTMLAnchorElement} */ a) {
  a.removeAttribute("aria-disabled");
  a.style.opacity = "";
  for (const line of document.querySelectorAll(".bfail")) line.remove();
}

/** True from a Buy press until it fails or the person comes back from Stripe: one payment page per press. */
let buying = false;
for (const a of /** @type {NodeListOf<HTMLAnchorElement>} */ (document.querySelectorAll(buySelector))) {
  a.addEventListener("click", async (e) => {
    e.preventDefault();
    if (buying) return;
    buying = true;
    buyReset(a);
    a.setAttribute("aria-disabled", "true");
    a.style.opacity = ".6";
    let status = null, json = null;
    try {
      const r = await fetch(api + "/v1/buy", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(from ? { link: from } : {}),
        referrerPolicy: "no-referrer", signal: AbortSignal.timeout(15000) });
      status = r.status;
      json = await r.json().catch(() => null);
    } catch { /* no answer */ }
    const result = buyResult(status, json);
    if ("url" in result) {
      location.assign(result.url);
      // Back from Stripe (the page may come from the back-forward cache): the button works again.
      addEventListener("pageshow", () => { buying = false; buyReset(a); }, { once: true });
    } else {
      buyFailed(a, result.error);
    }
  });
}

fillDownloads();
