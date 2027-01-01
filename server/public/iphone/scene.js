const stage = document.getElementById("stage"), film = document.getElementById("film"), bar = document.getElementById("bar"), sheet = document.querySelector(".qa");
const texts = [...stage.querySelectorAll(".t")], shows = [...stage.querySelectorAll("[data-v]")];
const still = matchMedia("(prefers-reduced-motion:reduce)").matches;
const N = texts.length, rich = stage.classList.contains("rich");
let now = -1, unit = 1;

// The sideways iPhone is as wide as the page allows.
const fit = () => {
  const h = stage.querySelector(".spot:not(.o) .phone").offsetHeight, W = innerWidth, H = stage.offsetHeight, tall = W <= 760 || W <= H;
  stage.style.setProperty("--kw", Math.min((tall ? W * .93 : W * (rich ? .7 : .56)) / h, (H * (tall ? .56 : rich ? .6 : .48)) / (h * .49), rich && !tall ? 1.14 : 9).toFixed(4));
  // one point of the iPhone Duo, at the same scale as the sideways iPhone
  if (rich) stage.style.setProperty("--d", Math.min(h * stage.style.getPropertyValue("--kw") * .001096, W * .93 / 991, H * .6 / 709).toFixed(4) + "px");
  unit = H * parseFloat(getComputedStyle(film).getPropertyValue("--u")) / 100;
};
// The step, the one before and the one after have their clip ready. Until a clip has a frame, its first picture stands in the same place.
const load = (v) => { if (v.dataset.src) { v.preload = "auto"; v.src = v.dataset.src; delete v.dataset.src; } };
for (const v of shows) if (v.poster) { v.style.background = `url("${v.poster}") center/cover`; const i = new Image(); i.src = v.poster; i.decode().catch(() => {}); }

// One state for each step. The CSS moves everything from one state to the next in a single timed move.
const scene = (i) => {
  if (i === now) return;
  stage.dataset.f = now; now = i; stage.dataset.s = i;
  stage.style.setProperty("--p", (i / (N - 1)).toFixed(3));
  texts.forEach((t, n) => {
    t.classList.toggle("on", n === i); t.classList.toggle("past", n < i); t.classList.toggle("next", n === i + 1); t.classList.toggle("wait", n > i + 1);
    t.inert = n !== i && n !== i + 1;
  });
  for (const s of shows) {
    const ids = s.dataset.v.split(" ").map(Number), on = ids.includes(i);
    s.classList.toggle("on", on);
    if (s.tagName !== "VIDEO") continue;
    if (Math.abs(ids[0] - i) < 2) load(s);
    clearTimeout(s.wait);
    if (on && !still) s.wait = setTimeout(() => s.play().catch(() => {}), 350);
    else if (!on) s.wait = setTimeout(() => { s.pause(); s.currentTime = 0; }, 1300);
  }
  dark();
};
const dark = () => bar.classList.toggle("dark", sheet ? sheet.getBoundingClientRect().top < 40 : now >= 5);

// One push of the wheel, one swipe or one key moves one step. The stage is pinned, so the scroll position only follows along.
const last = () => (N - 1) * unit, inside = () => scrollY <= last() + unit * .11;
const free = (d) => still || !inside() || (d > 0 ? now === N - 1 : now === 0);
let moved = -1e4, ours = 0;
const put = () => { if (inside() && Math.abs(scrollY - now * unit) > 1) { ours = performance.now(); scrollTo({ top: now * unit, behavior: "instant" }); } };
const step = (d) => { moved = performance.now(); scene(Math.max(0, Math.min(N - 1, now + d))); put(); };

