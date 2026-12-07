/// <reference types="vite/client" />
import { describe, expect, it } from "vitest";
import { fromBuy, fromConfirm, fromPeek, fromStart, joinFirst, opened, screen, stripeURL } from "../public/activate/logic.js";
import joinHTML from "../public/join/index.html?raw";

const words = (s: ReturnType<typeof screen>) => [s.title, ...s.lines.map((l) => l.map((p) => (p === "@" ? s.email : p)).join(""))];

describe("activation page (card BX)", () => {
  it("opens the email step from the app and the confirm step from the mail, and nothing else", () => {
    const code = "A".repeat(43);
    expect(opened(`?d=${code}`)).toEqual({ code });
    expect(opened(`?c=${code}`)).toEqual({ token: code });
    expect(opened("?d=short")).toEqual({});
    expect(opened(`?d=${code}<script>`)).toEqual({});
    expect(opened("")).toEqual({});
  });

  it("shows the card words for each answer to the email step", () => {
    expect(words(screen("email"))).toEqual(["Join the myPod beta", "Type your email. We’ll send you a link.", "Click it, and myPod opens up."]);
    expect(words(fromStart({ state: "waiting", email: "sam@example.com", mail: 1, code: "x" }, "Sam@example.com")))
      .toEqual(["Check your mail", "We sent a link to sam@example.com.", "Click it to finish. It works for 1 hour."]);
    expect(words(fromStart({ state: "full" }, "sam@example.com")))
      .toEqual(["The beta is full", "Thanks! We saved sam@example.com.", "We’ll write to you when a spot opens."]);
    expect(words(fromStart({ state: "busy" }, "a@b.co"))).toEqual(["Mail is busy", "Many people are joining.", "Please try again later."]);
    expect(fromStart({ state: "off" }, "a@b.co").kind).toBe("off");
    expect(fromStart({ state: "active" }, "a@b.co").kind).toBe("done");
    expect(words(fromStart({ error: "code" }, "a@b.co"))).toEqual(["This page has expired", "No problem. Open myPod and", "choose “Open browser again”."]);
    expect(fromStart({ error: "email" }, "a@b.co").kind).toBe("email");
    for (const answer of [null, { error: "bot" }, { state: "locked" }]) {
      expect(words(fromStart(answer, "a@b.co"))).toEqual(["That didn’t work", "No problem, it happens."]);
    }
  });

  it("never confirms on open: peek shows the Confirm step, and the press shows the result", () => {
    expect(words(fromPeek({ email: "sam@example.com" }))).toEqual(["One more click", "Confirm sam@example.com", "to start the myPod beta."]);
    expect(words(fromPeek({ result: "expired" }))).toEqual(["This link has expired", "No problem. Open myPod and", "choose “Send again”."]);
    expect(fromPeek(null).kind).toBe("error");
    expect(words(fromConfirm({ result: "ok" }, "sam@example.com"))).toEqual(["You’re in", "Go back to myPod.", "It’s ready for you. You can close this tab."]);
    expect(words(fromConfirm({ result: "macs" }, "sam@example.com")))
      .toEqual(["Two Macs already", "This email already runs myPod on two Macs.", "Write to us at feedback@getmypod.app"]);
    expect(words(fromConfirm({ result: "off" }, "s@e.co"))).toEqual(["Activation is off", "Write to us at", "feedback@getmypod.app"]);
    expect(fromConfirm({ result: "full" }, "s@e.co").kind).toBe("full");
    expect(fromConfirm({ result: "expired" }, "s@e.co").kind).toBe("linkExpired");
    expect(fromConfirm(null, "s@e.co").kind).toBe("error");
  });
});

