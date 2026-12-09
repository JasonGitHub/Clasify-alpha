import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { handle, sha256 } from "../src/activation";
import { joinPageOpened, phPerson } from "../src/joinevents";
import type { Mailer } from "../src/mailer";
import { posthogHost } from "../src/siteevents";

// CLA-214: join_page_opened, stripe_opened and buy_pressed; the first two go to the app's analytics ID
// when POST /v1/open sent one. Fakes only.

const browser = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15";
const on = { ...env, STRIPE_KEY: "rk_test_fake", STRIPE_PRICE: "price_fake", SALES: "1", POSTHOG_KEY: "phc_test" } as Env;
const mailer: Mailer = { send: async () => "sent" };
let clock: number;
let sessions: string[];
type Event = { event: string; properties: Record<string, unknown> };
let posted: Event[];
let raw: string[];
let posthogDown = false;
const fetcher = (async (input: RequestInfo | URL, init?: RequestInit) => {
  if (String(input) === posthogHost) {
    if (posthogDown) throw new TypeError("network down");
    raw.push(String(init?.body));
    posted.push(...JSON.parse(String(init?.body)).batch);
    return new Response("{}", { status: 200 });
  }
  const sid = `cs_live_ev${String(sessions.length + 1).padStart(8, "0")}`;
  sessions.push(sid);
  return new Response(JSON.stringify({ id: sid, url: `https://checkout.stripe.com/c/pay/${sid}` }), { headers: { "Content-Type": "application/json" } });
}) as typeof fetch;
const mac = (n: number) => `event-mac-${n}`.padEnd(40, "x");

async function call(path: string, opts: { device?: string; body?: unknown; env?: Env; ip?: string; ua?: string; method?: string } = {}) {
  const headers: Record<string, string> = { "CF-Connecting-IP": opts.ip ?? "203.0.113.7", "User-Agent": opts.ua ?? browser };
  if (opts.device) headers.Authorization = `Device ${opts.device}`;
  const request = new Request(`https://api.example${path}`, { method: opts.method ?? "POST", headers, body: opts.body ? JSON.stringify(opts.body) : undefined });
  Object.defineProperty(request, "cf", { value: { country: "JP" } });
  const response = await handle(request, opts.env ?? on, { now: () => clock, mailer, human: async (t: string) => t === "person", fetcher });
  return { status: response.status, json: (await response.json()) as Record<string, unknown> };
}
const open = async (device = mac(1), e = on, a?: unknown) =>
  (await call("/v1/open", { device, env: e, ...(a === undefined ? {} : { body: { a } }) })).json.code as string;
const person = "6F1C2A3B-4D5E-4F60-8172-93A4B5C6D7E8";  // as Swift's UUID().uuidString
const names = () => posted.map((p) => p.event);

beforeEach(async () => {
  clock = 1_800_000_000_000;
  sessions = [];
  posted = [];
  raw = [];
  posthogDown = false;
  await env.DB.batch(["claims", "bought_tries", "mails", "macs", "accounts", "site_event_tries", "site_event_days", "link_opens", "vote_salts"]
    .map((t) => env.DB.prepare(`DELETE FROM ${t}`)));
  await env.DB.prepare("INSERT INTO link_opens (link, count) VALUES ('hn', 1)").run();
});

describe("join_page_opened", () => {
  it("goes with a live page code, reads the code only, and the page can still use it", async () => {
    const code = await open();
    expect(await call("/v1/visit", { body: { page: "join", code, link: "hn" } })).toEqual({ status: 200, json: { result: "ok" } });
    expect(posted).toHaveLength(1);
    expect(posted[0]).toMatchObject({ event: "join_page_opened", properties: { link: "hn", device: "mac", country: "JP", $process_person_profile: false } });
    expect(Object.keys(posted[0].properties).sort()).toEqual(["$geoip_disable", "$process_person_profile", "country", "device", "distinct_id", "link"]);
    // The same code still works for the page's Buy.
    expect((await call("/v1/buy", { body: { code } })).json).toHaveProperty("url");
  });

  it("sends nothing for an unknown, old, empty or wrong-type code, and answers the same", async () => {
    const code = await open();
    for (const bad of ["nope", "", 5, null, undefined, "x".repeat(201)]) {
      expect(await call("/v1/visit", { body: { page: "join", code: bad } })).toEqual({ status: 200, json: { result: "ok" } });
    }
    clock += 2 * 24 * 60 * 60_000;  // the code is old now
    expect((await call("/v1/visit", { body: { page: "join", code } })).json).toEqual({ result: "ok" });
    expect(posted).toHaveLength(0);
  });

  it("never throws, also when D1 fails", async () => {
    const broken = { ...on, DB: { prepare: () => { throw new Error("D1 down"); } } } as unknown as Env;
    const deps = { now: clock, hash: sha256, newSalt: () => "salt", fetcher };
    expect(await joinPageOpened(broken, new Request("https://api.example/v1/visit"), { page: "join", code: "abc" }, deps)).toBe("failed");
  });
});

