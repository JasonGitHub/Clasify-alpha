import { describe, expect, it } from "vitest";
import { dayOf, formBody, fromDays, fromStore, keepFrom, readFrom, takeFrom } from "../public/beta-page/logic.js";
import pageJS from "../public/beta-page/page.js?raw";
import activateJS from "../public/activate/page.js?raw";
import wireJS from "../public/launch-page/wire.js?raw";
import { betaWithFrom, toBetaPage } from "../public/launch-page/logic.js";

// CLA-208: the short-link key kept in this browser for 30 days (Jason's brief and OK, 11-30 21:41 JST).

const today = dayOf(Date.UTC(2026, 10, 30, 12));
const item = (k: unknown, d: unknown) => JSON.stringify({ k, d });

describe("the kept key", () => {
  it("keeps the first valid key, in lower case, with the day", () => {
    expect(fromStore).toBe("mypod.from");
    expect(keepFrom(null, "r/MacApps", today)).toBe(item("r/macapps", today));
    expect(keepFrom(item("r/macapps", today - 3), "r/macos", today)).toBeNull();  // first key wins
    expect(keepFrom(null, null, today)).toBeNull();  // no key, nothing stored: no change
  });

  it("lasts 30 days, then a new key may take its place", () => {
    expect(readFrom(item("r/macapps", today - (fromDays - 1)), today)).toBe("r/macapps");
    expect(readFrom(item("r/macapps", today - fromDays), today)).toBeNull();
    expect(keepFrom(item("r/macapps", today - fromDays), "r/macos", today)).toBe(item("r/macos", today));
    expect(keepFrom(item("r/macapps", today - fromDays), null, today)).toBe("");  // an old item goes
  });

  it("drops anything that is not a valid key and a day", () => {
    for (const bad of ["", "{", "null", "[]", "5", item("r/a-b", today), item("R/MacApps", today), item("r/macapps", "1"),
      item("r/macapps", today + 1), item("r/macapps", 1.5), item("x".repeat(200), today), JSON.stringify({ k: "hn" })]) {
      expect(readFrom(bad, today), bad).toBeNull();
      expect(keepFrom(bad, null, today), bad).toBe("");
    }
    expect(readFrom(null, today)).toBeNull();
  });

  it("never stores a bad key", () => {
    for (const bad of ["r/a", "r/a-b", "x".repeat(30), "beta", null]) expect(keepFrom(null, bad, today)).toBeNull();
  });
});

describe("what the forms send", () => {
  it("adds only a valid key, next to the invite id", () => {
    expect(formBody("a@example.com", "t", null, "r/macos")).toEqual({ email: "a@example.com", human: "t", from: "r/macos" });
    expect(formBody("a@example.com", "t", "sam", "r/macos")).toEqual({ email: "a@example.com", human: "t", invite: "sam", from: "r/macos" });
    expect(formBody("a@example.com", "t", null, "<b>")).toEqual({ email: "a@example.com", human: "t" });
    expect(formBody("a@example.com", "t", null)).toEqual({ email: "a@example.com", human: "t" });
  });

  it("the pages read and write only the one item, and the key never goes into the page", () => {
    expect(pageJS).toContain("takeFrom(location, history, () => localStorage, Date.now())");
    expect(pageJS).toContain('kind() === "link" ? keptFrom : null');  // the waitlist form does not send it
    expect(activateJS).toContain("readFrom(localStorage.getItem(fromStore)");
    expect(activateJS).toContain("...keptFrom()");
    expect(activateJS).not.toMatch(/localStorage\.setItem|innerHTML.*from/);  // Join keeps its code in sessionStorage only
  });
});

