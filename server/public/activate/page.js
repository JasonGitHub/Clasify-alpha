// The activation page (card BX). It reads ?d= or ?c=, removes it from the address bar at once,
// and keeps the code, the token and the email in memory only. It never confirms on open,
// because some mail programs open links by themselves.
import { fromBuy, fromConfirm, fromPeek, fromStart, joinFirst, opened, screen, stripeURL } from "./logic.js";
import { dayOf, fromStore, readFrom, sendSiteEvent, visitPath } from "../beta-page/logic.js";

const api = "https://api.getmypod.app";
// The Turnstile widget for getmypod.app (managed). The site key is public.
const turnstileSiteKey = "0x4AAAAAAGIRWYxmCoZOyxc0";

const gray = 'fill="none" stroke="#9aa4ae"';
const icons = {
  mail: '<rect x="14" y="26" width="82" height="58" rx="9" fill="none" stroke="#3f8fd8" stroke-width="10"/><path d="M18 32l37 28 37-28" fill="none" stroke="#3f8fd8" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>',
  check: '<path d="M28 52l20 20L82 30" fill="none" stroke="#34c759" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>',
  people: `<circle cx="40" cy="40" r="15" ${gray} stroke-width="9"/><circle cx="72" cy="40" r="15" ${gray} stroke-width="9"/><path d="M14 92c0-18 12-28 26-28s26 10 26 28M50 74c6-7 13-10 22-10 14 0 24 10 24 28" ${gray} stroke-width="9" stroke-linecap="round"/>`,
  clock: `<circle cx="55" cy="55" r="38" ${gray} stroke-width="10"/><path d="M55 34v22l14 9" ${gray} stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>`,
  power: `<circle cx="55" cy="58" r="34" ${gray} stroke-width="10" stroke-dasharray="168 46" stroke-dashoffset="-23" stroke-linecap="round" transform="rotate(-90 55 58)"/><path d="M55 16v36" stroke="#9aa4ae" stroke-width="10" stroke-linecap="round"/>`,
  macs: `<rect x="10" y="22" width="56" height="40" rx="6" ${gray} stroke-width="9"/><rect class="cut" x="44" y="48" width="56" height="40" rx="6" stroke="#9aa4ae" stroke-width="9"/>`,
  cross: `<path d="M32 32l46 46M78 32L32 78" ${gray} stroke-width="12" stroke-linecap="round"/>`,
};

// Join myPod (/join/): the same page with its own words. A new email goes on to Stripe; before it
// goes, this tab keeps the new page code and the email (sessionStorage, this tab only), so Stripe's
// back link (/join/?back=1) opens the page as it was. Stripe never sees the code.
const join = location.pathname.startsWith("/join");
const tab = { code: "mypod.join.code", email: "mypod.join.email" };
const kept = (/** @type {string} */ key) => { try { return join ? sessionStorage.getItem(key) : null; } catch { return null; } };
const start = opened(location.search, kept(tab.code));
const back = Boolean(start.code) && new URLSearchParams(location.search).get("back") === "1";
const first = join ? joinFirst(start, location.search, back ? kept(tab.email) : null) : null;
history.replaceState(null, "", location.pathname);  // the code or token leaves the address bar and the history
let code = start.code ?? "";
let email = back ? kept(tab.email) ?? "" : "";  // Stripe's back link: the email this tab typed
let retry = () => {};

const view = document.getElementById("view");
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; };

function show(s) {
  // Join: signed in. Every ending is the ticket page "It's yours" (no Stripe session there).
  if (join && s.kind === "done") return location.assign("/thanks?in=1");
  view.replaceChildren();
  if (s.icon) {
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("class", "icon"); svg.setAttribute("viewBox", "0 0 110 110"); svg.setAttribute("aria-hidden", "true");
    svg.innerHTML = icons[s.icon];
    view.append(svg);
  }
  const h1 = el("h1", "", s.kind === "buy" ? "Join " : s.title);
  if (s.kind === "buy") h1.append(el("em", "", "myPod"));  // "myPod" in the launch blue
  view.append(h1);
  const text = el("p", "text");
  s.lines.forEach((parts, i) => {
    if (i) text.append(document.createElement("br"));
    for (const part of parts) text.append(part === "@" ? el("b", "", s.email) : part);
  });
  view.append(text);
  if (s.kind === "buy") view.append(buyBox());
  if (s.kind === "email") view.append(form());
  if (s.kind === "confirm") view.append(button(join ? "Sign in" : "Confirm", () => confirm(s.email)));
  if (s.kind === "sent") view.append(links([["Send again", () => send(email)], ["Use another email", () => show(screen("email", "", join))]]));
  if (s.kind === "error" && !join) view.append(links([["Try again", () => retry()]]));
  document.title = `${s.title} · myPod`;
}

/** Join: the page's own words from its HTML (the price lives on the site, never in the app). */
const words = (/** @type {string} */ id) => document.getElementById(id)?.textContent ?? "";