describe("stripe_opened", () => {
  it("one per Checkout session from the Join page's Buy, none when Stripe is not asked", async () => {
    let code = await open();
    for (let i = 0; i < 2; i++) {
      const answer = await call("/v1/buy", { body: { code, link: "hn" } });
      expect(answer.json).toHaveProperty("url");
      code = answer.json.code as string;
    }
    expect(sessions).toHaveLength(2);
    expect(posted.map((p) => [p.event, p.properties.from, p.properties.link])).toEqual([["stripe_opened", "join_buy", "hn"], ["stripe_opened", "join_buy", "hn"]]);
    expect(Object.keys(posted[0].properties).sort()).toEqual(["$geoip_disable", "$process_person_profile", "country", "distinct_id", "from", "link"]);
    posted = [];
    expect((await call("/v1/buy", { body: { code }, env: { ...on, SALES: "0" } as Env })).status).toBe(503);  // sales off
    expect((await call("/v1/buy", { body: { code: "dead" } })).status).toBe(400);  // a dead code
    expect(posted).toHaveLength(0);
  });

  it("goes when a new email on Join goes to Stripe; not for a known paid email's mail link", async () => {
    const start = async (email: string, device: string) =>
      (await call("/v1/start", { body: { code: await open(device), email, turnstile: "person", join: true, from: "hn" } })).json;
    expect(await start("new@example.com", mac(1))).toHaveProperty("url");
    expect(posted.map((p) => [p.event, p.properties.from, p.properties.link])).toEqual([["stripe_opened", "join_email", "hn"]]);
    await env.DB.prepare("INSERT INTO accounts (id, email, state, seat, paid_at, off, created_at) VALUES ('p', 'pat@example.com', 'pending', 0, 5, 0, 0)").run();
    expect(await start("pat@example.com", mac(2))).toMatchObject({ state: "waiting" });
    expect(posted).toHaveLength(1);
  });
});

describe("buy_pressed", () => {
  it("goes with every website Buy, whatever the answer; never for the app's Buy or the Join page's Buy", async () => {
    expect((await call("/v1/buy", { body: { link: "hn" } })).json).toHaveProperty("url");
    expect((await call("/v1/buy", { body: {}, env: { ...on, SALES: "0" } as Env })).status).toBe(503);
    expect((await call("/v1/buy", { body: { link: "r/neveropened" } })).json).toHaveProperty("url");
    expect(posted.map((p) => [p.event, p.properties.link, p.properties.device])).toEqual([
      ["buy_pressed", "hn", "mac"], ["buy_pressed", "direct", "mac"], ["buy_pressed", "direct", "mac"]]);
    posted = [];
    await call("/v1/buy", { device: mac(5), body: {} });  // the app's Buy
    await call("/v1/buy", { body: { code: await open(mac(6)) } });  // the Join page's Buy: stripe_opened only
    expect(names()).toEqual(["stripe_opened"]);
  });

  it("10 per network a day; a bot sends nothing", async () => {
    for (let i = 0; i < 12; i++) await call("/v1/buy", { body: {}, env: { ...on, SALES: "0" } as Env });
    expect(names().filter((n) => n === "buy_pressed")).toHaveLength(10);
    await call("/v1/buy", { body: {}, ip: "198.51.100.1", ua: "curl/8.4.0" });
    expect(posted).toHaveLength(10);
  });
});