// Short links go to the launch page (Jason 01:29 JST 12-08): it reads ?from= with the beta page's
// own function, so no source data is lost in the switch.
describe("takeFrom, on /beta and the launch page", () => {
  const now = Date.UTC(2026, 11, 8, 1);
  function fakes(search: string, stored: string | null = null, broken = false) {
    const items = new Map<string, string>(stored === null ? [] : [[fromStore, stored]]);
    const urls: string[] = [];
    const loc = { pathname: "/", search, hash: "#buy" };
    const hist = { state: null, replaceState: (_s: unknown, _u: string, url: string) => { urls.push(url); } };
    const storage = () => {
      if (broken) throw new Error("private mode");
      return { getItem: (k: string) => items.get(k) ?? null, setItem: (k: string, v: string) => { items.set(k, v); }, removeItem: (k: string) => { items.delete(k); } };
    };
    return { loc, hist, storage, items, urls };
  }

  it("reads the key, takes ?from= out of the address, and keeps the first key 30 days", () => {
    const f = fakes("?from=r%2FMacApps&invite=sam");
    expect(takeFrom(f.loc, f.hist, f.storage, now)).toEqual({ from: "r/macapps", kept: "r/macapps" });
    expect(f.urls).toEqual(["/?invite=sam#buy"]);
    expect(f.items.get(fromStore)).toBe(JSON.stringify({ k: "r/macapps", d: dayOf(now) }));
    const later = fakes("?from=hn", f.items.get(fromStore)!);
    expect(takeFrom(later.loc, later.hist, later.storage, now + 86_400_000)).toEqual({ from: "hn", kept: "r/macapps" });  // first key wins
  });

  it("no key: no address change; a bad key counts as none; no storage: this visit's key only", () => {
    const none = fakes("?invite=sam");
    expect(takeFrom(none.loc, none.hist, none.storage, now)).toEqual({ from: null, kept: null });
    expect(none.urls).toEqual([]);
    const bad = fakes("?from=r/a-b");
    expect(takeFrom(bad.loc, bad.hist, bad.storage, now)).toEqual({ from: null, kept: null });
    expect(bad.urls).toEqual(["/#buy"]);
    const priv = fakes("?from=hn", null, true);
    expect(takeFrom(priv.loc, priv.hist, priv.storage, now)).toEqual({ from: "hn", kept: "hn" });
  });

  it("the launch page sends the key as the beta page does: visit, Download, and Email me the link", () => {
    expect(wireJS).toContain("takeFrom(location, history, () => localStorage, Date.now())");
    expect(wireJS).toContain('sendSiteEvent(api + visitPath, { page: location.pathname === "/" || location.pathname === "/mac" ? "home" : "launch", link: from });');
    expect(wireJS).toContain("sendSiteEvent(api + downloadPath, { link: from });");
    expect(wireJS).toContain("formBody(input.value.trim(), token, invite, keptFrom)");
    expect(pageJS).toContain("sendSiteEvent(api + visitPath, { page: \"beta\", link: from });");
    expect(pageJS).toContain("sendSiteEvent(api + downloadPath, { link: from });");
  });

  it("a Try free that falls back to /beta keeps this visit's key, and is still not counted as a download (Codex)", () => {
    expect(betaWithFrom("hn")).toBe("/beta?from=hn");
    expect(betaWithFrom("r/MacApps")).toBe("/beta?from=r%2Fmacapps");
    for (const none of [null, "", "r/a-b", "<b>"]) expect(betaWithFrom(none)).toBe("/beta");
    for (const beta of ["/beta", "/beta?from=hn"]) expect(toBetaPage(beta)).toBe(true);
    for (const dmg of ["https://dl.getmypod.app/launch/myPod-606.dmg", "/betax", "#download"]) expect(toBetaPage(dmg)).toBe(false);
    expect(wireJS).toContain("if (href && !toBetaPage(href)) sendSiteEvent(api + downloadPath, { link: from });");
    expect(wireJS).toContain('a.setAttribute("href", betaWithFrom(from)); }');  // the first fill
    expect(wireJS).toContain('a.setAttribute("href", href === betaPage ? betaWithFrom(from) : href)');  // after /v1/beta
    expect(wireJS).toContain('if (a.getAttribute("href") === betaPage) a.setAttribute("href", betaWithFrom(from));');  // the server's fill
  });
});
