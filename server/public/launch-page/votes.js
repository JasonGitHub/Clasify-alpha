// The launch page's "What's next" votes: the same rules and the same server (/v1/votes, /v1/vote) as
// the beta page (beta-page/page.js), so both pages count into one total. The logic is beta-page/logic.js;
// this file only wires the cards. The bot check's script loads (wire.js) only at the first vote.
import { apiBase, colorFrom, colorStore, humanWait, parseShares, ranked, siteKey, topWords, voteItems, voteKept, voteState,
  votedFrom, votesStore, voteWords, withLimit, withVote } from "../beta-page/logic.js";
import { loadTurnstile } from "./wire.js";

const api = apiBase(location.hostname);

/**
 * A fresh Turnstile token for one vote, or null (no script, an error, or no answer in `humanWait`).
 * @param {(box: HTMLElement) => void} place
 * @returns {Promise<string | null>}
 */
async function human(place) {
  if (!(await withLimit(loadTurnstile(), 10_000, false))) return null;
  const w = /** @type {any} */ (window).turnstile;
  if (!w) return null;
  const box = document.createElement("div");
  box.className = "ts";
  place(box);
  /** @type {Promise<string | null>} */
  const token = new Promise((resolve) => {
    try {
      w.render(box, { sitekey: siteKey(location.hostname), appearance: "interaction-only",
        callback: resolve, "error-callback": () => resolve(null), "expired-callback": () => resolve(null) });
    } catch {
      resolve(null);
    }
  });
  const result = await withLimit(token, humanWait, null);
  try { w.remove?.(box); } catch { /* already gone */ }
  box.remove();
  return result;
}

/** POST to our API, or null with no answer in 10 s. */
async function post(/** @type {string} */ path, /** @type {object} */ body) {
  try {
    const r = await fetch(api + path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
      referrerPolicy: "no-referrer", signal: AbortSignal.timeout(10000) });
    return await r.json();
  } catch {
    return null;
  }
}

// One vote per item per browser, kept as on the beta page (the same key, so a vote there shows here).
const store = {
  get() { try { return localStorage.getItem(votesStore); } catch { return null; } },
  set(/** @type {string} */ v) { try { localStorage.setItem(votesStore, v); } catch { /* private mode: it still counts once on the server */ } },
};
const voted = votedFrom(store.get());

const next = document.querySelector(".next");
const cards = /** @type {HTMLElement[]} */ ([...document.querySelectorAll(".next .sc[data-v]")]);
const pageOrder = /** @type {import("../beta-page/logic.js").VoteItem[]} */ (cards.map((c) => c.dataset.v ?? ""));

/** The shares from GET /v1/votes, or null. */
async function loadShares(/** @type {boolean} */ fresh) {
  try {
    const r = await fetch(api + "/v1/votes", { referrerPolicy: "no-referrer", signal: AbortSignal.timeout(5000), cache: fresh ? "no-store" : "default" });
    return r.ok ? parseShares(await r.json()) : null;
  } catch {
    return null;
  }
}

/** The open cards in their share order, the leader marked; the % bars only after this browser voted. */
function rank(/** @type {NonNullable<ReturnType<typeof parseShares>>} */ answer, /** @type {boolean} */ show) {
  const grid = next?.querySelector(".vgrid"), idea = grid?.querySelector(".idea");
  if (!grid) return;
  const { order, top } = ranked(pageOrder, answer);
  for (const item of order) {
    const card = cards[pageOrder.indexOf(item)];
    if (!card) continue;
    grid.insertBefore(card, idea ?? null);
    const sx = card.querySelector(".sx");
    let label = /** @type {HTMLElement | null} */ (card.querySelector(".sl"));
    if (item === top && !label && sx) { label = document.createElement("p"); label.className = "sl"; sx.prepend(label); }
    if (label) {
      label.dataset.was ??= label.textContent ?? "";
      if (item === top) label.textContent = topWords;
      else if (label.dataset.was) label.textContent = label.dataset.was;
      else label.remove();
    }
    const row = /** @type {HTMLElement | null} */ (card.querySelector(".vr"));
    const p = answer.shares.get(item);
    if (!row || p === undefined) continue;
    /** @type {HTMLElement} */ (row.querySelector("i")).style.width = `${p}%`;
    /** @type {HTMLElement} */ (row.querySelector("b")).textContent = `${p}%`;
    row.hidden = !show;
  }
  const note = /** @type {HTMLElement | null | undefined} */ (next?.querySelector(".rk"));
  if (note) note.hidden = false;
}
// An older read never draws over a newer one (the read after a vote must win).
let sharesAsked = 0, sharesDrawn = 0;
async function refreshShares(/** @type {boolean} */ fresh) {
  const n = ++sharesAsked;
  const s = await loadShares(fresh);
  if (!s || n < sharesDrawn) return;
  sharesDrawn = n;
  rank(s, voted.size > 0);
}
refreshShares(false);

// "Which color first?": under More colors once this browser voted for it. One pick, no take-back.
const colors = /** @type {HTMLElement | null} */ (document.querySelector(".next .fu"));
const colorStored = {
  get() { try { return colorFrom(localStorage.getItem(colorStore)); } catch { return null; } },
  set(/** @type {string} */ v) { try { localStorage.setItem(colorStore, v); } catch { /* private mode */ } },
};
function showColors() {
  if (!colors) return;
  colors.hidden = false;
  const kept = colorStored.get();
  for (const t of /** @type {NodeListOf<HTMLElement>} */ (colors.querySelectorAll("button"))) {
    t.classList.toggle("on", t.dataset.c === kept);
    t.setAttribute("aria-pressed", String(t.dataset.c === kept));
  }
}
if (voted.has("more-colors")) showColors();
for (const t of /** @type {HTMLElement[]} */ ([...(colors?.querySelectorAll("button") ?? [])])) {
  t.addEventListener("click", async () => {
    const item = colorFrom(t.dataset.c ?? null);
    if (!item || colorStored.get() || colors?.querySelector(".on")) return;
    t.classList.add("on");
    t.setAttribute("aria-pressed", "true");
    const token = await human((box) => (t.closest(".next") ?? document.body).append(box));
    if (token && voteKept(voteState(await post("/v1/vote", { item, human: token })))) colorStored.set(item);
    else { t.classList.remove("on"); t.setAttribute("aria-pressed", "false"); }
  });
}

// The thumbs-up buttons. The vote shows at once; "ok" or "busy" keeps it, anything else gives it back.
for (const b of /** @type {NodeListOf<HTMLButtonElement>} */ (document.querySelectorAll(".next button.vb"))) {
  const title = b.parentElement?.querySelector("h3")?.textContent ?? "";
  const item = /** @type {Record<string, import("../beta-page/logic.js").VoteItem>} */ (voteItems)[title];
  const label = b.querySelector("span");
  if (!item || !label) continue;
  const show = (/** @type {boolean} */ on) => {
    b.classList.toggle("on", on);
    b.setAttribute("aria-pressed", String(on));
    label.textContent = on ? voteWords.voted : voteWords.idle;
  };
  show(voted.has(item));
  b.addEventListener("click", async () => {
    if (b.classList.contains("on")) return;
    show(true);
    const token = await human((box) => (b.closest(".next") ?? document.body).append(box));
    if (token && voteKept(voteState(await post("/v1/vote", { item, human: token })))) {
      store.set(withVote(store.get(), item));
      voted.add(item);
      if (item === "more-colors") showColors();
      await refreshShares(true);
    } else show(false);
  });
}
