// The step that makes a Mac active on an account: the Confirm press (src/activation.ts) and, since
// paid flow PR 1, a paid Buy from the app (bindClaim). One transaction (D1 batch) for both.

type Limits = Pick<Env, "MACS" | "PAID_MACS" | "CAP" | "STOP_SEATS" | "SWAPS" | "SWAP_DAYS">;

/**
 * Paid flow PR 3: the number of free beta seats that new accounts may take. STOP_SEATS "1" (Jason
 * turns it on at launch) makes it 0: no new seat, so a new free sign-up is "full". Accounts that
 * hold a seat keep it, and their Macs keep working (they never need a free slot). Paid accounts
 * never take a seat. Any other value: CAP, as before.
 */
export const seatsStopped = (env: Pick<Env, "STOP_SEATS">) => env.STOP_SEATS === "1";
export const seatCap = (env: Pick<Env, "CAP" | "STOP_SEATS">) => seatsStopped(env) ? 0 : Number(env.CAP);
const day = 24 * 60 * 60_000;
/** A claim older than this never binds, and the hourly run deletes it. */
export const claimLife = 3 * day;

/**
 * The statements that make the Mac `hash` active on account `id`. The Mac becomes active only while
 * it is still on this account (Confirm) or the guard holds (Buy), is already active or fits the Mac
 * limit, and the account is active, paid, or gets a cap slot.
 * CLA-133: a Mac over the limit first turns off the account's least used active Mac, at most SWAPS
 * times in SWAP_DAYS days. A paid account has no swap limit (Jason 17:02 JST 12-07): its 4th Mac always
 * replaces the least used one, so it never gets the "macs" answer. The swap row is written only when the Mac is not yet active on the account
 * and the account already has its limit of active Macs (so it is active and the cap does not change).
 * Then the Mac fits, and the activation (statement 4, index 3) passes too.
 * `move` (Buy): the Mac may be on another account or have no row yet. It moves to this account only
 * in the activation statement, so a refused bind never takes a Mac off its old account.
 * Statement 5 (index 4) sets the account active. The caller adds its own statements after these.
 */
export function activation(db: D1Database, env: Limits, o: { hash: string; id: string; now: number; swap: string;
  move?: { guard: string; args: unknown[] }; check?: { guard: string; args: unknown[] } }): D1PreparedStatement[] {
  const { hash, id, now, swap } = o;
  // `check` (Confirm): a condition that must still hold in the transaction, as the guard of a Buy.
  const extra = o.move ?? o.check;
  const guard = extra ? ` AND ${extra.guard}` : "";
  const guardArgs = extra?.args ?? [];
  const activeMacs = "(SELECT COUNT(*) FROM macs WHERE account_id = ? AND state = 'active')";
  // The account's Mac limit, read in the transaction: MACS, or the larger of MACS and PAID_MACS when paid.
  const limit = "(SELECT CASE WHEN paid_at IS NULL THEN ? ELSE max(?, ?) END FROM accounts WHERE id = ?)";
  const limits = [Number(env.MACS), Number(env.MACS), Number(env.PAID_MACS), id];
  const isActive = "EXISTS (SELECT 1 FROM macs WHERE device_hash = ? AND account_id = ? AND state = 'active')";
  const waits = o.move ? `NOT ${isActive}` : "EXISTS (SELECT 1 FROM macs WHERE device_hash = ? AND account_id = ? AND state != 'active')";
  const oldest = `SELECT device_hash FROM macs WHERE account_id = ? AND state = 'active' AND device_hash != ?
         ORDER BY COALESCE(last_seen_at, created_at), device_hash LIMIT 1`;
  // The account is active, or paid, or a cap slot is free.
  const room = `((SELECT state FROM accounts WHERE id = ?) = 'active' OR (SELECT paid_at FROM accounts WHERE id = ?) IS NOT NULL
         OR (SELECT COUNT(*) FROM accounts WHERE seat = 1) < ?)`;
  const fits = `(${isActive} OR ${activeMacs} < ${limit})`;
  const fitsArgs = [hash, id, id, ...limits];
  const roomArgs = [id, id, seatCap(env)];
  return [
    db.prepare(
      `INSERT INTO swaps (id, account_id, at) SELECT ?, ?, ?
       WHERE ${waits} AND ${activeMacs} >= ${limit}
       AND ((SELECT paid_at FROM accounts WHERE id = ?) IS NOT NULL OR (SELECT COUNT(*) FROM swaps WHERE account_id = ? AND at > ?) < ?)
       AND (SELECT state FROM accounts WHERE id = ?) = 'active'${guard}`,
    ).bind(swap, id, now, hash, id, id, ...limits, id, id, now - Number(env.SWAP_DAYS) * day, Number(env.SWAPS), id, ...guardArgs),
    // The turned-off Mac's unused links are used up, so they stay dead if it joins again.
    db.prepare(`UPDATE mails SET used_at = ? WHERE used_at IS NULL AND EXISTS (SELECT 1 FROM swaps WHERE id = ?) AND device_hash = (${oldest})`)
      .bind(now, swap, id, hash),
    // The turned-off Mac has no account, so /v1/status answers "locked".
    db.prepare(
      `UPDATE macs SET state = 'waiting', account_id = NULL, mail_state = 'none', activated_at = NULL
       WHERE EXISTS (SELECT 1 FROM swaps WHERE id = ?) AND device_hash = (${oldest})`,
    ).bind(swap, id, hash),
    o.move
      // Buy: the Mac's row is made or moved here. A Mac already active on this account keeps its date.
      ? db.prepare(
        `INSERT INTO macs (device_hash, account_id, state, mail_state, created_at, last_seen_at, activated_at)
         SELECT ?, ?, 'active', 'none', ?, ?, ? WHERE ${fits} AND ${room}${guard}
         ON CONFLICT (device_hash) DO UPDATE SET mail_state = CASE WHEN macs.account_id = excluded.account_id THEN macs.mail_state ELSE 'none' END,
           activated_at = CASE WHEN macs.state = 'active' AND macs.account_id = excluded.account_id AND macs.activated_at IS NOT NULL
             THEN macs.activated_at ELSE excluded.activated_at END,
           account_id = excluded.account_id, state = 'active', last_seen_at = excluded.last_seen_at`,
      ).bind(hash, id, now, now, now, ...fitsArgs, ...roomArgs, ...guardArgs)
      : db.prepare(
        `UPDATE macs SET state = 'active', last_seen_at = ?, activated_at = CASE WHEN state = 'active' AND activated_at IS NOT NULL THEN activated_at ELSE ? END
         WHERE device_hash = ? AND account_id = ? AND ${fits} AND ${room}${guard}`,
      ).bind(now, now, hash, id, ...fitsArgs, ...roomArgs, ...guardArgs),
    // A new account takes a seat only when it is not paid. An account that has a seat keeps it.
    db.prepare(`UPDATE accounts SET state = 'active', seat = CASE WHEN state = 'active' OR paid_at IS NOT NULL THEN seat ELSE 1 END,
      confirmed_at = COALESCE(confirmed_at, ?) WHERE id = ? AND ${isActive}`)
      .bind(now, id, hash, id),
  ];
}

