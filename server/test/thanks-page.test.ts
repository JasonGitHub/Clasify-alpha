/// <reference types="vite/client" />
import { afterEach, beforeEach, expect, it, vi } from "vitest";
import { paidLink } from "../src/paidmail";

// The real page script (public/thanks-page/thanks.js), run with a stand-in page: what a click in the
// "myPod is yours" mail shows, also when the # part of its link is lost on the way (#1486).

vi.mock("../public/thanks-page/confetti.js", () => ({ celebrate: () => {} }));
// By glob, so that tsc (no DOM here) does not check the browser script.
const script = Object.values(import.meta.glob("../public/thanks-page/thanks.js"))[0];
const key = "K".repeat(42) + "_";

/** Opens the page at `address`: its state, the Open myPod link, the address bar, and where it went on to. */
async function open(address: string) {
  const url = new URL(address), body = { dataset: {} as Record<string, string> };
  let href = "", bar = "", next = "";
  vi.stubGlobal("location", { hostname: url.hostname, pathname: url.pathname, search: url.search, hash: url.hash, replace: (to: string) => { next = to; } });
  vi.stubGlobal("history", { replaceState: (_s: unknown, _t: string, to: string) => { bar = to; } });
  vi.stubGlobal("document", { body, querySelector: () => null, querySelectorAll: () => [{ setAttribute: (_n: string, to: string) => { href = to; } }] });
  vi.stubGlobal("fetch", async () => { throw new Error("the page asks no server here"); });
  vi.resetModules();
  await script();
  return { state: body.dataset.state, kind: body.dataset.kind, href, bar, next };
}
beforeEach(() => vi.stubGlobal("navigator", { userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", maxTouchPoints: 0 }));
afterEach(() => vi.unstubAllGlobals());

it("the mail's link with the key: It's yours, and Open myPod carries the key; the key leaves the address bar", async () => {
  expect(await open(paidLink(key))).toEqual({ state: "ok", kind: "app", href: `mypod://open?k=${key}`, bar: "/thanks", next: "" });
});

it("a lost # part, or a bad key: the same page as with the key off, never the problem page", async () => {
  const off = await open(paidLink(null));
  expect(off).toEqual({ state: "ok", kind: "app", href: "mypod://open", bar: "/thanks", next: "" });
  for (const address of [paidLink(key).split("#")[0], `${paidLink(null)}#`, paidLink(key).slice(0, -1)]) expect(await open(address), address).toEqual(off);
  expect((await open("https://getmypod.app/thanks")).next).toBe("/join/?problem=1");  // why the link keeps ?in=1
});