describe("all three", () => {
  it("send nothing with no key or on the test server, and the answers stay the same", async () => {
    for (const e of [{ ...on, POSTHOG_KEY: undefined }, { ...on, TEST_SERVER: "1" }] as Env[]) {
      const code = await open(mac(1), e);
      expect((await call("/v1/visit", { body: { page: "join", code }, env: e })).json).toEqual({ result: "ok" });
      expect((await call("/v1/buy", { body: { code }, env: e })).json).toHaveProperty("url");
      expect((await call("/v1/buy", { body: {}, env: e })).json).toHaveProperty("url");
    }
    expect(posted).toHaveLength(0);
  });

  it("never send the device ID or its hash, the page code, the email or Stripe's IDs", async () => {
    const code = await open();
    await call("/v1/visit", { body: { page: "join", code } });
    const buy = await call("/v1/buy", { body: { code } });
    await call("/v1/start", { body: { code: buy.json.code, email: "new@example.com", turnstile: "person", join: true } });
    await call("/v1/buy", { body: {} });
    expect(names()).toEqual(["join_page_opened", "stripe_opened", "stripe_opened", "buy_pressed"]);
    const all = raw.join("\n");
    for (const secret of [mac(1), await sha256(mac(1)), code, String(buy.json.code), "new@example.com", ...sessions, "203.0.113.7", browser]) {
      expect(all).not.toContain(secret);
    }
  });

  it("a PostHog failure never changes the answer, and counts as failed", async () => {
    posthogDown = true;
    const code = await open();
    expect((await call("/v1/visit", { body: { page: "join", code } })).json).toEqual({ result: "ok" });
    expect((await call("/v1/buy", { body: { code } })).json).toHaveProperty("url");
    expect((await call("/v1/buy", { body: {} })).json).toHaveProperty("url");
    const day = await env.DB.prepare("SELECT n, failed, last_status FROM site_event_days").first();
    expect(day).toEqual({ n: 3, failed: 3, last_status: 0 });
  });
});

describe("the app's analytics ID (option A)", () => {
  const kept = async (device = mac(1)) =>
    (await env.DB.prepare("SELECT ph_person FROM macs WHERE device_hash = ?").bind(await sha256(device)).first<{ ph_person: string | null }>())?.ph_person;

  it("takes only a UUID", () => {
    expect(phPerson(person)).toBe(person);
    expect(phPerson(person.toLowerCase())).toBe(person.toLowerCase());
    for (const bad of [undefined, null, 5, "", "nope", `${person}x`, person.replace(/-/g, ""), "x".repeat(500), { id: person }]) expect(phPerson(bad)).toBeNull();
  });

  it("join_page_opened and stripe_opened go to it; buy_pressed never", async () => {
    let code = await open(mac(1), on, person);
    expect(await kept()).toBe(person);
    await call("/v1/visit", { body: { page: "join", code } });
    code = (await call("/v1/buy", { body: { code } })).json.code as string;
    await call("/v1/start", { body: { code, email: "new@example.com", turnstile: "person", join: true } });
    await call("/v1/buy", { body: {} });
    expect(posted.map((p) => [p.event, p.properties.distinct_id, p.properties.$process_person_profile])).toEqual([
      ["join_page_opened", person, undefined], ["stripe_opened", person, undefined], ["stripe_opened", person, undefined],
      ["buy_pressed", expect.stringMatching(/^[0-9a-f]{64}$/), false]]);
  });

  it("is replaced at each open: none sent (analytics off) or a bad one makes the events anonymous again", async () => {
    await open(mac(1), on, person);
    for (const next of [undefined, "not-a-uuid"]) {
      const code = await open(mac(1), on, next);
      expect(await kept()).toBeNull();
      posted = [];
      await call("/v1/visit", { body: { page: "join", code } });
      expect(posted[0].properties).toMatchObject({ $process_person_profile: false });
      expect(posted[0].properties.distinct_id).not.toBe(person);
    }
  });

  it("is never in an answer", async () => {
    const opened = await call("/v1/open", { device: mac(1), body: { a: person } });
    const code = opened.json.code as string;
    const answers = [
      opened,
      await call("/v1/status", { device: mac(1), method: "GET" }),
      await call("/v1/visit", { body: { page: "join", code } }),
      await call("/v1/buy", { body: { code } }),
    ];
    expect(answers.map((a) => a.status)).toEqual([200, 200, 200, 200]);
    for (const answer of answers) expect(JSON.stringify(answer.json)).not.toContain(person);
  });
});
