/// <reference types="vite/client" />
import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { handle, sha256 } from "../src/activation";
import type { Mailer } from "../src/mailer";
import { keyOn, keyPattern, openKey, storeKey } from "../src/openkey";
import wrangler from "../wrangler.jsonc?raw";

// Paid flow build: the "Open myPod" key. One key per purchase; the app sends it with its device ID.

class FakeMailer implements Mailer {
  async send() { return "sent" as const; }
}
const on = { ...env, OPEN_KEY: "1" } as Env;
let clock: number;
const mac = (n: number) => `key-mac-${n}`.padEnd(40, "x");
const session = "cs_test_openkey000000000001";

async function call(method: string, path: string, opts: { device?: string; body?: unknown; env?: Env; ip?: string } = {}) {
  const headers: Record<string, string> = { "CF-Connecting-IP": opts.ip ?? "203.0.113.7" };
  if (opts.device) headers.Authorization = `Device ${opts.device}`;
  const request = new Request(`https://api.example${path}`, { method, headers, body: opts.body ? JSON.stringify(opts.body) : undefined });
  const response = await handle(request, opts.env ?? on, { now: () => clock, mailer: new FakeMailer(), human: async () => true });
  return { status: response.status, json: (await response.json()) as Record<string, unknown> };
}
const useKey = (device: string, k: string, opts: { env?: Env; ip?: string } = {}) => call("POST", "/v1/key", { device, body: { k }, ...opts });
const status = async (device: string) => (await call("GET", "/v1/status", { device })).json;
const activeMac = async (n: number, account: string) => env.DB.prepare(
  "INSERT INTO macs (device_hash, account_id, state, created_at) VALUES (?, ?, 'active', 0)").bind(await sha256(mac(n)), account).run();
let key: string;

