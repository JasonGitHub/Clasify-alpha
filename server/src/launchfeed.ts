// Launch: the download of the launch page and the "thank you" page gives the launch build, from the
// feed app-dmg.yml writes on a launch publish (launch/latest.json: { build, date, file, url }).
// Behind LAUNCH_FEED: only "1" turns it on, "0" on live until Jason says launch. Off, or no good
// launch feed: the downloads stay as before (the newest beta). /beta and the beta feed never change.
import { downloadHost } from "./beta";

/** The launch feed that app-dmg.yml writes (only with launch = true and publish = true). */
export const launchFeedURL = `https://${downloadHost}/launch/latest.json`;

export const launchFeedOn = (env: Pick<Env, "LAUNCH_FEED">) => env.LAUNCH_FEED === "1";

/** How long an isolate keeps the answer: a burst of visitors costs one read per isolate. */
export const launchKeep = 60_000;
let kept: { at: number; url: string | null } | null = null;

/** Only an https link to exactly dl.getmypod.app/launch/<file>.dmg, with no user, password, port or query. */
export function launchDMG(value: unknown): string | null {
  if (typeof value !== "string") return null;
  let u: URL;
  try { u = new URL(value); } catch { return null; }
  if (u.protocol !== "https:" || u.hostname !== downloadHost || u.username || u.password || u.port || u.search || u.hash) return null;
  return /^\/launch\/[A-Za-z0-9._-]+\.dmg$/.test(u.pathname) ? u.href : null;
}

/**
 * The launch build's DMG link, or null (switch off, no feed, a bad feed). No answer from the feed
 * (an error, 5xx, the timeout, a body that broke off): the last good link stays, so a short outage
 * changes nothing. Callers at the same time share one read.
 */
export async function launchDownload(env: Pick<Env, "LAUNCH_FEED">, fetcher: typeof fetch, now: number): Promise<string | null> {
  if (!launchFeedOn(env)) return null;
  if (kept && now >= kept.at && now - kept.at < launchKeep) return kept.url;
  reading ??= readFeed(fetcher).then((url) => {
    kept = { at: now, url: url === "unknown" ? kept?.url ?? null : url };
    return kept.url;
  }).finally(() => { reading = null; });
  return reading;
}
let reading: Promise<string | null> | null = null;

/** The feed's link; null for no file or a bad file; "unknown" for no answer. */
async function readFeed(fetcher: typeof fetch): Promise<string | null | "unknown"> {
  const response = await fetcher(launchFeedURL, { signal: AbortSignal.timeout(3_000) }).catch(() => null);
  if (!response || response.status >= 500) return "unknown";
  if (!response.ok) return null;
  const text = await response.text().catch(() => null);
  if (text === null) return "unknown";  // the body broke off: no answer, not a bad file
  let feed: { build?: unknown; url?: unknown } | null;
  try { feed = JSON.parse(text); } catch { feed = null; }
  const build = feed?.build;
  return typeof build === "number" && Number.isSafeInteger(build) && build >= 1 ? launchDMG(feed?.url) : null;
}

/** For tests: the next call reads again. */
export function forgetLaunch() { kept = null; reading = null; }
/** For tests: keep this answer, so the pages make no outside fetch. */
export function keepLaunch(url: string | null, now = Date.now()) { kept = { at: now, url }; }
