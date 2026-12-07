// CLA-193: short links (Jason OK 22:25 and 22:27 JST 11-25), to see per post how many people come:
// getmypod.app/r/<name> for any Reddit name, and getmypod.app/<word> for the fixed words
// (linkKey and linkWords in public/beta-page/logic.js). Counts per key only. There is no GET for
// the counts: Jason reads them from D1 through the CTO.
import { linkKey } from "../public/beta-page/logic.js";
import { emailKey, inviteMailLife } from "./invitelinks";
import { network } from "./vote";
import { pageEmail } from "./waitlist";

/** At most this many different keys get a count. Past it, new keys are not counted (no row flood). */
export const linkCap = 500;

/** One network makes at most this many new keys a day, so one script cannot fill `linkCap`. */
export const newLinksPerDay = 3;

/** The key of a short link path ("/hn" → "hn", "/r/IpodClassic" → "r/ipodclassic"), or null. */
export function linkOf(request: Request): string | null {
  const path = new URL(request.url).pathname;
  return path.length <= 24 ? linkKey(path.slice(1)) : null;
}

/** Where a short link goes: the launch page (Jason 01:29 JST 12-08; before, /beta). */
export const linkTarget = "/";

/**
 * Always to the fixed launch page, with the key only: no other part of the address goes along, so it
 * cannot send anyone anywhere else. A 302 with no-store. With the launch page off, "/" goes on to
 * /beta with the query, as before.
 */
export function linkRedirect(key: string): Response {
  return new Response(null, { status: 302, headers: { Location: `${linkTarget}?from=${encodeURIComponent(key)}`, "Cache-Control": "no-store" } });
}

/**
 * One count for `key` of `kind`, once a day per network (the invite_opens rule). "ok": counted.
 * "seen": this network already did it today. "full": an open of a new key past `linkCap` or past
 * this network's `newLinksPerDay`, or a Download for a key with no open counted. The page and the download never wait for this.
 */
async function countOnce(db: D1Database, kind: "open" | "download", key: string, ip: string, now: number,
  hash: (s: string) => Promise<string>, newSalt: () => string): Promise<"ok" | "seen" | "full"> {
  const day = new Date(now).toISOString().slice(0, 10);
  const old = new Date(now - 2 * 24 * 60 * 60_000).toISOString().slice(0, 10);
  await db.batch([
    db.prepare("DELETE FROM link_tries WHERE day < ?").bind(old),
    db.prepare("INSERT INTO vote_salts (day, salt) VALUES (?, ?) ON CONFLICT (day) DO NOTHING").bind(day, newSalt()),
  ]);
  const salt = (await db.prepare("SELECT salt FROM vote_salts WHERE day = ?").bind(day).first<{ salt: string }>())!.salt;
  const net = await hash(`${salt}:${network(ip)}`);
  // The try and the count in one batch. A try (and a row) only for a known key, or for an open of a
  // new key under the cap; the count goes up only when the try is new.
  const known = "EXISTS (SELECT 1 FROM link_opens WHERE link = ?2)";
  // A new key also needs room for this network today: its rows of today that made a new key (the
  // primary key starts with net_hash, so this reads only this network's rows).
  const room = `(SELECT COUNT(*) FROM link_opens) < ?5
    AND (SELECT COUNT(*) FROM link_tries WHERE net_hash = ?1 AND day = ?4 AND new = 1) < ?6`;
  const tryRow = kind === "open"
    ? db.prepare(`INSERT INTO link_tries (net_hash, link, kind, day, new) SELECT ?1, ?2, ?3, ?4, NOT ${known}
        WHERE ${known} OR (${room}) ON CONFLICT DO NOTHING`).bind(net, key, kind, day, linkCap, newLinksPerDay)
    : db.prepare(`INSERT INTO link_tries (net_hash, link, kind, day) SELECT ?1, ?2, ?3, ?4
        WHERE ${known} ON CONFLICT DO NOTHING`).bind(net, key, kind, day);
  const count = kind === "open"
    ? db.prepare("INSERT INTO link_opens (link, count) SELECT ?1, 1 WHERE changes() > 0 ON CONFLICT (link) DO UPDATE SET count = count + 1").bind(key)
    : db.prepare("INSERT INTO link_downloads (link, day, count) SELECT ?1, ?2, 1 WHERE changes() > 0 ON CONFLICT (link, day) DO UPDATE SET count = count + 1").bind(key, day);
  const [tried] = await db.batch([tryRow, count]);
  if (tried.meta.changes) return "ok";
  const opened = await db.prepare("SELECT 1 AS k FROM link_opens WHERE link = ?").bind(key).first();
  return opened ? "seen" : "full";
}

