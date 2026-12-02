import { describe, expect, it } from "vitest";
import { notMac } from "../public/beta-page/logic.js";
import page from "../public/beta.html?raw";

// Card CZ (Jason "lgtm", 22:19 JST 12-02): Windows and Linux get "Email me the link" in place of
// Download, and a line above the form says myPod is a Mac app. The Mac page does not change.

const ua = {
  windows: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36",
  linux: "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36",
  ubuntuFirefox: "Mozilla/5.0 (X11; Ubuntu; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0",
  chromebook: "Mozilla/5.0 (X11; CrOS x86_64 14541.0.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36",
  mac: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15",
  iphone: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1",
  android: "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36",
};

describe("the platform test", () => {
  it("is true for Windows, Linux and ChromeOS computers", () => {
    for (const u of [ua.windows, ua.linux, ua.ubuntuFirefox, ua.chromebook]) expect(notMac(u, undefined), u).toBe(true);
    expect(notMac("", "Windows")).toBe(true);
    expect(notMac("", "Linux")).toBe(true);
  });

  it("is false for a Mac, a phone, a tablet and anything unknown (they get the Mac page)", () => {
    for (const u of [ua.mac, ua.iphone, ua.android, "", "SomeBot/1.0"]) expect(notMac(u, undefined), u).toBe(false);
    expect(notMac(ua.windows, "macOS")).toBe(false);
    expect(notMac(5, null)).toBe(false);
    expect(notMac(undefined, undefined)).toBe(false);
  });
});

describe("the page", () => {
  it("has the line directly above the row with the form, and links its style file", () => {
    expect(page).toContain('<p class="macnote"><b>myPod is a Mac app.</b> We’ll email you the link, so you can open it on your Mac.</p>\n  <div class="row">');
    expect(page).toContain('<link rel="stylesheet" href="beta-page/platform.css">');
  });
});
