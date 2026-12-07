// Card BX (328-333, 349 two Macs, 350 expired page code): what the page shows for each server answer.
// Pure functions, so the server tests check them. page.js draws them.

/** @typedef {"buy" | "email" | "sent" | "confirm" | "done" | "full" | "linkExpired" | "pageExpired" | "busy" | "off" | "macs" | "error"} Kind */
/** @typedef {{ kind: Kind, icon: string, title: string, lines: string[][], email?: string }} Screen */

// Each line is a list of parts; the part "@" is the address, in bold.
/** @type {Record<Kind, Omit<Screen, "kind" | "email">>} */
const screens = {
  buy: { icon: "", title: "Join myPod", lines: [] },  // Join only (joinScreens)
  email: { icon: "", title: "Join the myPod beta", lines: [["Type your email. We’ll send you a link."], ["Click it, and myPod opens up."]] },
  sent: { icon: "mail", title: "Check your mail", lines: [["We sent a link to ", "@", "."], ["Click it to finish. It works for 1 hour."]] },
  confirm: { icon: "", title: "One more click", lines: [["Confirm ", "@"], ["to start the myPod beta."]] },
  done: { icon: "check", title: "You’re in", lines: [["Go back to myPod."], ["It’s ready for you. You can close this tab."]] },
  full: { icon: "people", title: "The beta is full", lines: [["Thanks! We saved ", "@", "."], ["We’ll write to you when a spot opens."]] },
  linkExpired: { icon: "clock", title: "This link has expired", lines: [["No problem. Open myPod and"], ["choose “Send again”."]] },
  pageExpired: { icon: "clock", title: "This page has expired", lines: [["No problem. Open myPod and"], ["choose “Open browser again”."]] },
  busy: { icon: "clock", title: "Mail is busy", lines: [["Many people are joining."], ["Please try again later."]] },
  off: { icon: "power", title: "Activation is off", lines: [["Write to us at"], ["feedback@getmypod.app"]] },
  macs: { icon: "macs", title: "Two Macs already", lines: [["This email already runs myPod on two Macs."], ["Write to us at feedback@getmypod.app"]] },
  error: { icon: "cross", title: "That didn’t work", lines: [["No problem, it happens."]] },
};

// Join myPod (the launch build, /join/): its own words (words-v1.md, Join page v2, Jason "ok" 22:02 JST 12-07).
// The first state is Buy (straight to Stripe); "Already bought it? Sign in" opens the email step.
// Every problem there is the one "That didn't work" state; "done" goes on to the ticket page (page.js).
/** @type {Partial<Record<Kind, Omit<Screen, "kind" | "email">>>} */
const joinScreens = {
  buy: { icon: "", title: "Join myPod", lines: [["Keep the music going."], ["No ads, no feed, only music."]] },
  email: { icon: "", title: "Sign in", lines: [["Type the email you paid with."]] },
  sent: { icon: "mail", title: "Check your mail", lines: [["We sent a link to ", "@", "."], ["Click it to sign in. It works for 1 hour."]] },
  confirm: { icon: "", title: "Almost there", lines: [["Sign in as ", "@"], ["to use myPod on your Mac."]] },
  error: { icon: "cross", title: "That didn’t work", lines: [["No problem, it happens."], ["Go back to myPod and try again."]] },
};
const joinKinds = new Set(["buy", "email", "sent", "confirm", "done"]);

/**
 * Join myPod: the first state. The mail link (?c=) is the confirm step; `problem=1` (the ticket
 * page could not check a payment) is the one problem state, never a new Buy; `signin=1` (the app's
 * Settings > Sign in) and Stripe's back link after an email was typed open the Sign in step;
 * anything else opens Buy, with or without the app's page code.
 * @param {{ token?: string, code?: string }} start what opened() found @param {string} search
 * @param {string | null} [keptEmail] the email this tab typed before it went to Stripe
 * @returns {"peek" | "error" | "email" | "buy"}
 */
export function joinFirst(start, search, keptEmail = null) {
  if (start.token) return "peek";
  const query = new URLSearchParams(search);
  if (query.get("problem") === "1") return "error";
  if (query.get("signin") === "1") return "email";
  return start.code && query.get("back") === "1" && keptEmail ? "email" : "buy";
}

/**
 * The answer to the Join page's Buy (POST /v1/buy): Stripe's page, or the screen to show.
 * @param {Record<string, unknown> | null} answer @returns {{ url: string } | Screen}
 */
export function fromBuy(answer) {
  const url = stripeURL(answer);
  if (url) return { url };
  return screen(answer?.state === "active" ? "done" : "error", "", true);
}

/** @param {Kind} kind @param {string} [email] @param {boolean} [join] the /join/ page @returns {Screen} */
export function screen(kind, email = "", join = false) {
  const k = join && !joinKinds.has(kind) ? "error" : kind;
  return { kind: k, ...((join && joinScreens[k]) || screens[k]), email: k === "error" ? "" : email };
}

/** Join myPod: the Stripe page address from POST /v1/start, or null. Only Stripe's own pages. @param {unknown} answer */
export function stripeURL(answer) {
  const url = answer && typeof answer === "object" ? /** @type {Record<string, unknown>} */ (answer).url : null;
  return typeof url === "string" && url.startsWith("https://checkout.stripe.com/") ? url : null;
}

/**
 * The answer to POST /v1/start. null: no connection.
 * @param {Record<string, unknown> | null} answer @param {string} email @param {boolean} [join]
 */
export function fromStart(answer, email, join = false) {
  const address = typeof answer?.email === "string" ? answer.email : email;
  if (answer?.error === "code") return screen("pageExpired", "", join);
  if (answer?.error === "email") return screen("email", "", join);
  const kinds = /** @type {Record<string, Kind>} */ ({ waiting: "sent", active: "done", full: "full", busy: "busy", off: "off" });
  return screen(kinds[String(answer?.state)] ?? "error", address, join);
}

/** The answer to POST /v1/peek. @param {Record<string, unknown> | null} answer @param {boolean} [join] */
export function fromPeek(answer, join = false) {
  if (typeof answer?.email === "string") return screen("confirm", answer.email, join);
  return screen(answer?.result === "expired" ? "linkExpired" : "error", "", join);
}

/** The answer to POST /v1/confirm. @param {Record<string, unknown> | null} answer @param {string} email @param {boolean} [join] */
export function fromConfirm(answer, email, join = false) {
  const kinds = /** @type {Record<string, Kind>} */ ({ ok: "done", expired: "linkExpired", full: "full", macs: "macs", off: "off" });
  return screen(kinds[String(answer?.result)] ?? "error", email, join);
}

/**
 * What the page opened with: ?d=CODE from the app, ?c=TOKEN from the mail, ?back=1 from Stripe's back
 * link on /join/ (the page code is then the one this tab kept before it went to Stripe).
 * @param {string} search @param {string | null} [kept] the code this tab kept
 */
export function opened(search, kept = null) {
  const query = new URLSearchParams(search);
  const ok = (/** @type {string | null} */ v) => (v && /^[A-Za-z0-9_-]{20,128}$/.test(v) ? v : null);
  const token = ok(query.get("c")), code = ok(query.get("d")) ?? (query.get("back") === "1" ? ok(kept) : null);
  return token ? { token } : code ? { code } : {};
}
