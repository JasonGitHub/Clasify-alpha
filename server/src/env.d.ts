declare namespace Cloudflare {
  interface Env {
    DB: D1Database;
    CAP: string;
    /** Paid flow PR 3: "1" stops NEW free beta seats (launch). Seat accounts and their Macs keep working. */
    STOP_SEATS?: string;
    /** Paid flow build: "1" turns on the "Open myPod" key (src/openkey.ts). Needs OPEN_KEY_SECRET too. */
    OPEN_KEY?: string;
    /** The Worker secret that makes each purchase's key (an HMAC). Never in the repo. */
    OPEN_KEY_SECRET?: string;
    /** POST /v1/key tries an hour per network and per Mac. */
    KEY_HOUR: string;
    /** Join myPod: page tries an hour per network and per Mac, counted before the email is looked at. */
    JOIN_HOUR: string;
    MACS: string;
    /** CLA-175: the Mac limit of a paid account. MACS stays the limit of a beta seat. */
    PAID_MACS: string;
    /** CLA-133: a 3rd Mac may replace the least used one SWAPS times in SWAP_DAYS days per account. */
    SWAPS: string;
    SWAP_DAYS: string;
    /** Link mails a day; Resend's free plan allows 100 for the whole account. */
    MAIL_DAY: string;
    /** Link mails per address and per device: an hour, and a day. */
    MAIL_HOUR: string;
    MAIL_DAY_EACH: string;
    /** CLA-172: waitlist tries a day from the beta page, all addresses together. */
    WAIT_DAY: string;
    /** CLA-172: "Email me the link" mails a day, all addresses together. */
    LINK_DAY: string;
    /** The Origin of the activation page; its path is /activate/. Default https://getmypod.app. */
    PAGE_ORIGIN?: string;
    /** Worker secrets that Jason adds. Never in the repo. */
    TURNSTILE_SECRET?: string;
    RESEND_KEY?: string;
    /** CLA-175: Stripe's restricted key (Checkout sessions: write and read). A Worker secret. */
    STRIPE_KEY?: string;
    /** CLA-175: the Stripe price ID of myPod. A plain setting. None: Buy answers "sales". */
    STRIPE_PRICE?: string;
    /** CLA-175: the signing secret of Stripe's webhook (whsec_...). A Worker secret. */
    STRIPE_WEBHOOK_SECRET?: string;
    /** CLA-175: "thank you" page checks an hour per network. */
    BOUGHT_HOUR: string;
    /** CLA-175: Buy presses (new payment pages) an hour per network. */
    BUY_HOUR: string;
    /** CLA-175: the stop-sales switch. Only "1" makes new payment pages; anything else: Buy answers "sales". */
    SALES?: string;
    ALERT_TO?: string;
    /** PostHog's project key for the website's events (project "myPod", the app's key). A Worker
     * secret that Jason adds. None, or the test server: nothing is sent (src/siteevents.ts). */
    POSTHOG_KEY?: string;
    /** The signing secret (whsec_...) of Resend's webhook to /v1/resend-hook. A Worker secret that
     * Jason adds. None: the route answers 503 and sends nothing (src/mailevents.ts). */
    RESEND_WEBHOOK_SECRET?: string;
    /** The website's PostHog events a day, all together. Unset: 30000. */
    SITE_EVENTS_DAY?: string;
    /** CLA-172: "1" only on the test server (wrangler env "test"): noindex on every answer. */
    TEST_SERVER?: string;
    /** CLA-172: the host the test Turnstile key answers with. Read only when TEST_SERVER is "1". */
    TURNSTILE_HOST?: string;
    /** CLA-172: the test server's stand-in beta build when there is no feed. Read only when TEST_SERVER is "1". */
    TEST_BUILD?: string;
    /** CLA-175: "1" serves the launch page at "/" (live since Jason's OK, 21:54 JST 12-06, and the test server). */
    LAUNCH_PAGE?: string;
    /** Launch: "1" makes the launch page's and the ticket page's Download give the launch build (src/launchfeed.ts). */
    LAUNCH_FEED?: string;
    /** The static files. The test server runs the Worker first for every path; live only for "/". */
    ASSETS?: Fetcher;
  }
}
type Env = Cloudflare.Env;
