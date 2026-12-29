// CLA-175: the "myPod is yours" mail (card CN, Jason OK 02:59 JST 11-24), with the paid flow build's
// words (words-v1.md): the button "Open myPod" goes to the ticket page with the purchase's key in the
// #fragment (never sent to a server; our mail events send PostHog only the path), and the lines say the
// email it was paid with. The Mac count comes from PAID_MACS. The images are our own files at getmypod.app/mail/.
import type { SendMail } from "./mailer";
import { pageReserve } from "./pagemail";
import type { PaidMailer } from "./stripehook";

/**
 * The button: the ticket page "It's yours". With the key (OPEN_KEY on) its Open myPod joins this Mac.
 * `?in=1` stays with the key: when a mail program or the click tracking drops the # part, the page
 * still says "It's yours", as with the key off, and never "That didn't work" (#1486).
 */
export function paidLink(key: string | null) {
  return `https://getmypod.app/thanks?in=1${key ? `#k=${key}` : ""}`;
}

const escape = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

export function paidMail(macs: number, email: string, key: string | null) {
  const n = String(Math.max(1, Math.floor(macs)));
  const link = paidLink(key);
  return {
    subject: "myPod is yours",
    text: "YOUR MYPOD TICKET\n\nThank you! It’s yours.\nOn up to " + n + " Macs.\n\nOpen myPod: " + link + "\n\n" +
      "You paid with " + email + ".\nNot on your Mac yet? The button gets you the download first.\n\n" +
      "Questions? Just reply to this mail.\nmyPod by Cappy · © 2026 CappyAI Ltd",
    html: `<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light dark"><meta name="supported-color-schemes" content="light dark"><style>:root{color-scheme:light dark;supported-color-schemes:light dark}@media (prefers-color-scheme: dark){.pg{background:#1b1f24!important}.tx{color:#a7b1bb!important}.ft{color:#7a838d!important}.lt{color:#f1f3f5!important}.sx{color:#c9d1d9!important}.tk{box-shadow:none!important}}@media (max-width:480px){.cl{width:92px!important}.cl img{width:84px!important;height:84px!important}.cm{padding:20px 16px!important}.h{font-size:25px!important}.cr{width:40px!important;font-size:9px!important;letter-spacing:.5px!important}.bn{padding:0 16px!important}.bn a{font-size:15px!important}.cl{width:80px!important}.cl img{width:72px!important;height:72px!important}.pd{padding:28px 14px 22px!important}}</style></head><body class="pg" style="margin:0;padding:0;background:#e8eef4"><table class="pg" role="presentation" width="100%" cellspacing="0" cellpadding="0" bgcolor="#e8eef4" style="background:#e8eef4"><tr><td class="pd" align="center" style="padding:32px 40px 28px;text-align:center;font-family:-apple-system,BlinkMacSystemFont,'Helvetica Neue',Helvetica,Arial,sans-serif"><table role="presentation" cellspacing="0" cellpadding="0" align="center" style="margin:0 auto 24px"><tr><td style="vertical-align:middle;padding-right:8px"><img src="https://getmypod.app/mail/mypod-logo.png" width="28" height="28" alt="" style="display:block;border:0;width:28px;height:28px"></td><td class="lt" style="vertical-align:middle;font-family:-apple-system,BlinkMacSystemFont,'Helvetica Neue',Helvetica,Arial,sans-serif;font-size:18px;font-weight:bold;letter-spacing:-0.3px;color:#1b1f24">myPod</td></tr></table><table class="tk" role="presentation" cellspacing="0" cellpadding="0" align="center" style="width:100%;max-width:470px;margin:0 auto;border-collapse:separate;border-radius:16px;background:#fbf8f1;box-shadow:0 10px 28px rgba(20,40,70,.18)"><tr><td class="cl" width="132" bgcolor="#e1ecf9" style="width:132px;background:#e1ecf9;border-radius:16px 0 0 16px;border-right:2px dashed #cfc6b3;text-align:center;vertical-align:middle"><img src="https://getmypod.app/mail/cappy-boba-240.png" width="108" height="108" alt="Cappy" style="display:inline-block;border:0;width:108px;height:108px"></td><td class="cm" style="padding:26px 24px;text-align:left;vertical-align:middle;font-family:-apple-system,BlinkMacSystemFont,'Helvetica Neue',Helvetica,Arial,sans-serif"><div style="font-size:11px;font-weight:bold;letter-spacing:2px;color:#2a76d8;margin:0 0 8px">YOUR MYPOD TICKET</div><div class="h" style="font-size:30px;line-height:1.05;font-weight:bold;letter-spacing:-0.6px;color:#1b1f24;margin:0 0 8px">Thank you!<br>It’s yours.</div><div style="font-size:15px;line-height:1.45;color:#5d6772;margin:0 0 18px">On up to ${n} Macs.</div><table role="presentation" cellspacing="0" cellpadding="0"><tr><td class="bn" bgcolor="#1f6fd1" style="height:42px;padding:0 22px;white-space:nowrap;border-radius:21px;background:#1f6fd1"><a href="${escape(link)}" style="display:inline-block;line-height:42px;color:#ffffff;font-weight:bold;font-size:16px;text-decoration:none;white-space:nowrap">Open myPod</a></td></tr></table></td><td class="cr" width="58" bgcolor="#2a76d8" style="width:58px;background:#2a76d8;border-radius:0 16px 16px 0;border-left:2px dashed #cfc6b3;text-align:center;vertical-align:middle;font-family:-apple-system,BlinkMacSystemFont,'Helvetica Neue',Helvetica,Arial,sans-serif;font-size:11px;font-weight:bold;letter-spacing:1.5px;line-height:1.7;color:#ffffff">ADMIT<br>·<br>${n}<br>MACS<div style="width:30px;margin:12px auto 0"><div style="height:3px;line-height:3px;font-size:0;background:#ffffff">&nbsp;</div><div style="height:1px;line-height:1px;font-size:0;background:#2a76d8">&nbsp;</div><div style="height:2px;line-height:2px;font-size:0;background:#ffffff">&nbsp;</div><div style="height:1px;line-height:1px;font-size:0;background:#2a76d8">&nbsp;</div><div style="height:1px;line-height:1px;font-size:0;background:#ffffff">&nbsp;</div><div style="height:3px;line-height:3px;font-size:0;background:#2a76d8">&nbsp;</div><div style="height:1px;line-height:1px;font-size:0;background:#ffffff">&nbsp;</div><div style="height:2px;line-height:2px;font-size:0;background:#2a76d8">&nbsp;</div><div style="height:2px;line-height:2px;font-size:0;background:#ffffff">&nbsp;</div><div style="height:1px;line-height:1px;font-size:0;background:#2a76d8">&nbsp;</div><div style="height:1px;line-height:1px;font-size:0;background:#ffffff">&nbsp;</div><div style="height:2px;line-height:2px;font-size:0;background:#2a76d8">&nbsp;</div><div style="height:3px;line-height:3px;font-size:0;background:#ffffff">&nbsp;</div><div style="height:1px;line-height:1px;font-size:0;background:#2a76d8">&nbsp;</div><div style="height:1px;line-height:1px;font-size:0;background:#ffffff">&nbsp;</div><div style="height:2px;line-height:2px;font-size:0;background:#2a76d8">&nbsp;</div></div></td></tr></table><div class="sx" style="margin:28px auto 0;max-width:470px;font-size:16px;line-height:1.5;color:#2c333a">You paid with <b>${escape(email)}</b>.<br>Not on your Mac yet? The button gets you the download first.</div><div class="ft" style="font-size:12px;line-height:1.6;color:#8a949e;margin:26px 0 0">Questions? Just reply to this mail.<br>myPod by Cappy · © 2026 CappyAI Ltd</div></td></tr></table></body></html>`,
  };
}

/** Shares the page mails' day count and stops where they stop (MAIL_DAY - pageReserve). */
export function paidMailer(db: D1Database, send: SendMail, perDay: number, macs: number, now: () => number): PaidMailer {
  return {
    async send(to, key) {
      const date = new Date(now()).toISOString().slice(0, 10);
      const slot = await db.prepare(
        "INSERT INTO mail_days (day, sent) VALUES (?, 1) ON CONFLICT (day) DO UPDATE SET sent = sent + 1 WHERE sent < ? RETURNING sent",
      ).bind(date, perDay - pageReserve).first<{ sent: number }>();
      if (!slot) return "busy";
      return (await send({ to, ...paidMail(macs, to, key), tag: "paid" })) ? "sent" : "busy";
    },
  };
}
