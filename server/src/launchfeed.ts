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
 * (an error, 5xx, the timeout): the last good link stays, so a short outage changes nothing.
 */
export async function launchDownload(env: Pick<Env, "LAUNCH_FEED">, fetcher: typeof fetch, now: number): Promise<string | null> {
  if (!launchFeedOn(env)) return null;
  if (kept && now >= kept.at && now - kept.at < launchKeep) return kept.url;
  const response = await fetcher(launchFeedURL, { signal: AbortSignal.timeout(3_000) }).catch(() => null);
  let url: string | null;
  if (!response || response.status >= 500) url = kept?.url ?? null;
  else if (!response.ok) url = null;
  else {
    const feed = await response.json<{ build?: unknown; url?: unknown }>().catch(() => null);
    const build = feed?.build;
    url = typeof build === "number" && Number.isSafeInteger(build) && build >= 1 ? launchDMG(feed?.url) : null;
  }
  kept = { at: now, url };
  return url;
}

/** For tests: the next call reads again. */
export function forgetLaunch() { kept = null; }
/** For tests: keep this answer, so the pages make no outside fetch. */
export function keepLaunch(url: string | null, now = Date.now()) { kept = { at: now, url }; }
