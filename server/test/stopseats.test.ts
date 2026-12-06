import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { handle } from "../src/activation";
import type { Mailer } from "../src/mailer";
import { seatCap } from "../src/macs";

// Paid flow PR 3: STOP_SEATS "1" stops NEW free beta seats. Seat accounts and their Macs keep working.

class FakeMailer implements Mailer {
  sent: { to: string; link: string }[] = [];
  async send(to: string, link: string) { this.sent.push({ to, link }); return "sent" as const; }
  get token() { return new URL(this.sent.at(-1)!.link).searchParams.get("c")!; }
}

let clock = 1_000_000;
let mail: FakeMailer;
let on: Env;
const off = { ...env, STOP_SEATS: "0" } as Env;
const mac = (n: number) => `device-${n}`.padEnd(40, "x");
const later = 7 * 60 * 60_000;  // past the link mail limits

async function call(method: string, path: string, opts: { device?: string; body?: unknown; env?: Env } = {}) {
  const headers: Record<string, string> = opts.device ? { Authorization: `Device ${opts.device}` } : {};
  const body = opts.body && path === "/v1/start" ? { turnstile: "person", ...opts.body as object } : opts.body;
  const request = new Request(`https://api.example${path}`, { method, headers, body: body ? JSON.stringify(body) : undefined });
  const response = await handle(request, opts.env ?? on, { now: () => clock, mailer: mail, human: async (t: string) => t === "person" });
  return (await response.json()) as Record<string, unknown>;
}
const status = (device: string) => call("GET", "/v1/status", { device });
async function join(device: string, email: string, e = on) {
  clock += later;
  const code = (await call("POST", "/v1/open", { device, env: e })).code;
  const { code: _next, ...answer } = await call("POST", "/v1/start", { body: { code, email }, env: e });
  return answer;
}
const confirm = async (e = on) => (await call("POST", "/v1/confirm", { body: { token: mail.token }, env: e })).result;
const row = (email: string) => env.DB.prepare("SELECT state, seat FROM accounts WHERE email = ?").bind(email).first();

beforeEach(async () => {
  clock = 1_000_000;
  mail = new FakeMailer();
  on = { ...env, STOP_SEATS: "1" } as Env;
  await env.DB.batch(["mails", "swaps", "macs", "accounts"].map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
});

describe("STOP_SEATS", () => {
  it("is off unless it is exactly \"1\"; live and test start with \"0\"", () => {
    expect(env.STOP_SEATS).toBe("0");
    for (const value of [undefined, "0", "", "true", "1 "]) expect(seatCap({ CAP: "25", STOP_SEATS: value })).toBe(25);
    expect(seatCap({ CAP: "25", STOP_SEATS: "1" })).toBe(0);
  });

  it("on: a new free sign-up is full, gets no mail and no seat", async () => {
    expect(await join(mac(1), "new@example.com")).toEqual({ state: "full" });
    expect(mail.sent).toHaveLength(0);
    expect(await row("new@example.com")).toEqual({ state: "waitlist", seat: 0 });
    expect(await status(mac(1))).toEqual({ state: "full" });
  });

  it("on: a link sent before the switch no longer takes a seat at Confirm", async () => {
    expect(await join(mac(1), "new@example.com", off)).toMatchObject({ state: "waiting" });
    expect(await confirm()).toBe("full");
    expect(await row("new@example.com")).toEqual({ state: "waitlist", seat: 0 });
  });

  it("on: a seat account keeps its seat, its Macs, a new Mac up to MACS, and swaps", async () => {
    expect(await join(mac(1), "tess@example.com", off)).toMatchObject({ state: "waiting" });
    expect(await confirm(off)).toBe("ok");
    expect(await status(mac(1))).toMatchObject({ state: "active", paid: false });
    // Switch on: the same tester adds a 2nd Mac, then a 3rd Mac swaps out the least used one.
    expect(await join(mac(2), "tess@example.com")).toMatchObject({ state: "waiting" });
    expect(await confirm()).toBe("ok");
    expect(await join(mac(3), "tess@example.com")).toMatchObject({ state: "waiting" });
    expect(await confirm()).toBe("ok");
    expect(await status(mac(3))).toMatchObject({ state: "active", macs: 2, limit: 2 });
    expect(await status(mac(1))).toEqual({ state: "locked" });
    expect(await row("tess@example.com")).toEqual({ state: "active", seat: 1 });
    expect(await env.DB.prepare("SELECT COUNT(*) AS n FROM accounts WHERE seat = 1").first("n")).toBe(1);
  });

  it("on: a paid account signs in as before, with no seat", async () => {
    await env.DB.prepare("INSERT INTO accounts (id, email, state, paid_at, created_at) VALUES ('p', 'pat@example.com', 'pending', 5, 0)").run();
    expect(await join(mac(1), "pat@example.com")).toMatchObject({ state: "waiting" });
    expect(await confirm()).toBe("ok");
    expect(await row("pat@example.com")).toEqual({ state: "active", seat: 0 });
  });

  it("on: the beta page says full, with the count and CAP as before", async () => {
    await env.DB.prepare("INSERT INTO accounts (id, email, state, seat, created_at) VALUES ('s', 's@example.com', 'active', 1, 0)").run();
    // A fresh feed row, so the page answer never asks the network.
    await env.DB.prepare("INSERT INTO beta_feed (id, build, url, checked_at) VALUES (1, NULL, NULL, ?) ON CONFLICT (id) DO UPDATE SET checked_at = excluded.checked_at")
      .bind(clock).run();
    const answer = await call("GET", "/v1/beta");
    expect(answer).toMatchObject({ taken: 1, cap: 25, full: true });
    clock += 60_000;  // past the 30 s that the answer is kept
    expect(await call("GET", "/v1/beta", { env: off })).toMatchObject({ taken: 1, cap: 25, full: false });
  });
});
