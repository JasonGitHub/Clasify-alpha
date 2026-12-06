import { describe, expect, it } from "vitest";
import { dayOf, formBody, fromDays, fromStore, keepFrom, readFrom } from "../public/beta-page/logic.js";
import pageJS from "../public/beta-page/page.js?raw";
import activateJS from "../public/activate/page.js?raw";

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
    expect(pageJS).toContain("keepFrom(localStorage.getItem(fromStore)");
    expect(pageJS).toContain('kind() === "link" ? keptFrom : null');  // the waitlist form does not send it
    expect(activateJS).toContain("readFrom(localStorage.getItem(fromStore)");
    expect(activateJS).toContain("...keptFrom()");
    expect(activateJS).not.toMatch(/localStorage\.setItem|innerHTML.*from/);  // Join keeps its code in sessionStorage only
  });
});
