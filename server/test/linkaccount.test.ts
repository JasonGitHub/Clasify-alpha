import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { handle, sha256, token } from "../src/activation";
import { emailKey, inviteMailLife } from "../src/invitelinks";
import { claimLink, countLinkOpen, dropOldLinkMails, keepLinkMail, keepMacLink, linkCap, linkFrom } from "../src/links";
import type { Mailer } from "../src/mailer";
import type { PageMailer } from "../src/pagemail";

// CLA-208: the short-link key goes on to the account (Jason's brief and OK, 11-30 21:41 JST). It
// waits on the Mac (activate page) or next to the hashed email ("Email me the link") and moves to
// accounts.link only at confirm. First key wins. Only a key that someone opened.

const secret = "test-secret";
let clock = Date.UTC(2026, 10, 30, 12);
const day = 24 * 60 * 60_000;
const pageMail: PageMailer = { send: async () => "sent" };
let appLinks: string[] = [];
const mailer: Mailer = { send: async (_to: string, link: string) => { appLinks.push(link); return "sent"; } };
const deviceA = "device-a".padEnd(40, "x");
const deviceB = "device-b".padEnd(40, "x");

async function call(path: string, body: unknown, device?: string, vars: Partial<Env> = { TURNSTILE_SECRET: secret }) {
  const headers: Record<string, string> = device ? { Authorization: `Device ${device}` } : {};
  const request = new Request(`https://api.example${path}`, { method: "POST", headers, body: JSON.stringify(body) });
  const response = await handle(request, { ...env, ...vars } as Env, { now: () => clock, mailer, pageMail, human: async (t: string) => t === "person" });
  return { status: response.status, json: (await response.json()) as Record<string, unknown> };
}
/** The activate page's start, with `from` when given. */
async function start(email: string, from?: unknown, device = deviceA) {
  const code = (await call("/v1/open", {}, device)).json.code;
  return call("/v1/start", { code, email, turnstile: "person", ...(from === undefined ? {} : { from }) });
}
async function confirm() {
  const t = new URL(appLinks.at(-1)!).searchParams.get("c");
  return (await call("/v1/confirm", { token: t })).json.result;
}
const opened = (key: string) => countLinkOpen(env.DB, key, `198.51.100.${Math.floor(Math.random() * 200)}`, clock, sha256, token);
const linkOf = async (email: string) =>
  (await env.DB.prepare("SELECT link FROM accounts WHERE email = ?").bind(email).first<{ link: string | null }>())?.link;
const macLink = async (device = deviceA) =>
  (await env.DB.prepare("SELECT link FROM macs WHERE device_hash = ?").bind(await sha256(device)).first<{ link: string | null }>())?.link;
const mailRows = async () => (await env.DB.prepare("SELECT * FROM link_mails").all<Record<string, unknown>>()).results;
const ask = (email: string, from?: unknown) => call("/v1/link", { email, human: "person", from });