describe("Join myPod page (/join/)", () => {
  it("has the Join words (words-v1.md), and every problem is the one \"That didn't work\" state", () => {
    expect(words(screen("buy", "", true))).toEqual(["Join myPod", "Keep the music going.", "No ads, no feed, only music."]);
    expect(words(screen("email", "", true))).toEqual(["Sign in", "Type the email you paid with."]);
    expect(words(fromStart({ state: "waiting", email: "sam@example.com" }, "sam@example.com", true)))
      .toEqual(["Check your mail", "We sent a link to sam@example.com.", "Click it to sign in. It works for 1 hour."]);
    expect(words(fromPeek({ email: "sam@example.com" }, true))).toEqual(["Almost there", "Sign in as sam@example.com", "to use myPod on your Mac."]);
    expect(fromConfirm({ result: "ok" }, "sam@example.com", true).kind).toBe("done");  // page.js goes on to /thanks?in=1
    const problem = ["That didn’t work", "No problem, it happens.", "Go back to myPod and try again."];
    for (const s of [fromConfirm({ result: "macs", paid: false }, "s@e.co", true), fromConfirm({ result: "expired" }, "s@e.co", true),
      fromConfirm({ result: "off" }, "s@e.co", true), fromConfirm(null, "s@e.co", true), fromPeek({ result: "expired" }, true),
      fromStart({ error: "sales" }, "a@b.co", true), fromStart({ state: "off" }, "a@b.co", true), fromStart({ state: "busy" }, "a@b.co", true),
      fromStart({ error: "code" }, "a@b.co", true), fromStart(null, "a@b.co", true), screen("pageExpired", "", true)]) {
      expect(words(s)).toEqual(problem);
      expect(s.kind).toBe("error");
    }
    expect(words(screen("email"))[0]).toBe("Join the myPod beta");  // /activate/ keeps its words
    expect(words(fromConfirm({ result: "macs", paid: false }, "s@e.co"))[0]).toBe("Two Macs already");
    expect(words(fromConfirm({ result: "ok" }, "s@e.co"))[0]).toBe("You’re in");
  });

  it("goes only to Stripe's own pages", () => {
    expect(stripeURL({ url: "https://checkout.stripe.com/c/pay/cs_live_x" })).toBe("https://checkout.stripe.com/c/pay/cs_live_x");
    for (const url of ["https://evil.example/pay", "javascript:alert(1)", "http://checkout.stripe.com/x", 5, null]) expect(stripeURL({ url })).toBeNull();
    expect(stripeURL(null)).toBeNull();
  });

  it("Stripe's back link opens the page with the code this tab kept, and only then", () => {
    const code = "B".repeat(43);
    expect(opened("?back=1", code)).toEqual({ code });
    expect(opened("?back=1", null)).toEqual({});
    expect(opened("?back=1", "short")).toEqual({});
    expect(opened("", code)).toEqual({});
    expect(opened(`?d=${"C".repeat(43)}`, code)).toEqual({ code: "C".repeat(43) });
  });

  it("opens at Buy; at Sign in with signin=1 or Stripe's back link after an email; at Almost there from the mail", () => {
    const code = "D".repeat(43);
    expect(joinFirst({}, "")).toBe("buy");  // a website visitor: a plain purchase
    expect(joinFirst({ code }, `?d=${code}`)).toBe("buy");
    expect(joinFirst({ code }, `?d=${code}&signin=1`)).toBe("email");
    expect(joinFirst({}, "?signin=1")).toBe("email");
    expect(joinFirst({ code }, "?back=1", "sam@example.com")).toBe("email");
    expect(joinFirst({ code }, "?back=1", null)).toBe("buy");
    expect(joinFirst({ token: code }, "?signin=1")).toBe("peek");
    expect(joinFirst({}, "?problem=1")).toBe("error");  // Codex: the ticket page's problem is never a new Buy
    expect(opened(`?d=${code}&signin=1`)).toEqual({ code });
  });

  it("Buy goes only to Stripe's own pages; a joined Mac goes to the ticket page; anything else is the one problem", () => {
    expect(fromBuy({ url: "https://checkout.stripe.com/c/pay/cs_live_x", code: "x" })).toEqual({ url: "https://checkout.stripe.com/c/pay/cs_live_x" });
    expect(fromBuy({ state: "active", code: "x" })).toMatchObject({ kind: "done" });
    for (const answer of [{ url: "https://evil.example/pay" }, { error: "busy" }, { error: "code" }, { error: "sales" }, null]) {
      expect(fromBuy(answer)).toMatchObject({ kind: "error", title: "That didn’t work" });
    }
  });

  it("has the Buy words in its HTML (the price lives on the site), its own dark look, and the activation page's script", () => {
    expect(joinHTML).toContain('<span id="buy-label">Buy myPod · $29.99</span><span id="buy-note">Pay once. Up to 3 Macs. No password.</span><span id="signin-ask">Already bought it?</span>');
    expect(joinHTML).toContain('<script type="module" src="/activate/page.js"></script>');
    expect(joinHTML).toContain('<link rel="stylesheet" href="/join/join.css">');
    expect(joinHTML).toContain('<img class="dev" src="/color-black.png"');  // the launch page's picture, no new file
  });
});
