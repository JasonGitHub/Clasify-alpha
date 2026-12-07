import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { handle, sha256 } from "../src/activation";
import type { Mailer } from "../src/mailer";
import { activation } from "../src/macs";

// Paid flow build: the app's Sign out. The Mac stops being active and keeps its account.

class FakeMailer implements Mailer {
  sent: { to: string; link: string }[] = [];
  async send(to: string, link: string) { this.sent.push({ to, link }); return "sent" as const; }
  get token() { return new URL(this.sent.at(-1)!.link).searchParams.get("c")!; }
}

const testEnv = { ...env, SALES: "1" } as Env;
let clock: number;
let mail: FakeMailer;
const mac = (n: number) => `signout-mac-${n}`.padEnd(40, "x");

async function call(method: string, path: string, opts: { device?: string; body?: unknown; env?: Env } = {}) {
  const headers: Record<string, string> = { "CF-Connecting-IP": "203.0.113.7" };
  if (opts.device) headers.Authorization = `Device ${opts.device}`;
  const request = new Request(`https://api.example${path}`, { method, headers, body: opts.body ? JSON.stringify(opts.body) : undefined });
  const response = await handle(request, opts.env ?? testEnv, { now: () => clock, mailer: mail, human: async (t: string) => t === "person" });
  return { status: response.status, json: (await response.json()) as Record<string, unknown> };
}
const status = async (device: string) => (await call("GET", "/v1/status", { device })).json;
async function signIn(device: string, email: string) {
  const code = (await call("POST", "/v1/open", { device })).json.code;
  await call("POST", "/v1/start", { body: { code, email, turnstile: "person", join: true } });
  return (await call("POST", "/v1/confirm", { body: { token: mail.token } })).json;
}

beforeEach(async () => {
  clock = 1_800_000_000_000;
  mail = new FakeMailer();
  await env.DB.batch(["claims", "payments", "mails", "swaps", "macs", "accounts"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
  await env.DB.prepare("INSERT INTO accounts (id, email, state, seat, paid_at, off, created_at) VALUES ('p', 'pat@example.com', 'active', 0, 5, 0, 0)").run();
});

describe("Sign out", () => {
  it("makes the Mac locked, keeps its account, and a new sign-in by mail makes it active again", async () => {
    expect(await signIn(mac(1), "pat@example.com")).toEqual({ result: "ok" });
    expect(await status(mac(1))).toMatchObject({ state: "active", paid: true, macs: 1 });
    expect(await call("POST", "/v1/signout", { device: mac(1) })).toEqual({ status: 200, json: { state: "locked" } });
    expect(await env.DB.prepare("SELECT state, account_id FROM macs WHERE device_hash = ?").bind(await sha256(mac(1))).first())
      .toEqual({ state: "waiting", account_id: "p" });
    expect((await call("POST", "/v1/signout", { device: mac(1) })).json).toEqual({ state: "locked" });  // twice: the same
    clock += 1000;
    expect(await signIn(mac(1), "pat@example.com")).toEqual({ result: "ok" });
    expect(await status(mac(1))).toMatchObject({ state: "active", paid: true, macs: 1, since: clock });
  });

  it("frees its slot and kills its unused link", async () => {
    await signIn(mac(1), "pat@example.com");
    const code = (await call("POST", "/v1/open", { device: mac(2) })).json.code;
    await call("POST", "/v1/start", { body: { code, email: "pat@example.com", turnstile: "person", join: true } });
    const unused = mail.token;
    await call("POST", "/v1/signout", { device: mac(2) });
    expect((await call("POST", "/v1/confirm", { body: { token: unused } })).json).toEqual({ result: "expired" });
    await call("POST", "/v1/signout", { device: mac(1) });
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM macs WHERE account_id = 'p' AND state = 'active'").first("n")).toBe(0);
  });

  it("needs the Device header, has a limit per Mac, and a Mac with no row stays locked", async () => {
    expect((await call("POST", "/v1/signout")).status).toBe(401);
    expect((await call("POST", "/v1/signout", { device: mac(9) })).json).toEqual({ state: "locked" });
    const few = { ...testEnv, JOIN_HOUR: "1" } as Env;
    expect((await call("POST", "/v1/signout", { device: mac(8), env: few })).status).toBe(200);
    expect(await call("POST", "/v1/signout", { device: mac(8), env: few })).toEqual({ status: 429, json: { state: "busy" } });
  });
  it("a Confirm that read its link before a Sign out cannot make the Mac active again (Codex on #607)", async () => {
    await signIn(mac(1), "pat@example.com");
    const hash = await sha256(mac(1));
    await env.DB.prepare("INSERT INTO mails (token_hash, device_hash, account_id, sent_at, expires_at) VALUES ('late', ?, 'p', ?, ?)").bind(hash, clock, clock + 1000).run();
    await call("POST", "/v1/signout", { device: mac(1) });  // kills 'late'
    // The rest of that Confirm: its transaction, with the link check as in /v1/confirm.
    await env.DB.batch(activation(env.DB, testEnv, { hash, id: "p", now: clock, swap: "s1",
      check: { guard: "EXISTS (SELECT 1 FROM mails WHERE token_hash = ? AND used_at IS NULL)", args: ["late"] } }));
    expect(await status(mac(1))).toEqual({ state: "locked" });
  });
});