beforeEach(async () => {
  clock = Date.UTC(2026, 10, 30, 12);
  appLinks = [];
  await env.DB.batch(["link_mails", "invite_mails", "link_opens", "link_tries", "vote_salts", "page_tries", "mails", "swaps", "macs", "accounts"]
    .map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
  await opened("r/macapps");
  await opened("r/macos");
});

describe("the key from the activate page", () => {
  it("waits on the Mac and goes to the account at confirm, then the Mac's row is cleared", async () => {
    await start("sam@example.com", "R/MacApps");
    expect(await macLink()).toBe("r/macapps");
    expect(await linkOf("sam@example.com")).toBeNull();  // not before the email is confirmed
    expect(await confirm()).toBe("ok");
    expect(await linkOf("sam@example.com")).toBe("r/macapps");
    expect(await macLink()).toBeNull();
  });

  it("drops a key nobody opened, a bad key, a long string and a non-string, with the same answers", async () => {
    const plain = await start("a@example.com");
    for (const [i, from] of ["r/neveropened", "r/a-b", "x".repeat(10_000), `r/${"a".repeat(30)}`, 5, null, ["r/macapps"], { k: "r/macapps" }].entries()) {
      const answer = await start(`p${i}@example.com`, from, `device-${i}`.padEnd(40, "x"));
      expect(answer.status).toBe(plain.status);
      expect(Object.keys(answer.json).sort()).toEqual(Object.keys(plain.json).sort());
      expect(answer.json.state).toBe(plain.json.state);
      expect(await macLink(`device-${i}`.padEnd(40, "x"))).toBeNull();
    }
    const opens = (await env.DB.prepare("SELECT link FROM link_opens ORDER BY link").all<{ link: string }>()).results.map((r) => r.link);
    expect(opens).toEqual(["r/macapps", "r/macos"]);  // this path never makes a key
  });

  it("keeps the first key on the Mac", async () => {
    await start("sam@example.com", "r/macapps");
    await start("sam@example.com", "r/macos");
    expect(await macLink()).toBe("r/macapps");
  });

  it("a start with another person's email does not set that account's key", async () => {
    await start("victim@example.com", "r/macos", deviceB);  // the mail goes to the victim; nobody confirms
    expect(await linkOf("victim@example.com")).toBeNull();
  });

  it("the app's Send again keeps the Mac's key", async () => {
    await start("sam@example.com", "r/macapps");
    clock += 60_000;
    await call("/v1/start", {}, deviceA);
    expect(await confirm()).toBe("ok");
    expect(await linkOf("sam@example.com")).toBe("r/macapps");
  });

  it("never overwrites an account's key", async () => {
    await start("sam@example.com", "r/macapps");
    await confirm();
    await start("sam@example.com", "r/macos", deviceB);
    expect(await confirm()).toBe("ok");
    expect(await linkOf("sam@example.com")).toBe("r/macapps");
    expect(await macLink(deviceB)).toBeNull();
  });

  it("an account with no key stays with none (unknown never replaces known, and nothing is made up)", async () => {
    await start("sam@example.com");
    expect(await confirm()).toBe("ok");
    expect(await linkOf("sam@example.com")).toBeNull();
  });
});

describe("the key from Email me the link", () => {
  it("keeps only a keyed hash of the email, the key and the time, after the mail", async () => {
    expect((await ask(" Sam@Example.com ", "r/macos")).json.result).toBe("ok");
    expect(await mailRows()).toEqual([{ email_hash: await emailKey("sam@example.com", secret), link: "r/macos", at: clock }]);
  });

  it("goes to the account at confirm when the Mac has no key, and the row is deleted", async () => {
    await ask("sam@example.com", "r/macos");
    await start("sam@example.com");
    expect(await confirm()).toBe("ok");
    expect(await linkOf("sam@example.com")).toBe("r/macos");
    expect(await mailRows()).toEqual([]);
  });

  it("loses to the Mac's own key", async () => {
    await ask("sam@example.com", "r/macos");
    await start("sam@example.com", "r/macapps");
    await confirm();
    expect(await linkOf("sam@example.com")).toBe("r/macapps");
    expect(await mailRows()).toEqual([]);
  });

  it("keeps the first key for 30 days, then a new one may replace it", async () => {
    await ask("sam@example.com", "r/macos");
    clock += day;
    await ask("sam@example.com", "r/macapps");
    expect((await mailRows())[0].link).toBe("r/macos");
    clock += inviteMailLife;
    await ask("sam@example.com", "r/macapps");
    expect((await mailRows())[0].link).toBe("r/macapps");
  });

  it("keeps nothing for a bad or unopened key, without the secret, or when the form is refused, with the same answers", async () => {
    const plain = await ask("a@example.com");
    for (const from of ["r/neveropened", "x".repeat(10_000), 7]) {
      expect(await ask(`b${String(from).length}@example.com`, from)).toEqual(plain);
    }
    await call("/v1/link", { email: "c@example.com", human: "person", from: "r/macos" }, undefined, { TURNSTILE_SECRET: undefined });
    await call("/v1/link", { email: "d@example.com", human: "robot", from: "r/macos" });
    expect(await mailRows()).toEqual([]);
  });

  it("an old row is not used at confirm, and the cron deletes it", async () => {
    await ask("sam@example.com", "r/macos");
    clock += inviteMailLife + 1;
    await start("sam@example.com");
    await confirm();
    expect(await linkOf("sam@example.com")).toBeNull();
    await ask("old@example.com", "r/macos");
    clock += inviteMailLife;
    await dropOldLinkMails(env.DB, clock);
    expect(await mailRows()).toEqual([]);
  });

  it("keeps the invite id and the key side by side", async () => {
    await call("/v1/link", { email: "sam@example.com", human: "person", invite: "team", from: "r/macos" });
    await start("sam@example.com");
    await confirm();
    const row = await env.DB.prepare("SELECT invite_id, link FROM accounts WHERE email = ?").bind("sam@example.com").first();
    expect(row).toEqual({ invite_id: "team", link: "r/macos" });
  });
});

describe("helpers", () => {
  it("linkFrom takes only a short valid key", () => {
    expect(linkFrom("r/MacOS")).toBe("r/macos");
    expect(linkFrom("hn")).toBe("hn");
    for (const bad of ["", "r/a", `r/${"a".repeat(23)}`, "x".repeat(25), 1, null, undefined, {}]) expect(linkFrom(bad)).toBeNull();
  });

  it("never throws when D1 fails", async () => {
    const broken = { prepare: () => { throw new Error("D1 down"); }, batch: async () => { throw new Error("D1 down"); } } as unknown as D1Database;
    await expect(claimLink(broken, "a@example.com", "id", "hash", secret, clock)).resolves.toBeUndefined();
    await expect(keepLinkMail(broken, { email: "a@example.com", from: "r/macos" }, secret, clock)).resolves.toBeUndefined();
    await expect(dropOldLinkMails(broken, clock)).resolves.toBeUndefined();
    await expect(keepMacLink(broken, { from: "r/macos" }, "hash")).resolves.toBeUndefined();
  });

  it("the cap of keys is unchanged", () => expect(linkCap).toBe(500));
});