/** Join: [Buy myPod · $19.99], the grey line, and "Already bought it? Sign in". */
function buyBox() {
  const box = el("div", "buy");
  const go = button(words("buy-label"), () => buy(go));
  go.classList.add("cta");
  box.append(go, el("p", "note", words("buy-note")), aside(words("signin-ask"), "Sign in", () => show(screen("email", "", true))));
  return box;
}
/** Join: a grey question and its link ("Already bought it? Sign in", "New here? Buy myPod"). */
function aside(question, label, act) {
  const p = el("p", "aside", question + " ");
  const b = el("button", "link", label);
  b.addEventListener("click", act);
  p.append(b);
  return p;
}

/** Join: Buy goes straight to Stripe; the page code (from the app) lets the payment unlock that Mac. */
async function buy(go) {
  // `link` only names the event `stripe_opened` (CLA-214); the server keeps nothing of it here.
  const answer = await post("/v1/buy", code ? { code, link: keptFrom().from ?? null } : {});
  if (typeof answer?.code === "string") code = answer.code;  // the old code is used up
  const next = fromBuy(answer);
  if ("url" in next) {
    try { sessionStorage.setItem(tab.code, code); sessionStorage.removeItem(tab.email); } catch { /* no back link then */ }
    location.assign(next.url);
    return;
  }
  go.disabled = false;
  show(next);
}

function form() {
  const f = el("form", "row");
  const input = el("input", "field");
  Object.assign(input, { type: "email", name: "email", required: true, autocomplete: "email", maxLength: 254, value: email });
  input.setAttribute("aria-label", "Email");
  const go = el("button", "button", join ? "Continue" : "Send link");
  f.append(input, go);
  f.addEventListener("submit", (e) => { e.preventDefault(); go.disabled = true; send(input.value.trim().toLowerCase()); });  // as the server stores it
  const box = el("div");
  if (join) box.append(f, aside("New here?", "Buy myPod", () => show(screen("buy", "", true))));
  else box.append(f, el("p", "note", "One email per person. No password."));
  if (join) input.placeholder = "Your email";
  queueMicrotask(() => input.focus());
  return box;
}
const button = (label, act) => { const b = el("button", "button", label); b.addEventListener("click", () => { b.disabled = true; act(); }); return b; };
function links(items) {
  const row = el("div", "links");
  for (const [label, act] of items) {
    const b = el("button", "link", label);
    b.addEventListener("click", () => { for (const other of row.children) other.disabled = true; act(); });
    row.append(b);
  }
  return row;
}

async function post(path, body) {
  try {
    const r = await fetch(api + path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body), referrerPolicy: "no-referrer" });
    return await r.json();
  } catch { return null; }
}

/** The bot check runs without a box, unless Cloudflare asks. A new token for each send. */
function human() {
  return new Promise((resolve) => {
    const box = document.getElementById("turnstile");
    if (!window.turnstile) return resolve(null);
    window.turnstile.remove?.(box);
    window.turnstile.render(box, {
      sitekey: turnstileSiteKey, appearance: "interaction-only",
      callback: resolve, "error-callback": () => resolve(null), "expired-callback": () => resolve(null),
    });
  });
}

/** CLA-208: the short-link key that /beta kept in this browser, if any (beta-page/logic.js). */
function keptFrom() {
  try {
    const key = readFrom(localStorage.getItem(fromStore), dayOf(Date.now()));
    return key ? { from: key } : {};
  } catch { return {}; }
}

// PostHog `site_visit`: this page ran its script. The link is the key kept by /beta, if any.
// /join/ sends its own event instead, `join_page_opened` (CLA-214): with the page code from the app,
// which the server only reads. Not on Stripe's back link: that is the same visit.
if (!join) sendSiteEvent(api + visitPath, { page: "activate", link: keptFrom().from ?? null });
else if (code && !back) sendSiteEvent(api + visitPath, { page: "join", code, link: keptFrom().from ?? null });

// One send at a time: each one uses up the page code, so a second click would get "code".
let sending = false;
async function send(address) {
  if (sending) return;
  sending = true;
  try { await sendOnce(address); } finally { sending = false; }
}
async function sendOnce(address) {
  email = address;
  retry = () => send(address);
  if (!code) return show(screen("pageExpired", "", join));
  const token = await human();
  if (!token) return show(screen("error", "", join));
  const answer = await post("/v1/start", { code, email: address, turnstile: token, ...keptFrom(), ...(join ? { join: true } : {}) });
  if (typeof answer?.code === "string") code = answer.code;  // the old code is used up
  else if (answer?.error === "code") code = "";
  const pay = join ? stripeURL(answer) : null;
  if (pay) {  // a new email: on to Stripe, with the email filled in there
    try { sessionStorage.setItem(tab.code, code); sessionStorage.setItem(tab.email, address); } catch { /* no back link then */ }
    location.assign(pay);
    return;
  }
  const next = fromStart(answer, address, join);
  if (next.email) email = next.email;
  show(next);
}

async function peek(token) {
  retry = () => peek(token);
  show(fromPeek(await post("/v1/peek", { token }), join));
  // The Confirm button needs the token; the next screen keeps it in this closure only.
  confirm = async (address) => { retry = () => confirm(address); show(fromConfirm(await post("/v1/confirm", { token }), address, join)); };
}
let confirm = async (_address) => {};

if (start.token) peek(start.token);
else if (join) show(screen(first === "email" || first === "error" ? first : "buy", "", true));  // Join v2: Buy works with no code too
else if (start.code) show(screen("email", "", join));
else show(screen("pageExpired", "", join));
