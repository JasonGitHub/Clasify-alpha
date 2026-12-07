// Paid flow build: the ticket page's rules, shared with the tests. The page (public/launch/thanks.html)
// is "It's yours" for every ending: paid in myPod, signed in from the mail link, a website buyer.

/** @typedef {"checking" | "ok" | "problem"} ThanksState */

/**
 * The state for the Bought answer: "paid" is ok; anything else (no answer, busy, not found) is the
 * one problem state. Checkout takes only instant payment types, so there is no "in progress".
 * @param {unknown} json
 * @returns {ThanksState}
 */
export function thanksState(json) {
  const result = json && typeof json === "object" ? /** @type {Record<string, unknown>} */ (json).result : null;
  return result === "paid" ? "ok" : "problem";
}

/**
 * The one step for a paid Bought answer: "app" ([Open myPod]) when the payment started in myPod
 * (`app: true`), else "web" ([Download myPod], "Already have it? Open myPod"): a website buyer.
 * @param {unknown} json
 * @returns {"app" | "web"}
 */
export function thanksKind(json) {
  return json && typeof json === "object" && /** @type {Record<string, unknown>} */ (json).app === true ? "app" : "web";
}

/** The "Open myPod" key from Bought's answer or from the mail link's #k=, or null. @param {unknown} value */
export function openKey(value) {
  return typeof value === "string" && /^[A-Za-z0-9_-]{43}$/.test(value) ? value : null;
}

/** The "Open myPod" button: the app's link, with the purchase's key when there is one. @param {string | null} key */
export function openURL(key) {
  return key ? `mypod://open?k=${key}` : "mypod://open";
}

/**
 * Phone view ("Open this on your Mac."): iPhone, iPad, Android. iPadOS says "Macintosh", so a
 * "Mac" with a touch screen counts as a tablet too.
 * @param {string} userAgent @param {number} touchPoints
 */
export function onPhone(userAgent, touchPoints) {
  return /iPhone|iPad|iPod|Android/i.test(userAgent) || (/Macintosh/.test(userAgent) && touchPoints > 1);
}

/**
 * The Checkout session ID from the page address (?session=...), or null. The server checks it again.
 * @param {string | null} value
 */
export function sessionID(value) {
  return value && /^cs_(test|live)_[A-Za-z0-9]{10,200}$/.test(value) ? value : null;
}
