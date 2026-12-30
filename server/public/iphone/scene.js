const stage = document.getElementById("stage"), film = document.getElementById("film"), bar = document.getElementById("bar"), sheet = document.querySelector(".qa");
const texts = [...stage.querySelectorAll(".t")], shows = [...stage.querySelectorAll("[data-v]")];
const still = matchMedia("(prefers-reduced-motion:reduce)").matches;
const N = texts.length;
let now = -1, unit = 1;

// The sideways iPhone is as wide as the page allows.
const fit = () => {
  const h = stage.querySelector(".phone").offsetHeight, W = innerWidth, H = stage.offsetHeight, tall = W <= 760 || W <= H;
  stage.style.setProperty("--kw", Math.min((tall ? W * .93 : W * .56) / h, (H * (tall ? .56 : .48)) / (h * .49)).toFixed(4));
  unit = H * parseFloat(getComputedStyle(film).getPropertyValue("--u")) / 100;
};
const load = (v) => { if (v?.dataset.src) { v.src = v.dataset.src; delete v.dataset.src; } };

// One state for each step. The CSS moves everything from one state to the next in a single timed move.
const scene = (i) => {
  if (i === now) return;
  now = i; stage.dataset.s = i;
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
    else if (!on) s.wait = setTimeout(() => { s.pause(); s.currentTime = 0; }, 700);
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
const W = [["black", "Black", "#2a2a2c"], ["silver", "Silver", "#cfd1d6"], ["red", "Red", "#a3121d"], ["burgundy", "Burgundy", "#5d1a28"], ["midnight", "Midnight", "#27313f"], ["deep-blue", "Deep Blue", "#323c5e"], ["cosmic-orange", "Cosmic Orange", "#c0661f"]];
const wheel = document.querySelector(".wh"), dots = document.querySelector(".dots");
if (dots) {
dots.innerHTML = W.map(([, n], i) => `<button type="button" aria-label="${n}" aria-pressed="${!i}"></button>`).join("");
W.forEach(([, , c], i) => dots.children[i].style.setProperty("--c", c));
[...dots.children].forEach((b, i) => b.onclick = () => {
  [...dots.children].forEach((d) => d.setAttribute("aria-pressed", d === b));
  wheel.src = `/iphone/img/wh-${W[i][0]}.webp`; document.getElementById("wn").textContent = W[i][1];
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
addEventListener("load", () => setTimeout(() => shows.forEach(load), 600));
// Past the last scene the bar leaves with the page, so the text never slides under it.
if (!sheet) addEventListener("scroll", () => { bar.style.transform = `translateY(${-Math.max(0, scrollY - last())}px)`; }, { passive: true });