/** GET of a short link: one open for its key. */
export function countLinkOpen(db: D1Database, key: string, ip: string, now: number,
  hash: (s: string) => Promise<string>, newSalt: () => string): Promise<"ok" | "seen" | "full"> {
  return countOnce(db, "open", key, ip, now, hash, newSalt);
}

/** POST /v1/link-download { link }: a Download press after a short link. Not a valid key: "bad". */
export async function countLinkDownload(db: D1Database, body: Record<string, unknown>, ip: string, now: number,
  hash: (s: string) => Promise<string>, newSalt: () => string): Promise<"ok" | "seen" | "full" | "bad"> {
  const key = linkKey(body.link);
  return key ? countOnce(db, "download", key, ip, now, hash, newSalt) : "bad";
}

// CLA-208: the key goes on to the account (Jason's brief and OK, 11-30 21:41 JST). The key waits on
// the Mac's row (from the activate page) or next to the hashed email ("Email me the link"), and moves
// to `accounts.link` only at confirm, so only the owner of the email makes it stick. First key wins,
// never overwritten. Only a key that someone opened (a row in `link_opens`): this path never makes a
// key. Every function here never throws, and no answer of the activation routes changes.

/** A key sent by a page (`from`), or null: a string of at most 24 characters that `linkKey` takes. */
export function linkFrom(value: unknown): string | null {
  return typeof value === "string" && value.length <= 24 ? linkKey(value) : null;
}

/** GET /beta?from=<key> opened directly: one open, as a short link. After a /r/ redirect the same
 * network already has today's row, so it is not counted twice (`countOnce`). */
export function countDirectOpen(db: D1Database, url: string, ip: string, now: number,
  hash: (s: string) => Promise<string>, newSalt: () => string): Promise<"ok" | "seen" | "full"> | null {
  const key = linkFrom(new URL(url).searchParams.get("from"));
  return key ? countLinkOpen(db, key, ip, now, hash, newSalt) : null;
}

/** POST /v1/start from the activate page with `from`: the key waits on this Mac, if it has none. */
export async function keepMacLink(db: D1Database, body: Record<string, unknown>, device: string): Promise<void> {
  const key = linkFrom(body.from);
  if (!key) return;
  await (async () => {
    await db.prepare("UPDATE macs SET link = ?1 WHERE device_hash = ?2 AND link IS NULL AND EXISTS (SELECT 1 FROM link_opens WHERE link = ?1)")
      .bind(key, device).run();
  })().catch(() => null);
}

/** "Email me the link" with `from`, after the mail: the key waits 30 days for this email (the
 * invite_mails rule; an expired row is replaced). No secret, no row. */
export async function keepLinkMail(db: D1Database, body: Record<string, unknown>, secret: string | undefined, now: number): Promise<void> {
  const email = pageEmail(body.email);
  const key = linkFrom(body.from);
  if (!secret || !email || !key) return;
  await (async () => {
    await db.prepare(
      `INSERT INTO link_mails (email_hash, link, at) SELECT ?1, ?2, ?3 WHERE EXISTS (SELECT 1 FROM link_opens WHERE link = ?2)
       ON CONFLICT (email_hash) DO UPDATE SET link = excluded.link, at = excluded.at WHERE link_mails.at <= ?3 - ?4`,
    ).bind(await emailKey(email, secret), key, now, inviteMailLife).run();
  })().catch(() => null);
}

/**
 * At confirm: the account gets the Mac's key, else the key kept for its email (younger than 30
 * days), only when it has none. Then both waiting places are cleared.
 */
export async function claimLink(db: D1Database, email: string, account: string, device: string, secret: string | undefined, now: number): Promise<void> {
  await (async () => {
    const fromMac = "SELECT link FROM macs WHERE device_hash = ?2";
    const steps = [
      db.prepare(`UPDATE accounts SET link = (${fromMac}) WHERE id = ?1 AND link IS NULL AND (${fromMac}) IS NOT NULL`).bind(account, device),
      db.prepare("UPDATE macs SET link = NULL WHERE device_hash = ?").bind(device),
    ];
    if (secret) {
      const key = await emailKey(email, secret);
      const kept = "SELECT link FROM link_mails WHERE email_hash = ?2 AND at > ?3";
      steps.splice(1, 0,
        db.prepare(`UPDATE accounts SET link = (${kept}) WHERE id = ?1 AND link IS NULL AND EXISTS (${kept})`).bind(account, key, now - inviteMailLife));
      steps.push(db.prepare("DELETE FROM link_mails WHERE email_hash = ?").bind(key));
    }
    await db.batch(steps);
  })().catch(() => null);
}

/** The hourly cron: rows older than 30 days go. */
export async function dropOldLinkMails(db: D1Database, now: number): Promise<void> {
  await (async () => {
    await db.prepare("DELETE FROM link_mails WHERE at <= ?").bind(now - inviteMailLife).run();
  })().catch(() => null);
}
