import { beta, testBuild } from "./beta";
import { feedback } from "./feedback";
import { noReports, type Mailer, type ReportMailer } from "./mailer";
import { noPageMail, type PageMailer } from "./pagemail";
import { shares, vote } from "./vote";
import { claimLink, countLinkDownload, keepLinkMail, keepMacLink, linkFrom } from "./links";
import { link, waitlist } from "./waitlist";
import { claimInvite, keepInviteMail } from "./invitelinks";
import { sendPaidChange } from "./paidevents";
import { checkout, findSession, hourRoom, markPaid, salesOn } from "./stripe";
import { activation, bindClaim, claimLife, seatCap, seatsStopped } from "./macs";
import { keyOn, keyPattern, storeKey, useKey } from "./openkey";
import { network } from "./vote";
import { launchDownload, launchFeedOn } from "./launchfeed";
import { downloadPressed, siteVisit, type SiteDeps } from "./siteevents";
import { buyPressed, joinPageOpened, phPerson, stripeOpened } from "./joinevents";

// Activation (CLA-128): the app opens the page with a one-time code, the person types an
// email, clicks the link in the mail, and presses Confirm. This file writes nothing to the
// logs, so no email ever lands there.

export interface Deps {
  now: () => number;
  mailer: Mailer;
  /** The page's bot check (Turnstile): true only for a person. */
  human: (token: string) => Promise<boolean>;
  /** CLA-166: sends problem reports. None: every report is "busy". */
  reports?: ReportMailer;
  /** CLA-172: the beta page's mails. None: every mail is "busy". */
  pageMail?: PageMailer;
  /** CLA-172: reads the beta feed. Default: fetch. */
  fetcher?: typeof fetch;
  /** CLA-172: work after the answer (the Worker's waitUntil), such as the beta feed's refresh. */
  later?: (work: Promise<unknown>) => void;
}

const codeLife = 15 * 60_000;
const linkLife = 60 * 60_000;
const hour = 60 * 60_000;

type Account = { id: string; email: string; state: string; off: number; seat: number; paid_at: number | null };
type Mac = { device_hash: string; account_id: string | null; state: string; mails: number; mail_state: string; activated_at: number | null };