// A trackpad keeps sending ever smaller events after the fingers lift. They belong to the same push and move nothing.
let before = -1e4, prev = 0, sign = 0, spent = false, sum = 0, low = 0, peak = 0;
addEventListener("wheel", (e) => {
  if (still || e.ctrlKey || Math.abs(e.deltaX) > Math.abs(e.deltaY) || !e.deltaY) return;
  const t = performance.now(), d = Math.sign(e.deltaY), px = Math.abs(e.deltaY) * (e.deltaMode === 1 ? 30 : e.deltaMode === 2 ? innerHeight : 1), gap = t - before, since = t - moved;
  const fresh = d !== sign || gap > 420 || (gap > 160 && px >= prev)
    || (since > 380 && px > low * 1.8 + 6)                     // a second push while the first one fades
    || (since > 900 && px >= 4 && px >= peak * .6);            // a hand that simply keeps on scrolling
  if (fresh) { spent = false; sum = 0; low = peak = px; }
  before = t; prev = px; sign = d;
  if (px >= peak) low = peak = px; else low = Math.min(low, px);
  if (!inside()) { spent = true; return; }
  if (!spent && free(d)) return;
  if (e.cancelable) e.preventDefault();
  if (spent) return;
  sum += px; if (sum < 4) return;
  spent = true; low = peak = px; step(d);
}, { passive: false });

let finger = null;
addEventListener("touchstart", (e) => { finger = e.touches.length === 1 ? { y: e.touches[0].clientY, x: e.touches[0].clientX, mode: "" } : null; }, { passive: true });
addEventListener("touchmove", (e) => {
  if (!finger || e.touches.length > 1) return;
  const y = finger.y - e.touches[0].clientY, x = finger.x - e.touches[0].clientX;
  if (!finger.mode) { if (Math.abs(y) < 2 && Math.abs(x) < 2) return; finger.mode = free(Math.sign(y)) || Math.abs(x) > Math.abs(y) ? "page" : "step"; }
  if (finger.mode === "page") return;
  if (e.cancelable) e.preventDefault();
  if (finger.mode === "step" && Math.abs(y) > 24) { finger.mode = "done"; step(Math.sign(y)); }
}, { passive: false });

addEventListener("keydown", (e) => {
  const d = e.key === "ArrowDown" || e.key === "PageDown" || (e.key === " " && !e.shiftKey) ? 1 : e.key === "ArrowUp" || e.key === "PageUp" || (e.key === " " && e.shiftKey) ? -1 : 0;
  if (!d || e.metaKey || e.ctrlKey || e.altKey || free(d) || (e.key === " " && e.target.closest("button,a,summary,input"))) return;
  e.preventDefault(); if (!e.repeat || performance.now() - moved > 900) step(d);
});

