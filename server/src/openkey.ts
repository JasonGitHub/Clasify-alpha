// Paid flow build: the "Open myPod" key (Jason's build OK 17:25 JST 12-07). One key per purchase,
// in the mypod://open?k= link of the "thank you" page and the "myPod is yours" mail. The app sends it
// with its device ID to POST /v1/key, and the Mac joins the purchase while the payment is paid, the
// account is not off, and the account has a free Mac (PAID_MACS). A key never replaces a Mac, and a
// Mac that is active already ignores it. Off unless OPEN_KEY is "1" and OPEN_KEY_SECRET is set.
import { activation } from "./macs";

type KeyEnv = Pick<Env, "OPEN_KEY" | "OPEN_KEY_SECRET">;
type Limits = Pick<Env, "MACS" | "PAID_MACS" | "CAP" | "STOP_SEATS" | "SWAPS" | "SWAP_DAYS">;

export const keyOn = (env: KeyEnv) => env.OPEN_KEY === "1" && !!env.OPEN_KEY_SECRET;
/** 32 bytes in base64url with no padding: 43 characters. */
export const keyPattern = /^[A-Za-z0-9_-]{43}$/;

async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** The key of one Checkout session: HMAC-SHA256(OPEN_KEY_SECRET, "open:" + session), base64url. */
export async function openKey(secret: string, session: string): Promise<string> {
  const k = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(`open:${session}`)));
  return btoa(String.fromCharCode(...mac)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/**
 * Stores the key's hash on the payment and answers the key. Null when the key is off. The same secret
 * gives the same key, so a second call changes nothing. After a new OPEN_KEY_SECRET, the hash follows
 * the key we give out now, and the old key stops.
 */
export async function storeKey(db: D1Database, env: KeyEnv, session: string): Promise<string | null> {
  if (!keyOn(env)) return null;
  const key = await openKey(env.OPEN_KEY_SECRET!, session);
  await db.prepare("UPDATE payments SET key_hash = ? WHERE session_id = ?").bind(await sha256(key), session).run();
  return key;
}

/**
 * The Mac `hash` joins the purchase of `key`, in one transaction (the Buy steps of src/macs.ts with
 * a guard). Nothing changes when the key is unknown, the payment is not paid (refund, dispute), the
 * account or the Mac's current account is off, the Mac is active already, or the account has no free
 * Mac. The guard holds in every statement, so the swap step never runs: a key never replaces a Mac.
 */
export async function useKey(db: D1Database, env: Limits, key: string, hash: string, now: number, newID: () => string): Promise<boolean> {
  const keyHash = await sha256(key);
  const row = await db.prepare(
    `SELECT payments.account_id AS id FROM payments JOIN accounts ON accounts.id = payments.account_id
     WHERE payments.key_hash = ? AND payments.state = 'paid' AND accounts.paid_at IS NOT NULL AND accounts.off = 0`,
  ).bind(keyHash).first<{ id: string }>();
  if (!row) return false;
  const { id } = row;
  const limit = Math.max(Number(env.MACS), Number(env.PAID_MACS));
  const guard = `EXISTS (SELECT 1 FROM payments JOIN accounts ON accounts.id = payments.account_id WHERE payments.key_hash = ?
      AND payments.state = 'paid' AND accounts.id = ? AND accounts.paid_at IS NOT NULL AND accounts.off = 0)
    AND NOT EXISTS (SELECT 1 FROM macs WHERE device_hash = ? AND state = 'active')
    AND COALESCE((SELECT accounts.off FROM macs JOIN accounts ON accounts.id = macs.account_id WHERE macs.device_hash = ?), 0) = 0
    AND (SELECT COUNT(*) FROM macs WHERE account_id = ? AND state = 'active') < ?`;
  const args = [keyHash, id, hash, hash, id, limit];
  const isActive = "EXISTS (SELECT 1 FROM macs WHERE device_hash = ? AND account_id = ? AND state = 'active')";
  const results = await db.batch([
    ...activation(db, env, { hash, id, now, swap: newID(), move: { guard, args } }),
    // The Mac's unused links to another account die: it is on the paid account now.
    db.prepare(`UPDATE mails SET used_at = ? WHERE used_at IS NULL AND device_hash = ? AND account_id != ? AND ${isActive}`)
      .bind(now, hash, id, hash, id),
  ]);
  return results[3].meta.changes > 0;
}
