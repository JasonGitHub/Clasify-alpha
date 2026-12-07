// CLA-175: the launch page's wiring rules, shared by the Worker (src/launch.ts) and wire.js, so the
// server fill and the page cannot differ. The design (public/launch/index.html) never holds them.
import { linkKey } from "../beta-page/logic.js";

/** The links that download the current build ("Try it first", in the hero, the nav and the price section). */
export const downloadSelector = 'a[href="#download"]';

/** The Install step only the beta build has (its email sign-up). Gone when the page gives the launch build. */
export const betaStepSelector = "[data-beta-step]";

/** The same links after their href changed: the server and `fillDownloads` mark them. */
export const downloadMark = "a[data-download]";

/** Where "Try it first" goes when the build is unknown or the beta is full: the beta page. */
export const betaPage = "/beta";

/**
 * The beta page with this visit's short-link key (Codex, #623): a "Try free" that falls back to
 * /beta keeps the source, as the short link did before it came to the launch page.
 * @param {string | null} from
 */
export function betaWithFrom(from) {
  const key = linkKey(from);
  return key ? `${betaPage}?from=${encodeURIComponent(key)}` : betaPage;
}

/** True for a way to the beta page (with or without ?from=): not a download, so not counted. @param {string} href */
export function toBetaPage(href) {
  return href === betaPage || href.startsWith(betaPage + "?");
}

/**
 * Where "Try it first" goes, from the beta answer (logic.js parseBeta): the current build's DMG
 * while the beta has room, else the beta page (it has the waitlist). Null: no answer yet.
 * @param {import("../beta-page/logic.js").Beta | null | undefined} beta
 * @returns {string | null}
 */
export function downloadHref(beta) {
  if (beta === undefined) return null;
  return beta && beta.url && !beta.full ? beta.url : betaPage;
}

/**
 * The launch build's DMG from a /v1/beta answer (its `launch` field, there only with LAUNCH_FEED "1"),
 * or null: then the beta rules apply. The same check as src/launchfeed.ts launchDMG.
 * @param {unknown} json
 * @returns {string | null}
 */
export function launchLink(json) {
  const value = json && typeof json === "object" ? /** @type {Record<string, unknown>} */ (json).launch : null;
  if (typeof value !== "string") return null;
  let u;
  try { u = new URL(value); } catch { return null; }
  if (u.protocol !== "https:" || u.hostname !== "dl.getmypod.app" || u.username || u.password || u.port || u.search || u.hash) return null;
  return /^\/launch\/[A-Za-z0-9._-]+\.dmg$/.test(u.pathname) ? u.href : null;
}

/** The Buy links: "Buy myPod" in the hero (Jason 01:22 JST 12-08) and in the price section. Both open Stripe. */
export const buySelector = 'a[href="#checkout"]';

/** Stripe's hosted payment page. Buy's answer goes nowhere else. */
export const checkoutPrefix = "https://checkout.stripe.com/";

/**
 * What a Buy answer means: the payment page's address, or why there is none. "sales": sales are
 * stopped (or Stripe failed); "busy": too many presses from this network; "other": no answer.
 * @param {number | null} status
 * @param {unknown} json
 * @returns {{ url: string } | { error: "sales" | "busy" | "other" }}
 */
export function buyResult(status, json) {
  const body = /** @type {Record<string, unknown> | null} */ (json && typeof json === "object" ? json : null);
  if (status === 200 && typeof body?.url === "string" && body.url.startsWith(checkoutPrefix)) return { url: body.url };
  if (body?.error === "sales" || body?.error === "busy") return { error: body.error };
  return { error: "other" };
}
