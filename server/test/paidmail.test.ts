/// <reference types="vite/client" />
import { env } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import { paidLink, paidMail, paidMailer } from "../src/paidmail";

// CLA-175: the "myPod is yours" mail (card CN), with the paid flow build's words (words-v1.md).

const files = Object.keys(import.meta.glob("../public/mail/*.png"));
const urls = (s: string) => [...s.matchAll(/https?:\/\/[^\s"'<)]+/g)].map((m) => m[0]);
const key = "K".repeat(42) + "_";

describe("the mail", () => {
  it("says the PAID_MACS number in the text and the HTML, and nothing else changes with it", () => {
    for (const n of [3, 5]) {
      const mail = paidMail(n, "pat@example.com", key);
      expect(mail.subject).toBe("myPod is yours");
      expect(mail.html).toContain(`On up to ${n} Macs.`);
      expect(mail.html).toContain(`ADMIT<br>·<br>${n}<br>MACS`);
      expect(mail.text).toContain(`On up to ${n} Macs.`);
    }
    expect(paidMail(5, "p@e.co", null).html.replaceAll("5", "3")).toBe(paidMail(3, "p@e.co", null).html.replaceAll("5", "3"));
  });

  it("has the words of words-v1.md in both parts; no steps, no early-version line, no price or refund text", () => {
    const { text, html } = paidMail(3, "pat@example.com", key);
    for (const words of ["YOUR MYPOD TICKET", "Thank you!", "It’s yours.", "Open myPod", "Not on your Mac yet? The button gets you the download first.",
      "Questions? Just reply to this mail.", "myPod by Cappy · © 2026 CappyAI Ltd"]) {
      expect(text).toContain(words);
      expect(html).toContain(words);
    }
    expect(text).toContain("You paid with pat@example.com.");
    expect(html).toContain("You paid with <b>pat@example.com</b>.<br>");
    expect(html).toContain(">Open myPod</a>");
    for (const part of [text, html]) expect(part).not.toMatch(/refund|\$|€|£|¥|price|early version|Download myPod|type this email/i);
    expect(paidMail(3, "<b>x</b>@e.co", null).html).toContain("You paid with <b>&lt;b&gt;x&lt;/b&gt;@e.co</b>.");  // escaped
  });

  it("links the ticket page with the key in the #fragment (or ?in=1 with the key off) and our own two images", () => {
    expect(paidLink(key)).toBe(`https://getmypod.app/thanks#k=${key}`);
    expect(paidLink(null)).toBe("https://getmypod.app/thanks?in=1");
    for (const k of [key, null]) {
      const { text, html } = paidMail(3, "pat@example.com", k);
      expect(new Set(urls(html))).toEqual(new Set([paidLink(k), "https://getmypod.app/mail/mypod-logo.png", "https://getmypod.app/mail/cappy-boba-240.png"]));
      expect(urls(text)).toEqual([paidLink(k)]);
    }
    expect(files).toEqual(expect.arrayContaining(["../public/mail/cappy-boba-240.png", "../public/mail/mypod-logo.png"]));
  });
});

describe("the mailer", () => {
  let sent: Record<string, unknown>[];
  beforeEach(async () => {
    sent = [];
    await env.DB.prepare("DELETE FROM mail_days").run();
  });
  const send = async (mail: Record<string, unknown>) => { sent.push(mail); return true; };

  it("sends to the buyer only, with their email and the key", async () => {
    expect(await paidMailer(env.DB, send, 95, 3, () => 0).send("pat@example.com", key)).toBe("sent");
    expect(sent).toEqual([{ to: "pat@example.com", ...paidMail(3, "pat@example.com", key), tag: "paid" }]);
  });

  it("shares the day count and stops where the page mails stop", async () => {
    const mailer = paidMailer(env.DB, send, 42, 3, () => 0);  // 42 - 40 = 2 a day
    expect(await mailer.send("a@example.com", null)).toBe("sent");
    expect(await mailer.send("b@example.com", null)).toBe("sent");
    expect(await mailer.send("c@example.com", null)).toBe("busy");
    expect(await paidMailer(env.DB, async () => false, 95, 3, () => 0).send("d@example.com", null)).toBe("busy");
  });
});