/**
 * Paid flow PR 1: after a paid step (the webhook or the "thank you" page), the Mac that asked for this
 * payment page from the app becomes active on the paid account. Once only: every statement needs the
 * claim unused, and the last one uses it in the same transaction. It binds only while the payment is
 * "paid" and the claim is younger than 3 days. A Mac on another account (a beta tester who pays with
 * another email) moves to the paid account; that account keeps its seat.
 * Answers the claim's result, or null when there was nothing to bind (no claim, used, old, not paid).
 */
export async function bindClaim(db: D1Database, env: Limits, session: string, now: number, newID: () => string):
  Promise<"bound" | "macs" | "off" | null> {
  const usable = `EXISTS (SELECT 1 FROM claims JOIN payments ON payments.session_id = claims.session_id
    WHERE claims.session_id = ? AND claims.used_at IS NULL AND claims.at > ? AND payments.state = 'paid')`;
  const row = await db.prepare(
    `SELECT claims.device_hash AS hash, payments.account_id AS id FROM claims JOIN payments ON payments.session_id = claims.session_id
     WHERE claims.session_id = ? AND claims.used_at IS NULL AND claims.at > ? AND payments.state = 'paid'`,
  ).bind(session, now - claimLife).first<{ hash: string; id: string }>();
  if (!row) return null;
  const { hash, id } = row;
  const isActive = "EXISTS (SELECT 1 FROM macs WHERE device_hash = ? AND account_id = ? AND state = 'active')";
  // Neither the paid account nor the Mac's current account is turned off: a Mac on an account that
  // is off never leaves it through a Buy (Confirm keeps such a Mac too).
  const off = `((SELECT off FROM accounts WHERE id = ?) != 0
    OR COALESCE((SELECT accounts.off FROM macs JOIN accounts ON accounts.id = macs.account_id WHERE macs.device_hash = ?), 0) != 0)`;
  const guard = `${usable} AND NOT ${off}`;
  const statements = activation(db, env, { hash, id, now, swap: newID(), move: { guard, args: [session, now - claimLife, id, hash] } });
  const [, , , step] = await db.batch([
    ...statements,
    // The Mac's unused links to another account die: it is on the paid account now.
    db.prepare(`UPDATE mails SET used_at = ? WHERE used_at IS NULL AND device_hash = ? AND account_id != ? AND ${isActive}`)
      .bind(now, hash, id, hash, id),
    db.prepare(
      `UPDATE claims SET used_at = ?, result = CASE WHEN ${isActive} THEN 'bound' WHEN ${off} THEN 'off' ELSE 'macs' END
       WHERE session_id = ? AND used_at IS NULL AND at > ? AND ${usable}`,
    ).bind(now, hash, id, id, hash, session, now - claimLife, session, now - claimLife),
  ]);
  if (step.meta.changes) return "bound";
  const claim = await db.prepare("SELECT result FROM claims WHERE session_id = ? AND used_at = ?").bind(session, now)
    .first<{ result: "bound" | "macs" | "off" }>();
  return claim?.result ?? null;
}

/** The hourly run: claims older than 3 days go. Never throws. */
export const dropOldClaims = (db: D1Database, now: number) =>
  db.prepare("DELETE FROM claims WHERE at < ?").bind(now - claimLife).run().catch(() => null);