export async function handle(request: Request, env: Env, deps: Deps): Promise<Response> {
  const url = new URL(request.url);
  // The page's Origin (PAGE_ORIGIN, default getmypod.app). The Launch website owns the rest of that site.
  const page = env.PAGE_ORIGIN || "https://getmypod.app";
  const cors = request.headers.get("Origin") === page ? page : null;
  if (request.method === "OPTIONS" && cors) return reply(null, 204, cors);
  const route = `${request.method} ${url.pathname}`;
  const now = deps.now();
  const db = env.DB;
  const device = await deviceHash(request);
  // Any body that is not a JSON object (bad JSON, null, a number, a list) reads as {}.
  const json: unknown = request.method === "POST" ? await request.json().catch(() => ({})) : {};
  const body = (json !== null && typeof json === "object" && !Array.isArray(json) ? json : {}) as Record<string, unknown>;

  const mac = (hash: string) => db.prepare("SELECT * FROM macs WHERE device_hash = ?").bind(hash).first<Mac>();
  const account = (id: string) => db.prepare("SELECT * FROM accounts WHERE id = ?").bind(id).first<Account>();
  // CLA-175: only beta seats count toward CAP. A paid account signs in with no seat.
  const seatCount = async () =>
    (await db.prepare("SELECT COUNT(*) AS n FROM accounts WHERE seat = 1").first<{ n: number }>())?.n ?? 0;
  // The Mac limit: MACS for a seat, PAID_MACS for a paid account, the larger one when it has both.
  const macLimit = (a: Account) => a.paid_at === null ? Number(env.MACS) : Math.max(Number(env.MACS), Number(env.PAID_MACS));

  /** What the app shows for one Mac. */
  async function status(hash: string): Promise<Record<string, unknown>> {
    const m = await mac(hash);
    const a = m?.account_id ? await account(m.account_id) : null;
    if (!m || !a) return (await refused(hash)) ?? { state: "locked" };
    if (a.off) return { state: "off" };
    // CLA-141: About shows the email masked and the date. The full address never goes out here.
    // macs/limit: for the proposed change 362 ("1 of 2 Macs"); the app does not show them yet.
    if (m.state === "active") {
      const macs = (await db.prepare("SELECT COUNT(*) AS n FROM macs WHERE account_id = ? AND state = 'active'").bind(a.id).first<{ n: number }>())?.n ?? 0;
      return { state: "active", account: a.id, email: masked(a.email), ...(m.activated_at ? { since: m.activated_at } : {}), macs, limit: macLimit(a),
        paid: a.paid_at !== null };
    }
    if (a.state === "waitlist" && a.paid_at === null) return { state: "full" };  // a paid account is never "full"
    if (m.mail_state === "busy") return { state: "busy" };
    return m.mail_state === "sent" ? { state: "waiting", email: a.email, mail: m.mails } : (await refused(hash)) ?? { state: "locked" };
  }

  /**
   * Paid flow PR 1: this Mac paid from the app, but the paid account's Mac limit refused it. Only in
   * place of "locked", for 3 days (the claim's life). The email is masked.
   */
  async function refused(hash: string): Promise<Record<string, unknown> | null> {
    const c = await db.prepare(
      `SELECT accounts.email FROM claims JOIN payments ON payments.session_id = claims.session_id JOIN accounts ON accounts.id = payments.account_id
       WHERE claims.device_hash = ? AND claims.result = 'macs' AND claims.at > ? ORDER BY claims.used_at DESC LIMIT 1`,
    ).bind(hash, now - claimLife).first<{ email: string }>();
    return c ? { state: "macs", email: masked(c.email) } : null;
  }

  /** Puts the Mac on the account and sends a new link, unless the beta is full or the account off. */
  async function start(hash: string, email: string, path = "/activate/") {
    await db.prepare("INSERT INTO accounts (id, email, state, created_at) VALUES (?, ?, 'pending', ?) ON CONFLICT (email) DO NOTHING")
      .bind(token(), email, now).run();
    const a = (await db.prepare("SELECT * FROM accounts WHERE email = ?").bind(email).first<Account>())!;
    // An active Mac keeps its account, even when a Confirm lands while this runs.
    const moved = await db.prepare(
      "UPDATE macs SET mail_state = CASE WHEN account_id = ?1 THEN mail_state ELSE 'none' END, account_id = ?1 WHERE device_hash = ?2 AND state != 'active'",
    ).bind(a.id, hash).run();
    if (!moved.meta.changes) return status(hash);
    if (a.off) return { state: "off" };
    if (a.state !== "active" && a.paid_at === null && (await seatCount()) >= seatCap(env)) {
      // Never over an account that a Confirm has just made active.
      const waits = await db.prepare("UPDATE accounts SET state = 'waitlist' WHERE id = ? AND state != 'active'").bind(a.id).run();
      if (waits.meta.changes) return { state: "full" };
    }
    // The guard: per address and per device, MAIL_HOUR an hour and MAIL_DAY_EACH a day. The
    // mail row is written first, in one statement with the counts, so sends at once cannot pass.
    const link = token();
    const linkHash = await sha256(link);
    const within = (column: string) =>
      `(SELECT COUNT(*) FROM mails WHERE ${column} = ? AND sent_at > ?) < ? AND (SELECT COUNT(*) FROM mails WHERE ${column} = ? AND sent_at > ?) < ?`;
    const perHour = Number(env.MAIL_HOUR), perDay = Number(env.MAIL_DAY_EACH);
    const room = await db.prepare(
      `INSERT INTO mails (token_hash, device_hash, account_id, sent_at, expires_at) SELECT ?, ?, ?, ?, ?
       WHERE ${within("account_id")} AND ${within("device_hash")}`,
    ).bind(linkHash, hash, a.id, now, now + linkLife,
      a.id, now - hour, perHour, a.id, now - 24 * hour, perDay,
      hash, now - hour, perHour, hash, now - 24 * hour, perDay).run();
    if (!room.meta.changes) {
      // Over a limit. A mail still out to this account stays "sent"; with none, the app sees busy.
      await db.prepare("UPDATE macs SET mail_state = 'busy' WHERE device_hash = ? AND account_id = ? AND state != 'active' AND mail_state != 'sent'")
        .bind(hash, a.id).run();
      return { state: "busy" };
    }
    if ((await deps.mailer.send(email, `${page}${path}?c=${link}`, path === "/join/")) === "busy") {
      await db.batch([
        db.prepare("DELETE FROM mails WHERE token_hash = ?").bind(linkHash),
        db.prepare("UPDATE macs SET mail_state = 'busy' WHERE device_hash = ? AND account_id = ? AND state != 'active'").bind(hash, a.id),
      ]);
      return { state: "busy" };
    }
    await db.batch([
      db.prepare("UPDATE accounts SET state = 'pending' WHERE id = ? AND state = 'waitlist'").bind(a.id),
      db.prepare("UPDATE macs SET mails = mails + 1, mail_state = 'sent' WHERE device_hash = ? AND account_id = ?").bind(hash, a.id),
    ]);
    return status(hash);
  }

  /**
   * Join myPod (the launch build). The limits come first and are the same for every email. Then:
   * an account that is off gets "off"; a paid account, or one that holds an active tester seat, gets
   * the mail link and Confirm as today; any other email gets a Stripe page with that email locked, and
   * the Mac's claim (#596), so paying unlocks this Mac. Join never gives a seat. Jason accepts that
   * the two answers tell a known email from a new one (02:00 JST 12-07).
   */
  async function join(hash: string, email: string): Promise<{ body: Record<string, unknown>; status: number }> {
    const net = await sha256(`join:${network(request.headers.get("CF-Connecting-IP") ?? "")}:${env.TURNSTILE_SECRET ?? ""}`);
    const perHour = Number(env.JOIN_HOUR);
    if (!(await hourRoom(db, net, now, perHour)) || !(await hourRoom(db, await sha256(`join-mac:${hash}`), now, perHour))) {
      return { body: { state: "busy" }, status: 200 };
    }
    if ((await mac(hash))?.state === "active") return { body: await status(hash), status: 200 };
    const a = await db.prepare("SELECT * FROM accounts WHERE email = ?").bind(email).first<Account>();
    if (a?.off) return { body: { state: "off" }, status: 200 };
    if (a && (a.paid_at !== null || (a.seat === 1 && a.state === "active"))) return { body: await start(hash, email, "/join/"), status: 200 };
    if (!salesOn(env)) return { body: { error: "sales" }, status: 503 };
    // Stripe's back link opens /join/ again; the page keeps its code in this tab for that (never at Stripe).
    const pay = await checkout(env, deps.fetcher ?? fetch, now + hour, email, "/join/?back=1");
    if (!pay) return { body: { error: "sales" }, status: 503 };
    const stored = await db.prepare("INSERT INTO claims (session_id, device_hash, at) VALUES (?, ?, ?) ON CONFLICT DO NOTHING")
      .bind(pay.session, hash, now).run().then((r) => r.meta.changes > 0, () => false);
    if (!stored) return { body: { error: "sales" }, status: 503 };
    // The Mac leaves the email it typed before (as start() does), and its unused links die, so an
    // older link cannot activate it on that account now.
    await db.batch([
      db.prepare("UPDATE mails SET used_at = ? WHERE device_hash = ? AND used_at IS NULL").bind(now, hash),
      db.prepare("UPDATE macs SET account_id = NULL, mail_state = 'none' WHERE device_hash = ? AND state != 'active'").bind(hash),
    ]);
    return { body: { url: pay.url }, status: 200 };
  }

  // The website's PostHog events (src/siteevents.ts) run after the answer when the Worker gives
  // waitUntil, so a slow PostHog never slows a page. Without it (some tests) they run first.
  const siteDeps: SiteDeps = { now, hash: sha256, newSalt: token, fetcher: deps.fetcher ?? fetch };
  const after = async (work: Promise<unknown>) => { if (deps.later) deps.later(work); else await work; };

  switch (route) {
    case "GET /v1/beta": {  // the beta page (CLA-172): the count and the newest beta, cached 30 s
      const newest = await beta(db, Number(env.CAP), deps.fetcher ?? fetch, now, testBuild(env), deps.later, seatsStopped(env));
      // Launch (LAUNCH_FEED "1"): the launch build too, for the pages' own fill. Off: the answer as before.
      const launch = launchFeedOn(env) ? { launch: await launchDownload(env, deps.fetcher ?? fetch, now) } : {};
      const answer = reply({ ...newest, ...launch }, 200, cors, "max-age=30");
      answer.headers.set("Vary", "Origin");  // cacheable, so also without CORS
      return answer;
    }
    case "POST /v1/waitlist":  // the beta page's waitlist form (CLA-172)
      return reply({ result: await waitlist(db, body, now, Number(env.WAIT_DAY), deps.human, sha256, token) }, 200, cors);
    case "POST /v1/link": {  // the beta page's "Email me the link" (CLA-172)
      const result = await link(db, body, now, Number(env.LINK_DAY), deps.human, sha256, deps.pageMail ?? noPageMail);
      // After the mail: the invite id waits for this email to activate (src/invitelinks.ts).
      if (result === "ok") {
        await keepInviteMail(db, body, env.TURNSTILE_SECRET, now);
        await keepLinkMail(db, body, env.TURNSTILE_SECRET, now);  // CLA-208: the short-link key, the same way
      }
      return reply({ result }, 200, cors);
    }
    case "GET /v1/votes": {  // the beta page's ranking: shares in percent and the sole leader, never counts; cached 30 s
      const answer = reply(await shares(db), 200, cors, "max-age=30");
      answer.headers.set("Vary", "Origin");
      return answer;
    }
    case "POST /v1/vote":  // the beta page's "What next?" (CLA-172); the bot check (CLA-198), one a day per item per network
      return reply({ result: await vote(db, body, request.headers.get("CF-Connecting-IP") ?? "", now, sha256, token, deps.human) }, 200, cors);
    case "POST /v1/link-download":  // CLA-193: a Download press after a short link (pages from before /v1/download)
    case "POST /v1/download": {  // any Download press; no bot check, one D1 count a day per word per network
      const counted = linkFrom(body.link) ? await countLinkDownload(db, body, request.headers.get("CF-Connecting-IP") ?? "", now, sha256, token) : "bad";
      // PostHog `download_pressed`, after the answer: the link only when the D1 count took it.
      const link = counted === "ok" || counted === "seen" ? linkFrom(body.link)! : "direct";
      await after(downloadPressed(env, request, link, siteDeps));
      return reply({ result: url.pathname === "/v1/download" && counted === "bad" ? "direct" : counted }, 200, cors);
    }
    case "POST /v1/visit":  // PostHog `site_visit`, from the page script only (never the HTML GET), after the answer
      // CLA-214: the Join page sends its own event, `join_page_opened`, with its live page code.
      await after(body.page === "join" ? joinPageOpened(env, request, body, siteDeps) : siteVisit(env, request, body, siteDeps));
      return reply({ result: "ok" }, 200, cors);
    case "POST /v1/buy": {  // CLA-175: the launch page's Buy. Answers Stripe's payment page; Stripe gets no device ID.
      // Paid flow PR 1: the app's Buy sends its Device header. A header that is there but bad is refused.
      if (request.headers.has("Authorization") && !device) return reply({ error: "device" }, 401, cors);
      // CLA-214: PostHog `buy_pressed` for the website's Buy (no page code, no Device header), whatever the answer.
      if (!device && body.code === undefined) await after(buyPressed(env, request, body, siteDeps));
      if (!salesOn(env)) return reply({ error: "sales" }, 503, cors);  // the stop-sales switch: Stripe is not asked
      const buyNet = await sha256(`buy:${network(request.headers.get("CF-Connecting-IP") ?? "")}:${env.TURNSTILE_SECRET ?? ""}`);
      if (!(await hourRoom(db, buyNet, now, Number(env.BUY_HOUR)))) return reply({ error: "busy" }, 429, cors);
      // The Join page's Buy (paid flow, Join page v2): opened from the app with ?d=, it sends that page
      // code, which names the Mac. One statement uses the code and puts a new one in its place (as
      // /v1/start does), so the page can still Sign in or come back from Stripe. No bot check: the
      // same BUY_HOUR counts per network and per Mac as the app's Buy.
      let buyer = device;
      let next: string | undefined;
      if (!buyer && body.code !== undefined) {
        next = token();
        const owner = typeof body.code !== "string" ? null : await db.prepare(
          "UPDATE macs SET code_hash = ?, code_expires_at = ? WHERE code_hash = ? AND code_expires_at > ? RETURNING device_hash",
        ).bind(await sha256(next), now + codeLife, await sha256(body.code), now).first<{ device_hash: string }>();
        if (!owner) return reply({ error: "code" }, 400, cors);
        buyer = owner.device_hash;
      }
      const withCode = (answer: Record<string, unknown>) => (next ? { ...answer, code: next } : answer);
      if (buyer) {  // a Mac already active on a paid account has nothing to buy. Reads only: no Mac row is made.
        const m = await mac(buyer);
        const a = m?.state === "active" && m.account_id ? await account(m.account_id) : null;
        if (a && a.paid_at !== null && !a.off) return next ? reply(withCode({ state: "active" }), 200, cors) : reply({ error: "paid" }, 409, cors);
      }
      // The same count per Mac, so many networks cannot make one Mac's claims without end.
      if (buyer && !(await hourRoom(db, await sha256(`buy-mac:${buyer}`), now, Number(env.BUY_HOUR)))) return reply(withCode({ error: "busy" }), 429, cors);
      // The app's page ends after 1 hour, so a claim never waits on an open page for long. Stripe's
      // back link from the Join page opens it again with the code this tab kept.
      const page = await checkout(env, deps.fetcher ?? fetch, buyer ? now + hour : undefined, undefined, next ? "/join/?back=1" : "/");
      if (!page) return reply(withCode({ error: "sales" }), 503, cors);
      if (buyer) {
        // The claim is stored before the address goes out. Stripe only ever sees its own session ID.
        const stored = await db.prepare("INSERT INTO claims (session_id, device_hash, at) VALUES (?, ?, ?) ON CONFLICT DO NOTHING")
          .bind(page.session, buyer, now).run().then((r) => r.meta.changes > 0, () => false);
        if (!stored) return reply(withCode({ error: "sales" }), 503, cors);
      }
      if (next && buyer) {
        // As join() does: the Mac leaves the email it typed before, and its unused links die.
        await keepMacLink(db, body, buyer);
        await db.batch([
          db.prepare("UPDATE mails SET used_at = ? WHERE device_hash = ? AND used_at IS NULL").bind(now, buyer),
          db.prepare("UPDATE macs SET account_id = NULL, mail_state = 'none' WHERE device_hash = ? AND state != 'active'").bind(buyer),
        ]);
        await after(stripeOpened(env, request, "join_buy", body, buyer, siteDeps));  // CLA-214: one per Checkout session
      }
      return reply(withCode({ url: page.url }), 200, cors);
    }
    case "POST /v1/bought": {  // CLA-175: the "thank you" page. paid, pending or not found; nothing about the buyer.
      const net = await sha256(`bought:${network(request.headers.get("CF-Connecting-IP") ?? "")}:${env.TURNSTILE_SECRET ?? ""}`);
      if (!(await hourRoom(db, net, now, Number(env.BOUGHT_HOUR)))) return reply({ result: "busy" }, 429, cors);
      const found = await findSession(env, deps.fetcher ?? fetch, body.session);
      if (found.result !== "paid") return reply({ result: found.result }, 200, cors);
      const { change } = await markPaid(db, found.paid, now, token);
      if (change) await after(sendPaidChange(env, change, siteDeps));  // PostHog `paid` (src/paidevents.ts)
      await bindClaim(db, env, found.paid.session, now, token);  // paid flow PR 1: the Mac that bought from the app
      // A refund or dispute we already know of wins over Stripe's "paid" on the session.
      const stored = await db.prepare("SELECT state FROM payments WHERE session_id = ?").bind(found.paid.session).first<{ state: string }>();
      if (stored?.state !== "paid") return reply({ result: "not found" }, 200, cors);
      // `app`: the payment started in the app (Join myPod), so the page says "Go back to myPod".
      const fromApp = await db.prepare("SELECT 1 FROM claims WHERE session_id = ?").bind(found.paid.session).first();
      // The "Open myPod" key of this purchase, when the switch is on (src/openkey.ts).
      const key = await storeKey(db, env, found.paid.session);
      return reply({ result: "paid", ...(fromApp ? { app: true } : {}), ...(key ? { key } : {}) }, 200, cors);
    }
    case "POST /v1/feedback": {  // the app's Report a Problem (CLA-166)
      const answer = await feedback(db, device, body, now, deps.reports ?? noReports);
      return reply(answer.body, answer.status);
    }
    case "POST /v1/open": {  // the app, before it opens the page
      if (!device) return reply({ error: "device" }, 401);
      const code = token();
      // CLA-214: the app's analytics ID ("a", only while its analytics is on), replaced each time.
      await db.prepare(
        `INSERT INTO macs (device_hash, state, code_hash, code_expires_at, created_at, last_seen_at, ph_person) VALUES (?, 'waiting', ?, ?, ?, ?, ?)
         ON CONFLICT (device_hash) DO UPDATE SET code_hash = excluded.code_hash, code_expires_at = excluded.code_expires_at,
         last_seen_at = excluded.last_seen_at, ph_person = excluded.ph_person`,
      ).bind(device, await sha256(code), now + codeLife, now, now, phPerson(body.a)).run();
      return reply({ code });
    }
    case "POST /v1/key": {  // the app, after mypod://open?k=<key> (src/openkey.ts). The answer is the Mac's status.
      if (!keyOn(env)) return reply({ error: "off" }, 404);
      if (!device) return reply({ error: "device" }, 401);
      const perHour = Number(env.KEY_HOUR);
      const net = await sha256(`key:${network(request.headers.get("CF-Connecting-IP") ?? "")}:${env.TURNSTILE_SECRET ?? ""}`);
      if (!(await hourRoom(db, net, now, perHour)) || !(await hourRoom(db, await sha256(`key-mac:${device}`), now, perHour))) {
        return reply({ state: "busy" }, 429);
      }
      if (typeof body.k === "string" && keyPattern.test(body.k)) await useKey(db, env, body.k, device, now, token);
      return reply(await status(device));
    }
    case "POST /v1/signout": {  // the app's Settings > Sign out (paid flow build)
      // The Mac stops being active and keeps its account, so a later Join or key works as for any
      // Mac that is not active. Its unused links die. Safe to call twice. JOIN_HOUR per Mac.
      if (!device) return reply({ error: "device" }, 401);
      if (!(await hourRoom(db, await sha256(`signout:${device}`), now, Number(env.JOIN_HOUR)))) return reply({ state: "busy" }, 429);
      await db.batch([
        db.prepare("UPDATE mails SET used_at = ? WHERE device_hash = ? AND used_at IS NULL").bind(now, device),
        db.prepare("UPDATE macs SET state = 'waiting', mail_state = 'none', activated_at = NULL WHERE device_hash = ?").bind(device),
      ]);
      return reply(await status(device));
    }
    case "GET /v1/status":  // the app, at each start
      if (!device) return reply({ error: "device" }, 401);
      // CLA-133: when the Mac was last used, so a 3rd Mac replaces the least used one.
      await db.prepare("UPDATE macs SET last_seen_at = ? WHERE device_hash = ?").bind(now, device).run();
      return reply(await status(device));
    case "POST /v1/start": {  // the page with {code, email}, or the app's "Send again" with no email
      if (device) {
        const a = (await mac(device))?.account_id;
        const email = a ? (await account(a))?.email : undefined;
        return email ? reply(await start(device, email)) : reply({ error: "email" }, 400);
      }
      const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
      if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply({ error: "email" }, 400, cors);
      if (typeof body.turnstile !== "string" || !(await deps.human(body.turnstile))) return reply({ error: "bot" }, 400, cors);
      const code = typeof body.code === "string" ? await sha256(body.code) : "";
      // One statement uses the code and puts a new one in its place, so two pages with the same
      // code cannot both go on. The new code lets the page "Send again" or "Use another email".
      const next = token();
      const owner = await db.prepare(
        "UPDATE macs SET code_hash = ?, code_expires_at = ? WHERE code_hash = ? AND code_expires_at > ? RETURNING device_hash",
      ).bind(await sha256(next), now + codeLife, code, now).first<{ device_hash: string }>();
      if (!owner) return reply({ error: "code" }, 400, cors);
      // CLA-208: the short-link key waits on this Mac until confirm (src/links.ts). Never throws.
      await keepMacLink(db, body, owner.device_hash);
      if (body.join === true) {
        const joined = await join(owner.device_hash, email);
        // CLA-214: a new email went on to Stripe (one Checkout session): PostHog `stripe_opened`.
        if (typeof joined.body.url === "string") await after(stripeOpened(env, request, "join_email", body, owner.device_hash, siteDeps));
        return reply({ ...joined.body, code: next }, joined.status, cors);
      }
      return reply({ ...await start(owner.device_hash, email), code: next }, 200, cors);
    }
    case "POST /v1/peek": {  // the page, when it opens from the mail: whose link is it? It changes nothing.
      const hash = typeof body.token === "string" ? await sha256(body.token) : "";
      // One answer for a used, an old and an unknown link, so nobody can tell them apart.
      const live = await db.prepare(
        `SELECT accounts.email FROM mails JOIN macs ON macs.device_hash = mails.device_hash AND macs.account_id = mails.account_id
         JOIN accounts ON accounts.id = mails.account_id WHERE mails.token_hash = ? AND mails.used_at IS NULL AND mails.expires_at > ?`,
      ).bind(hash, now).first<{ email: string }>();
      return reply(live ? { email: live.email } : { result: "expired" }, 200, cors);
    }
    case "POST /v1/confirm": {  // the page, when the person presses Confirm
      const hash = typeof body.token === "string" ? await sha256(body.token) : "";
      const mail = await db.prepare("SELECT * FROM mails WHERE token_hash = ?").bind(hash).first<{ device_hash: string; account_id: string; expires_at: number; used_at: number | null }>();
      const m = mail ? await mac(mail.device_hash) : null;
      if (mail?.used_at && m?.state === "active") return reply({ result: "ok" }, 200, cors);  // a second press
      if (!mail || !m || mail.used_at || mail.expires_at <= now || m.account_id !== mail.account_id) return reply({ result: "expired" }, 200, cors);
      const a = await account(mail.account_id);
      if (!a || a.off) return reply({ result: "off" }, 200, cors);
      // One transaction (D1 batch), shared with the app's Buy (src/macs.ts). The account and the
      // link follow the Mac, so a refused press never keeps a slot.
      const isActive = "EXISTS (SELECT 1 FROM macs WHERE device_hash = ? AND account_id = ? AND state = 'active')";
      const [, , , step] = await db.batch([
        // The link must still be unused in the transaction: a Sign out at the same time kills it.
        ...activation(db, env, { hash: m.device_hash, id: a.id, now, swap: token(),
          check: { guard: "EXISTS (SELECT 1 FROM mails WHERE token_hash = ? AND used_at IS NULL)", args: [hash] } }),
        db.prepare(`UPDATE mails SET used_at = ? WHERE token_hash = ? AND ${isActive}`).bind(now, hash, m.device_hash, a.id),
      ]);
      if (!step.meta.changes) {
        if ((await mac(m.device_hash))?.account_id !== a.id) return reply({ result: "expired" }, 200, cors);  // "Use another email" came first
        // `paid`: the page names the limit ("Three Macs already" for a purchase, "Two" for a tester).
        if ((await account(a.id))?.state === "active") return reply({ result: "macs", paid: a.paid_at !== null }, 200, cors);
        await db.prepare("UPDATE accounts SET state = 'waitlist' WHERE id = ? AND state != 'active'").bind(a.id).run();
        return reply({ result: "full" }, 200, cors);
      }
      // The invite id from "Email me the link", if this email has one (src/invitelinks.ts).
      await claimInvite(db, a.email, a.id, env.TURNSTILE_SECRET, now);
      // CLA-208: the short-link key from this Mac or from "Email me the link" (src/links.ts).
      await claimLink(db, a.email, a.id, m.device_hash, env.TURNSTILE_SECRET, now);
      return reply({ result: "ok" }, 200, cors);
    }
  }
  return reply({ error: "not found" }, 404);
}

/** "s***@example.com": the first character (a whole code point), "***", and the full domain. */
export function masked(email: string): string {
  const at = email.lastIndexOf("@");
  const first = Array.from(email.slice(0, Math.max(at, 0)))[0] ?? "";
  return `${first}***${at >= 0 ? email.slice(at) : ""}`;
}

/** The device ID comes from the Mac's hardware UUID (CLA-145); only its hash is stored. */
async function deviceHash(request: Request): Promise<string | null> {
  const id = request.headers.get("Authorization")?.match(/^Device ([A-Za-z0-9_-]{32,128})$/)?.[1];
  return id ? sha256(id) : null;
}

/** 32 random bytes, base64url. */
export function token(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function reply(body: unknown, status = 200, cors: string | null = null, cache = "no-store"): Response {
  const headers: Record<string, string> = { "Content-Type": "application/json", "Cache-Control": cache };
  if (cors) {
    headers["Access-Control-Allow-Origin"] = cors;
    headers["Access-Control-Allow-Methods"] = "GET, POST";
    headers["Access-Control-Allow-Headers"] = "Content-Type";
    headers["Vary"] = "Origin";
  }
  return new Response(body === null ? null : JSON.stringify(body), { status, headers });
}
