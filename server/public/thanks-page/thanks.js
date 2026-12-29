// The "It's yours" page (option C, paid flow build). It opens in three ways:
// - ?session=<Checkout session ID>: Stripe's success_url. It asks our server (Bought) once.
// - ?in=1: the Join page after the mail sign-in. Nothing to ask.
// - ?in=1#k=<key>: the "myPod is yours" mail. Nothing to ask; the key never reaches a server. With no
//   key (OPEN_KEY off, or a lost # part) it is the page above.
// The query and the key leave the address bar at once. A problem goes to /join/?problem=1 ("That didn’t work", never a new Buy).
// It never asks Stripe or any other host.
import { apiBase, parseBeta } from "../beta-page/logic.js";
import { onPhone, openKey, openURL, sessionID, thanksKind, thanksState } from "./logic.js";
import { celebrate } from "./confetti.js";
import { launchLink } from "../launch-page/logic.js";

const api = apiBase(location.hostname);
const query = new URLSearchParams(location.search);
const session = sessionID(query.get("session"));
const signedIn = query.get("in") === "1";
let key = openKey(new URLSearchParams(location.hash.slice(1)).get("k"));
history.replaceState(null, "", location.pathname);
document.body.dataset.device = onPhone(navigator.userAgent, navigator.maxTouchPoints ?? 0) ? "phone" : "mac";

/** It's yours. "app": [Open myPod] (paid in myPod, the mail sign-in, the mail's key); "web": [Download myPod]. */
function ok(kind = "app") {
  for (const a of document.querySelectorAll("a[data-open]")) a.setAttribute("href", openURL(key));
  document.body.dataset.kind = kind;
  document.body.dataset.state = "ok";
  celebrate();
}

async function check() {
  let json = null;
  try {
    const r = await fetch(api + "/v1/bought", { method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ session }), referrerPolicy: "no-referrer", signal: AbortSignal.timeout(15000) });
    json = await r.json();
  } catch { /* no answer: the problem state */ }
  if (thanksState(json) !== "ok") return location.replace("/join/?problem=1");
  key = openKey(json.key) ?? key;
  ok(thanksKind(json));
}

/** "Download myPod": the server writes the newest build; if it could not, ask for it here. A buyer needs no beta seat. */
async function fillDownload() {
  const a = document.querySelector("a[data-dl]");
  if (!a) return;
  if (a.getAttribute("href") !== "#") return;
  let url = null;
  try {
    const r = await fetch(api + "/v1/beta", { referrerPolicy: "no-referrer", signal: AbortSignal.timeout(5000) });
    const json = await r.json();
    url = launchLink(json) ?? parseBeta(json)?.url ?? null;
  } catch { /* the beta page has the download */ }
  a.setAttribute("href", url ?? "/beta");
}

fillDownload();
if (session) check();
else if (signedIn || key) ok();
else location.replace("/join/?problem=1");
