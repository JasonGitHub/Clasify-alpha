// The "It's yours" confetti (v5, Designer 2's canvas script, as it is): about 46 pieces (fewer on
// narrow screens) burst from the myPod at 42% of its height, flip gently, fall with gravity .2 and
// drag .955 a frame, and fade over the last 1.1 s of 3.8 s; 10 resting pieces fade in at 1.5 s.
// It starts when the page is visible, 150 ms after the device picture has loaded. Reduced motion:
// only the resting pieces. Once per page.

let done = false;

/** Starts the confetti once. */
export function celebrate() {
  if (done) return;
  done = true;
  const cf = document.querySelector(".cf"), cv = /** @type {HTMLCanvasElement | null} */ (document.getElementById("fx"));
  const dev = /** @type {HTMLImageElement | null} */ (document.querySelector(".dev"));
  if (!cf || !cv || !dev) return;
  const rest = () => cf.classList.add("on");
  if (matchMedia("(prefers-reduced-motion: reduce)").matches || !cv.getContext) { rest(); return; }
  let started = false;
  function go() {
    if (started) return; started = true;
    const W = innerWidth, H = innerHeight, dpr = devicePixelRatio || 1, x = cv.getContext("2d");
    if (!x) { rest(); return; }
    cv.width = W * dpr; cv.height = H * dpr; x.scale(dpr, dpr);
    const r = dev.getBoundingClientRect(), ox = r.left + r.width / 2, oy = r.top + r.height * .42;
    const C = [[159, 208, 255], [90, 163, 240], [61, 139, 230], [245, 201, 119], [159, 208, 255], [90, 163, 240]], P = [];
    const s = Math.min(1, W / 1000 + .4), n = Math.round(46 * Math.min(1, W / 900 + .3));
    for (let i = 0; i < n; i++) {
      const a = -Math.PI / 2 + (Math.random() - .5) * Math.PI * .95, v = (9 + Math.random() * 9) * s * Math.sqrt(H / 618);
      P.push({ x: ox + (Math.random() - .5) * r.width * .4, y: oy, vx: Math.cos(a) * v, vy: Math.sin(a) * v,
        w: (14 + Math.random() * 8) * Math.max(.8, s), h: (8 + Math.random() * 4) * Math.max(.8, s), rot: Math.random() * 6.3,
        vr: (Math.random() - .5) * .08, ph: Math.random() * 6.3, sp: .05 + Math.random() * .05, col: C[i % C.length], d: Math.random() * 220 });
    }
    const t0 = performance.now(), T = 3800;
    let last = t0;
    setTimeout(rest, 1500);
    (function f(now) {
      const t = now - t0, k = Math.min(3, (now - last) / 16.67); last = now; x.clearRect(0, 0, W, H);
      const fade = Math.max(0, Math.min(1, (T - t) / 1100));
      for (const p of P) {
        if (t < p.d) continue;
        p.vy += .2 * k; const dr = Math.pow(.955, k); p.vx *= dr; p.vy *= dr; p.ph += p.sp * k;
        p.x += (p.vx + Math.sin(p.ph) * 1.4) * k; p.y += p.vy * k; p.rot += p.vr * k;
        const fl = Math.cos(p.ph * 1.6), sh = .62 + .38 * Math.abs(fl), c = p.col;
        x.globalAlpha = fade * Math.min(1, (t - p.d) / 120);
        x.save(); x.translate(p.x, p.y); x.rotate(p.rot); x.scale(1, Math.max(.28, Math.abs(fl)));
        x.fillStyle = "rgb(" + (c[0] * sh | 0) + "," + (c[1] * sh | 0) + "," + (c[2] * sh | 0) + ")";
        const w = p.w, h = p.h, rr = 2.5; x.beginPath(); x.moveTo(-w / 2 + rr, -h / 2); x.arcTo(w / 2, -h / 2, w / 2, h / 2, rr);
        x.arcTo(w / 2, h / 2, -w / 2, h / 2, rr); x.arcTo(-w / 2, h / 2, -w / 2, -h / 2, rr); x.arcTo(-w / 2, -h / 2, w / 2, -h / 2, rr); x.fill();
        x.fillStyle = "rgba(255,255,255," + (.28 * Math.max(0, fl)) + ")"; x.fillRect(-w / 2 + 2, -h / 2 + 1.5, w - 4, h * .3);
        x.restore();
      }
      if (t < T) requestAnimationFrame(f); else x.clearRect(0, 0, W, H);
    })(t0);
  }
  function ready() {
    if (document.hidden) {
      document.addEventListener("visibilitychange", function v() { if (!document.hidden) { document.removeEventListener("visibilitychange", v); go(); } });
    } else go();
  }
  if (dev.complete) setTimeout(ready, 150); else dev.addEventListener("load", () => setTimeout(ready, 150));
}