beforeEach(async () => {
  clock = 1_800_000_000_000;
  await env.DB.batch(["claims", "bought_tries", "payments", "mails", "swaps", "macs", "accounts"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
  await env.DB.batch([
    env.DB.prepare("INSERT INTO accounts (id, email, state, seat, paid_at, off, created_at) VALUES ('p', 'pat@example.com', 'pending', 0, 5, 0, 0)"),
    env.DB.prepare("INSERT INTO payments (session_id, account_id, amount, currency, state, at) VALUES (?, 'p', 2999, 'usd', 'paid', 0)").bind(session),
  ]);
  key = (await storeKey(env.DB, on, session))!;
});

describe("Open myPod key", () => {
  it("is off on live and on the test server", () => {
    const config = JSON.parse(wrangler.replace(/^\s*\/\/.*$/gm, "")) as { vars: Record<string, string>; env: { test: { vars: Record<string, string> } } };
    expect([config.vars.OPEN_KEY, config.env.test.vars.OPEN_KEY]).toEqual(["0", "0"]);
  });

  it("is off unless OPEN_KEY is \"1\" and the secret is set", async () => {
    expect(keyOn(env)).toBe(false);
    expect(keyOn({ OPEN_KEY: "1", OPEN_KEY_SECRET: "" })).toBe(false);
    expect(keyOn({ OPEN_KEY: "1", OPEN_KEY_SECRET: "s" })).toBe(true);
    expect(await useKey(mac(1), key, { env })).toEqual({ status: 404, json: { error: "off" } });
    expect(await storeKey(env.DB, env, session)).toBeNull();
  });

  it("is 43 base64url characters, the same each time for one purchase, and only its hash is stored", async () => {
    expect(key).toMatch(keyPattern);
    expect(await openKey("test-open-key-secret", session)).toBe(key);
    expect(await openKey("another-secret", session)).not.toBe(key);
    expect(await openKey("test-open-key-secret", "cs_test_other")).not.toBe(key);
    expect(await env.DB.prepare("SELECT key_hash FROM payments").first("key_hash")).toBe(await sha256(key));
    expect(await storeKey(env.DB, on, session)).toBe(key);
  });

  it("follows a new secret: the key given out now works and the old key stops", async () => {
    const rotated = { ...on, OPEN_KEY_SECRET: "rotated-open-key-secret" } as Env;
    const next = (await storeKey(env.DB, rotated, session))!;
    expect(next).not.toBe(key);
    expect(await useKey(mac(1), key, { env: rotated })).toEqual({ status: 200, json: { state: "locked" } });
    expect(await useKey(mac(1), next, { env: rotated })).toMatchObject({ status: 200, json: { state: "active", paid: true } });
  });

  it("joins a new Mac to the paid account; the account becomes active and takes no seat", async () => {
    expect(await useKey(mac(1), key)).toMatchObject({ status: 200, json: { state: "active", paid: true, macs: 1, limit: 3 } });
    expect(await env.DB.prepare("SELECT state, seat FROM accounts WHERE id = 'p'").first()).toEqual({ state: "active", seat: 0 });
  });

  it("never replaces a Mac: a full account answers locked and changes nothing", async () => {
    for (const n of [1, 2, 3]) await activeMac(n, "p");
    await env.DB.prepare("UPDATE accounts SET state = 'active' WHERE id = 'p'").run();
    expect(await useKey(mac(4), key)).toEqual({ status: 200, json: { state: "locked" } });
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM macs WHERE account_id = 'p' AND state = 'active'").first("n")).toBe(3);
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM swaps").first("n")).toBe(0);
  });

  it("a Mac that is active already, also on another account, ignores the key", async () => {
    await env.DB.prepare("INSERT INTO accounts (id, email, state, seat, created_at) VALUES ('t', 'tess@example.com', 'active', 1, 0)").run();
    await activeMac(1, "t");
    expect((await useKey(mac(1), key)).json).toMatchObject({ state: "active", paid: false });
    expect(await env.DB.prepare("SELECT account_id FROM macs WHERE device_hash = ?").bind(await sha256(mac(1))).first("account_id")).toBe("t");
  });

  it("a signed-out Mac of another account moves to the purchase, and its old links die", async () => {
    await env.DB.prepare("INSERT INTO accounts (id, email, state, seat, created_at) VALUES ('t', 'tess@example.com', 'active', 1, 0)").run();
    await activeMac(1, "t");
    await env.DB.prepare("INSERT INTO mails (token_hash, device_hash, account_id, sent_at, expires_at) VALUES ('old', ?, 't', 0, ?)").bind(await sha256(mac(1)), clock + 1000).run();
    await call("POST", "/v1/signout", { device: mac(1) });
    expect((await useKey(mac(1), key)).json).toMatchObject({ state: "active", paid: true });
    expect(await env.DB.prepare("SELECT used_at FROM mails WHERE token_hash = 'old'").first("used_at")).not.toBeNull();
  });

  it("a refunded payment, an account that is off, an unknown or a bad key: locked, nothing changes", async () => {
    expect(await useKey(mac(1), "x".repeat(43))).toEqual({ status: 200, json: { state: "locked" } });
    expect(await useKey(mac(1), "short")).toEqual({ status: 200, json: { state: "locked" } });
    await env.DB.prepare("UPDATE accounts SET off = 1 WHERE id = 'p'").run();
    expect((await useKey(mac(1), key)).json).toEqual({ state: "locked" });
    await env.DB.prepare("UPDATE accounts SET off = 0 WHERE id = 'p'").run();
    await env.DB.prepare("UPDATE payments SET state = 'refunded'").run();
    expect((await useKey(mac(1), key)).json).toEqual({ state: "locked" });
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM macs WHERE state = 'active'").first("n")).toBe(0);
  });

  it("needs the Device header, and KEY_HOUR counts per network and per Mac", async () => {
    expect((await call("POST", "/v1/key", { body: { k: key } })).status).toBe(401);
    const few = { ...on, KEY_HOUR: "2" } as Env;
    expect((await useKey(mac(1), "x".repeat(43), { env: few })).status).toBe(200);
    expect((await useKey(mac(2), "x".repeat(43), { env: few })).status).toBe(200);
    expect(await useKey(mac(3), key, { env: few })).toEqual({ status: 429, json: { state: "busy" } });
    expect((await useKey(mac(1), key, { env: few, ip: "198.51.100.1" })).status).toBe(200);
    expect(await useKey(mac(1), key, { env: few, ip: "198.51.100.2" })).toEqual({ status: 429, json: { state: "busy" } });
    expect(await status(mac(3))).toEqual({ state: "locked" });
  });
});