// The scroll bar, Home, End and links still work: the nearest step shows.
let idle = 0;
addEventListener("scroll", () => {
  dark(); const t = performance.now();
  if (t - ours > 100 && t - before > 250) scene(Math.max(0, Math.min(N - 1, Math.round(scrollY / unit))));
  clearTimeout(idle); if (!still) idle = setTimeout(put, 200);  // reduced motion: the page scrolls by itself, with no snap
}, { passive: true });
texts.forEach((t, i) => t.addEventListener("click", () => { if (i === now + 1) step(1); }));
// the metal bodies in Settings > Body
const W = [["silver-black", "Silver Black", "linear-gradient(135deg,#d3d4d7 50%,#202123 50%)"], ["black", "Black", "linear-gradient(#6d6f74,#3b3c3f)"], ["silver", "Silver", "linear-gradient(#f4f4f5,#c0c1c4)"], ["custom", "Mix your own", "var(--wc)"]];
const wheel = document.querySelector("[data-v] .bd"), dots = document.querySelector(".dots");
if (dots) {
dots.innerHTML = W.map(([, n], i) => `<button type="button" aria-label="${n}" aria-pressed="${!i}"></button>`).join("");
W.forEach(([, , c], i) => dots.children[i].style.setProperty("--c", c));
// Phones show one iPhone and a circle for each look; computers show all four, each with its name.
const mine = wheel.parentNode;
const letters = (e) => e.replaceChildren(...[...e.textContent].map((c, l) => {
  if (c === " ") return c;
  const i = document.createElement("i"); i.textContent = c; i.style.setProperty("--l", l); return i;
}));
// Its letters hop one after the other when the wheel gets a new color, and rest in between.
const hop = (wait = 0) => { if (!still) for (const i of stage.querySelectorAll(".o3 .nm i,#wn i")) i.animate({ transform: ["none", "translateY(-6px) rotate(-5deg)", "translateY(1px)", "none"], offset: [0, .4, .75, 1] }, { duration: 560, delay: wait + 40 * i.style.getPropertyValue("--l"), easing: "ease-in-out" }); };
letters(stage.querySelector(".o3 .nm"));
const wear = (i) => {
  [...dots.children].forEach((d, n) => d.setAttribute("aria-pressed", n === i));
  mine.classList.toggle("own", W[i][0] === "custom"); wheel.src = `/iphone/img/b-${W[i][0]}.webp`; const n = document.getElementById("wn"); n.textContent = W[i][1]; n.classList.toggle("own", W[i][0] === "custom"); if (W[i][0] === "custom") { letters(n); hop(); }
};
[...dots.children].forEach((b, i) => b.onclick = () => wear(i));
// The Custom iPhone goes through the pairs that look best (wheel as lightness, chroma, hue; body: 0 silver, 1 black,
// 2 Invisible). Each step swaps one part, the wheel or the body. Only while the row shows. The wheel's color moves
// along the hues, so it stays clean between two colors and never turns grey.
// These are colors people mix, so none of the finished bodies is in the loop.
const BLUE = [.52, .178, 261], ORANGE = [.585, .152, 45], RED = [.53, .198, 28];
const L = [[BLUE, 0], [ORANGE, 0], [ORANGE, 1], [RED, 1], [RED, 2], [BLUE, 2]];
let since = 0, look = 0, from = BLUE, c = BLUE, t0 = 0;
if (!still) requestAnimationFrame(function turn(t) {
  if (now !== 7) since = 0; else if (!since) { since = t; hop(900); }
  const i = since ? Math.floor((t - since) / 2800) % L.length : 0;
  if (i !== look) { if (since && L[i][0] !== L[look][0]) hop(); look = i; from = c; t0 = t; stage.dataset.b = L[i][1]; }
  const to = L[look][0];
  if (c !== to) {
    const p = Math.min(1, (t - t0) / 1100), e = p * p * (3 - 2 * p), h = (to[2] - from[2] + 540) % 360 - 180;
    c = p < 1 ? [from[0] + (to[0] - from[0]) * e, from[1] + (to[1] - from[1]) * e, from[2] + h * e] : to;
    stage.style.setProperty("--wh", c[2].toFixed(1)); stage.style.setProperty("--wc", `oklch(${c.map((v) => v.toFixed(4)).join(" ")})`);
  }
  requestAnimationFrame(turn);
});
}
// The guide: pick the computer and the way, and the steps change in place.
const pick = document.querySelector(".pick");
if (pick) {
  let c = /Windows/.test(navigator.userAgent) ? "win" : "mac", h = "cable";
  const set = () => {
    stage.dataset.w = `${h}-${c}`;
    for (const v of stage.querySelectorAll(".v")) v.hidden = v.dataset.w !== stage.dataset.w;
    for (const b of pick.querySelectorAll("button")) b.setAttribute("aria-pressed", String((b.dataset.c ?? b.dataset.h) === (b.dataset.c ? c : h)));
  };
  for (const b of pick.querySelectorAll("button")) b.onclick = () => { if (b.dataset.c) c = b.dataset.c; else h = b.dataset.h; set(); };
  set();
}
addEventListener("resize", () => { stage.classList.add("set"); fit(); put(); void stage.offsetWidth; stage.classList.remove("set"); });
document.querySelector(".get").onclick = (e) => {
  e.preventDefault(); const end = document.getElementById("end");
  scene(N - 1); put(); if (end) scrollTo({ top: end.offsetTop, behavior: still ? "auto" : "smooth" });
};
stage.classList.add("set"); fit(); scene(Math.max(0, Math.min(N - 1, Math.round(scrollY / unit)))); void stage.offsetWidth; stage.classList.remove("set");
// Past the last scene the bar leaves with the page, so the text never slides under it.
if (!sheet) addEventListener("scroll", () => { bar.style.transform = `translateY(${-Math.max(0, scrollY - last())}px)`; }, { passive: true });
