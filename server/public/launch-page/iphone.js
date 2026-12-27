// The live iPhone on the launch page: the app's own screens (menu, covers, song list, Now Playing),
// drawn with CSS at the app's measures, and a wheel that works under a finger or a mouse. It plays a
// short tour by itself while it is on screen. The first touch stops the tour and gives the wheel to
// the visitor. Style changes go through the DOM only, so the page's CSP needs no new hash.

/** The albums: cover file (public/launch/covers), album, artist, songs. */
const albums = [
  ["here-edward-sharpe", "Here", "Edward Sharpe and the Magnetic Zeros", "Man on Fire 4:19|That’s What’s Up 4:53|I Don’t Wanna Pray 3:46|Mayla 4:43|Dear Believer 3:58|One Love to Another 4:22|Child 2:42|Fiyah Fiyah 3:49|All Wash Out 4:49"],
  ["loose-nelly-furtado", "Loose", "Nelly Furtado", "Afraid 3:35|Maneater 4:18|Promiscuous 4:02|Glow 4:03|Showtime 4:15|No Hay Igual 3:32|Te Busqué 3:38|Say It Right 3:43|Do It 3:41|In God’s Hands 4:15|Wait for You 5:11|All Good Things 5:11"],
  ["nevermind-nirvana", "Nevermind", "Nirvana", "Smells Like Teen Spirit 5:01|In Bloom 4:14|Come as You Are 3:39|Breed 3:03|Lithium 4:17|Polly 2:57|Territorial Pissings 2:22|Drain You 3:43|Lounge Act 2:36|Stay Away 3:32|On a Plain 3:16|Something in the Way 3:52"],
  ["abbey-road-beatles", "Abbey Road", "The Beatles", "Come Together 4:20|Something 3:03|Maxwell’s Silver Hammer 3:27|Oh! Darling 3:26|Octopus’s Garden 2:51|I Want You (She’s So Heavy) 7:47|Here Comes the Sun 3:05|Because 2:45|You Never Give Me Your Money 4:02|Sun King 2:26|Golden Slumbers 1:31|The End 2:05"],
  ["demon-days-gorillaz", "Demon Days", "Gorillaz", "Intro 1:03|Last Living Souls 3:10|Kids with Guns 3:45|O Green World 4:31|Dirty Harry 3:43|Feel Good Inc. 3:41|El Mañana 3:50|Every Planet We Reach Is Dead 4:53|November Has Come 2:41|DARE 4:04|Demon Days 4:29"],
  ["dsotm-pink-floyd", "The Dark Side of the Moon", "Pink Floyd", "Speak to Me 1:05|Breathe 2:49|On the Run 3:45|Time 6:53|The Great Gig in the Sky 4:44|Money 6:23|Us and Them 7:49|Any Colour You Like 3:26|Brain Damage 3:46|Eclipse 2:12"],
  ["let-go-avril-lavigne", "Let Go", "Avril Lavigne", "Losing Grip 3:53|Complicated 4:04|Sk8er Boi 3:24|I’m with You 3:44|Mobile 3:31|Unwanted 3:40|Tomorrow 3:48|Anything but Ordinary 4:12|Things I’ll Never Say 3:44|My World 3:27|Nobody’s Fool 3:57|Too Much to Ask 3:46|Naked 3:28"],
].map(([file, name, artist, songs]) => ({
  file, name, artist,
  songs: songs.split("|").map((s) => { const i = s.lastIndexOf(" "), [m, sec] = s.slice(i + 1).split(":"); return { name: s.slice(0, i), len: +m * 60 + +sec }; }),
}));

/** The seven wheels of the app: file, name. */
export const wheels = [["black", "Black"], ["silver", "Silver"], ["red", "Red"], ["burgundy", "Burgundy"], ["midnight", "Midnight"], ["deep-blue", "Deep Blue"], ["cosmic-orange", "Cosmic Orange"]];

const here = new URL(".", import.meta.url).pathname;
const cover = (/** @type {number} */ a) => `url("${new URL(`covers/${albums[a].file}.webp`, document.baseURI).href}")`;
const wheelURL = (/** @type {string} */ c) => `url("${here}iphone/wheel-${c}.webp")`;

/** Loads what the first screen shows, so a phone never appears with empty covers. A slow or missing picture holds it 5 s at most. */
export function pictures() {
  const load = (/** @type {string} */ css) => new Promise((done) => { const i = new Image(); i.onload = i.onerror = done; i.src = css.slice(5, -2); });
  const seen = Promise.all([wheelURL("black"), ...[3, 4, 2, 5, 1].map(cover)].map(load));
  void seen.then(() => [0, 6].map((a) => load(cover(a))));
  return Promise.race([seen, new Promise((done) => setTimeout(done, 5000))]);
}
const byName = (/** @type {(a: number) => string} */ key) => albums.map((_, i) => i).sort((a, b) => key(a).replace(/^The /, "").localeCompare(key(b).replace(/^The /, "")));

/** A line that is too long fades out at its right end, as in the app. */
const fade = (/** @type {Iterable<HTMLElement>} */ lines) => requestAnimationFrame(() => { for (const b of lines) b.classList.toggle("cut", b.scrollWidth > b.clientWidth + 1); });

/** One element with a class, inside `into`. */
function el(tag, cls, into, text) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text !== undefined) e.textContent = text;
  into?.append(e);
  return e;
}
function svg(cls, box, body, into) {
  const t = document.createElement("template");
  t.innerHTML = `<svg class="${cls}" viewBox="${box}" aria-hidden="true">${body}</svg>`;
  const e = /** @type {SVGElement} */ (t.content.firstElementChild);
  into.append(e);
  return e;
}
const chevron = '<path d="M1.2 1.2 5.6 5.5 1.2 9.8" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>';
const shuffleMark = '<g fill="currentColor" stroke="currentColor"><path d="M.9 3.7H3.2C6.6 3.7 7.6 10.3 11 10.3H12M.9 10.3H3.2C6.6 10.3 7.6 3.7 11 3.7H12" fill="none" stroke-width="2.4"/><path d="M11.6 7.8 15 10.3 11.6 12.8ZM11.6 1.2 15 3.7 11.6 6.2Z" stroke-width=".3"/></g>';
const repeatMark = '<g fill="none" stroke="currentColor"><path d="M10.2 3.7H5.2A3.9 3.9 0 0 0 5.2 11.5H10.8A3.9 3.9 0 0 0 14.3 6.6" stroke-width="2.4"/><path d="M9.6 1.2 13 3.7 9.6 6.2Z" fill="currentColor" stroke-width=".3"/></g>';
const speaker = (loud) => `<path d="M1 4.2h2.4L7 1.2v9.6L3.4 7.8H1z" fill="currentColor"/>${loud ? '<path d="M8.8 3.6a3.4 3.4 0 0 1 0 4.8M10.6 1.8a6 6 0 0 1 0 8.4" fill="none" stroke="currentColor" stroke-width="1.2" stroke-linecap="round"/>' : ""}`;

// The app's cover geometry and moves (PocketMeasures.phone, CoverTurn, FlyEffect, Doors).
const side = 161.3, half = side / 2, panW = 244, panH = 247.5;
const clamp = (x) => Math.max(0, Math.min(1, x));
function bezier(x1, y1, x2, y2) {
  return (x) => {
    x = clamp(x);
    let a = 0, b = 1, m = x;
    for (let i = 0; i < 22; i++) { m = (a + b) / 2; if (3 * (1 - m) ** 2 * m * x1 + 3 * (1 - m) * m * m * x2 + m ** 3 < x) a = m; else b = m; }
    return 3 * (1 - m) ** 2 * m * y1 + 3 * (1 - m) * m * m * y2 + m ** 3;
  };
}
const inOut = bezier(.42, 0, .58, 1), easeOut = bezier(0, .55, .45, 1), easeIn = bezier(.55, 0, 1, .45);
/** First a, then b, then c... */
const mul = (...l) => l.reduce((t, n) => n.multiply(t), new DOMMatrix());
const move = (x, y) => new DOMMatrix().translate(x, y), turnY = (a) => new DOMMatrix().rotateAxisAngle(0, 1, 0, a), size = (x, y) => new DOMMatrix().scale(x, y, 1);
const depth = () => { const m = new DOMMatrix(); m.m34 = -1 / 800; return m; };
/** The middle cover turns over to the song list: p 0 to 1. */
function turned(p) {
  const cx = panW / 2, cy = panH / 2, sx = side / panW, sy = side / panH, y = (24.3 + half - 9 - cy) * (1 - p);
  return mul(move(-cx, -cy), turnY(180 * p), size(sx + (1 - sx) * p, sy + (1 - sy) * p), move(0, y), depth(), move(cx, cy));
}
/** The song list flies to Now Playing's cover: f 0 to 1. */
function flown(f) {
  const at = (a, b) => a + (b - a) * f, tilt = new DOMMatrix(), cx = at(panW / 2, 87.7);
  tilt.m11 = at(1, 1.164835); tilt.m12 = at(0, .082418); tilt.m14 = at(0, .0010624);
  return mul(size(at(1, 150 / panW), at(1, 150 / panH)), tilt, move(-cx, 0), turnY(180 * (1 + f)), move(cx, 0), move(at(0, 9 - 28), at(0, 24 - 9)), depth());
}
const time = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;

/** One turn of the wheel is 15 steps, as in the app. */
const stepAngle = 24;

/**
 * Draws the iPhone in `box` and starts its tour.
 * @param {HTMLElement} box
 * @param {{ onWheel?: (color: string, name: string) => void, onTouch?: () => void, tour?: boolean }} [options]
 */
export function phone(box, options = {}) {
  box.classList.add("ip");
  box.tabIndex = 0;
  box.setAttribute("role", "group");
  box.setAttribute("aria-label", "myPod on an iPhone. Turn the wheel with the arrow keys, press Enter to select and Escape to go back.");
  const body = el("div", "bd", box);
  for (const [r, top, h] of [[0, 188, 34], [0, 262, 66], [0, 348, 66], [1, 286, 106]]) {
    const b = el("div", r ? "bt r" : "bt", body);
    b.style.cssText = `top:${top}px;height:${h}px;${r ? "right" : "left"}:-3px`;
  }
  const glass = el("div", "gl", body);
  el("div", "is", glass);
  el("div", "ring", glass);
  const lcd = el("div", "lcd", glass), u = el("div", "u", lcd);
  const wheel = el("div", "wh", glass), wheelNext = el("div", "wh next", glass), shade = el("div", "th", glass), dot = el("div", "dot", glass);
  wheel.style.backgroundImage = wheelURL("black");
  new ResizeObserver(() => { body.style.transform = `scale(${box.clientHeight / 988})`; }).observe(box);

  // What the device knows.
  let color = "black", shuffle = false, repeat = "Off", offline = false, stay = false, blue = false;
  /** @type {{ album: number, songs: { album: number, song: number }[], at: number } | null} */
  let playing = null;
  let paused = false, songAt = 0, volume = 9, volumeUntil = 0;
  let clock = 0;            // seconds, only while the phone is on screen

  // --- lists ---------------------------------------------------------------
  const allSongs = () => albums.flatMap((a, album) => a.songs.map((_, song) => ({ album, song }))).sort((x, y) => title(x).localeCompare(title(y)));
  const title = (x) => albums[x.album].songs[x.song].name;
  const songRows = (list) => list.map((x, i) => ({ text: title(x), sub: albums[x.album].artist, go: () => play(list, i) }));
  const album = (a) => albums[a].songs.map((_, song) => ({ album: a, song }));
  const mix = [[4, 5], [1, 7], [3, 6], [0, 0], [5, 3], [2, 2], [6, 1], [4, 9], [3, 0], [1, 2]].map(([a, s]) => ({ album: a, song: s }));
  const mixes = [["Favorite Songs", mix], ["Road Trip", [...mix].reverse()], ["Sunday Morning", mix.filter((_, i) => i % 2 === 0)]];
  const menu = {
    title: "myPod", half: true, art: () => Math.floor((clock + 1) / 6.8) % albums.length, drift: true,
    rows: () => [
      ...(playing ? [{ text: "Now Playing", go: () => toNow("push") }] : []),
      { text: "Cover Flow", go: () => toFlow() },
      { text: "Playlists", go: () => push({ title: "Playlists", half: true, art: (i) => mixes[i][1][0].album, rows: () => mixes.map(([name, list]) => ({ text: name, go: () => push({ title: name, rows: () => songRows(list) }) })) }) },
      { text: "Artists", go: () => { const order = byName((i) => albums[i].artist); push({ title: "Artists", half: true, art: (i) => order[i], rows: () => order.map((a) => ({ text: albums[a].artist, go: () => push({ title: albums[a].artist, rows: () => songRows(album(a)) }) })) }); } },
      { text: "Albums", go: () => { const order = byName((i) => albums[i].name); push({ title: "Albums", half: true, art: (i) => order[i], rows: () => order.map((a) => ({ text: albums[a].name, sub: albums[a].artist, go: () => push({ title: albums[a].name, rows: () => songRows(album(a)) }) })) }); } },
      { text: "Songs", go: () => push({ title: "Songs", rows: () => songRows(allSongs()) }) },
      { text: "Shuffle Songs", go: () => { shuffle = true; const l = allSongs(); for (let i = l.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [l[i], l[j]] = [l[j], l[i]]; } play(l, 0); } },
      { text: "Settings", go: () => push(settings) },
    ],
  };
  const settings = {
    title: "Settings", rows: () => [
      { text: "Shuffle", value: shuffle ? "Songs" : "Off", set: () => { shuffle = !shuffle; } },
      { text: "Repeat", value: repeat, set: () => { repeat = { Off: "One", One: "All", All: "Off" }[repeat]; } },
      { text: "Offline Mode", value: offline ? "On" : "Off", set: () => { offline = !offline; } },
      { text: "Screen", go: () => push({ title: "Screen", rows: () => [
        { text: "Color", value: blue ? "Blue" : "White", set: () => { blue = !blue; u.classList.toggle("blue", blue); } },
        { text: "Stay On", value: stay ? "While Playing" : "Off", set: () => { stay = !stay; } }] }) },
      { text: "Wheel", go: () => push({ title: "Wheel", rows: () => [
        { text: "Color", value: wheels.find((w) => w[0] === color)[1], set: () => setWheel(wheels[(wheels.findIndex((w) => w[0] === color) + 1) % wheels.length][0]) }] }) },
    ],
  };

  // --- screens -------------------------------------------------------------
  /** The way back: each place with its selected row. */
  let stack = [{ kind: "list", page: menu, sel: 0, top: 0 }];
  const now = () => stack[stack.length - 1];
  let shown = null;         // the element of the place on screen
  let busy = 0;             // a move is on until this clock time
  /** Moves by the clock: { from, len, draw(0..1), end() } */
  let moves = [];
  const animate = (len, draw, end) => { moves.push({ from: clock, len, draw, end }); draw(0); busy = Math.max(busy, clock + len); wake(); };

  function header(into, text) { const h = el("div", "hd", into, text); return h; }
  function drawList(p) {
    const e = el("div", "sc");
    const box = el("div", p.page.half ? "half wt" : "sc wt", e);
    header(box, p.page.title);
    p.list = el("div", "ls", box);
    if (p.page.half) { p.art = el("div", "art", e); p.artOf = -1; }
    p.el = e;
    fillList(p);
    return e;
  }
  function fillList(p) {
    p.rows = p.page.rows();
    p.sel = Math.min(p.sel, p.rows.length - 1);
    p.list.replaceChildren();
    for (const r of p.rows) {
      const d = el("div", r.sub ? "rw two" : "rw", p.list);
      el("b", "", d, r.text);
      if (r.sub) el("span", "", d, r.sub);
      if (r.value) el("em", "", d, r.value);
      else if (p.page.half || (!r.sub && r.go)) svg("", "0 0 7 11", chevron, d);
    }
    select(p);
  }
  function select(p) {
    const h = p.rows[0].sub ? 44.25 : 29.5, fit = p.rows[0].sub ? 6 : 9;
    if (p.sel < p.top) p.top = p.sel;
    if (p.sel >= p.top + fit) p.top = p.sel - fit + 1;
    [...p.list.children].forEach((d, i) => { d.classList.toggle("on", i === p.sel); d.style.top = `${(i - p.top) * h}px`; });
    fade(p.list.querySelectorAll("b, span"));
    drawArt(p);
  }
  function drawArt(p) {
    if (!p.art) return;
    const a = p.page.art(p.sel);
    if (a !== p.artOf) {
      const i = el("i", "", p.art);
      i.style.backgroundImage = cover(a);
      p.artOf = a; p.artFrom = clock;
      while (p.art.children.length > 2) p.art.firstChild.remove();
    }
    const i = p.art.lastChild, t = clock - p.artFrom;
    i.style.opacity = p.art.children.length > 1 ? clamp(t / (p.page.drift ? .6 : .2)) : 1;
    [...p.art.children].forEach((e, k, all) => {
      if (k < all.length - 1) return;
      const c = clamp(t / 7.4), left = p.artOf % 2 === 0;
      e.style.transform = p.page.drift ? `translate(${left ? 24.8 - 49.6 * c : -24.8 + 49.6 * c}px,${left ? 0 : -12.5 + 25 * c}px)` : "";
    });
  }
  function show(e) { shown?.remove(); shown = e; u.append(e); u.classList.toggle("on", !!playing); }

  function push(page) { slide({ kind: "list", page, sel: 0, top: 0 }, 1); }
  /** One place comes in from the right (1) or the left (-1), the other goes out. */
  function slide(place, way) {
    const old = shown;
    if (way > 0) stack.push(place); else { stack.pop(); place = now(); }
    const e = drawPlace(place);
    u.append(e); shown = e;
    u.classList.toggle("on", !!playing);
    animate(.26, (x) => { const k = inOut(x); e.style.transform = `translateX(${way * 300 * (1 - k)}px)`; old.style.transform = `translateX(${-way * 300 * k}px)`; }, () => { old.remove(); e.style.transform = ""; });
  }
  function drawPlace(p) {
    if (p.kind === "list") return drawList(p);
    if (p.kind === "now") return drawNow(p);
    return drawFlow(p);
  }

  // --- the covers ----------------------------------------------------------
  let spot = 3, speed = 0, want = 3;         // where the covers are, and where they go
  function drawFlow(p) {
    const e = el("div", "sc wt");
    p.covers = albums.map((_, i) => { const c = el("div", "fc", e); el("i", "", c).style.backgroundImage = cover(i); el("u", "", c).style.backgroundImage = cover(i); return c; });
    p.name = el("div", "nm", e); el("b", "", p.name); el("span", "", p.name); p.nameOf = -1;
    p.pan = el("div", "pan", e);
    const back = p.back = el("div", "bk wt", p.pan);
    p.head = el("div", "pb", back); el("b", "", p.head); el("span", "", p.head);
    p.list = el("div", "ro", back);
    p.face = el("div", "cov", p.pan);
    p.pan.style.display = "none";
    p.hd = header(e, "Cover Flow");
    p.open ??= 0; p.panSel ??= 0; p.panTop = 0;
    p.el = e;
    if (p.open) fillPanel(p);
    drawCovers(p);
    if (p.open) drawPanel(p, 1);
    return e;
  }
  function drawCovers(p) {
    p.covers.forEach((c, i) => {
      const d = i - spot, m = Math.abs(d), s = d > 0 ? 1 : -1, x = m <= 1 ? s * 89 * m : s * (89 + (m - 1) * 28.6);
      c.style.left = `${150 + x + (m > .5 ? s * 46.8 * p.open : 0) - half}px`;
      c.style.transform = `perspective(115.6px) rotateY(${-s * 61 * Math.min(m, 1)}deg) scale(${1 - .37 * Math.min(m, 1)})`;
      c.style.opacity = p.open > 0 && m < .5 ? 0 : clamp(7 - m);
      c.style.zIndex = 100 - Math.round(m * 10);
    });
    const a = Math.max(0, Math.min(albums.length - 1, Math.round(spot)));
    if (a !== p.nameOf) { p.nameOf = a; p.name.children[0].textContent = albums[a].name; p.name.children[1].textContent = albums[a].artist; }
    p.name.style.opacity = p.open > 0 ? 0 : 1;
    p.name.style.zIndex = 200; p.hd.style.zIndex = 300; p.pan.style.zIndex = 250;
  }
  function fillPanel(p) {
    const a = albums[want];
    p.head.children[0].textContent = a.name; p.head.children[1].textContent = a.artist;
    p.face.style.backgroundImage = cover(want);
    p.list.replaceChildren(...a.songs.map((s) => { const d = el("div", "", null, s.name); el("em", "", d, time(s.len)); return d; }));
    selectSong(p);
  }
  function selectSong(p) {
    if (p.panSel < p.panTop) p.panTop = p.panSel;
    if (p.panSel >= p.panTop + 9) p.panTop = p.panSel - 8;
    [...p.list.children].forEach((d, i) => { d.classList.toggle("on", i === p.panSel); d.style.top = `${(i - p.panTop) * 23}px`; });
  }
  /** The panel at turn `t` (0 cover, 1 song list), or flying at `f`. */
  function drawPanel(p, t, f = null) {
    const back = f === null ? t >= .5 : f < .5;
    p.pan.style.display = t > 0 ? "" : "none";
    p.face.style.display = back ? "none" : "";
    p.back.style.transform = f !== null || t < 1 ? "scaleX(-1)" : "";
    p.pan.classList.toggle("op", back);
    p.pan.style.transform = f !== null ? flown(f).toString() : t >= 1 ? "none" : turned(t).toString();
  }
  function openPanel(p) {
    spot = want; speed = 0; p.panSel = 0; p.panTop = 0; fillPanel(p);
    animate(.35, (x) => { p.open = Math.max(.0001, inOut(x)); drawCovers(p); drawPanel(p, p.open); }, () => { p.open = 1; });
  }
  function closePanel(p) {
    animate(.35, (x) => { p.open = 1 - inOut(x); drawCovers(p); drawPanel(p, p.open); }, () => { p.open = 0; p.pan.style.display = "none"; drawCovers(p); });
  }
  /** The menu's halves, `k` open (0 to 1): the left one also fades. */
  function doors(l, r, k) { l.style.transform = `translateX(${-150 * k}px)`; r.style.transform = `translateX(${150 * k}px)`; l.style.opacity = 1 - k; }
  /** The two halves of the menu open like doors, and the covers are behind them. */
  function toFlow() {
    const p = { kind: "flow" }, old = shown, from = now();
    stack.push(p);
    const e = drawFlow(p);
    u.insertBefore(e, old); shown = e;
    const [l, r] = [from.el.children[0], from.el.children[1]];
    animate(.5, (x) => {
      const k = easeIn(clamp(x * 2));
      doors(l, r, k);
      p.name.style.opacity = clamp((x * .5 - .2) / .1);
      p.hd.style.transform = `translateY(${-20 * (1 - easeOut(clamp(x * 2 - 1)))}px)`;
    }, () => old.remove());
  }
  function fromFlow() {
    const old = shown, flow = now();
    stack.pop();
    const p = now(), e = drawPlace(p), [l, r] = [e.children[0], e.children[1]];
    flow.name.style.opacity = 0;
    u.append(e); shown = e; u.classList.toggle("on", !!playing);
    animate(.35, (x) => { const t = x * .35; flow.hd.style.transform = `translateY(${-20 * easeIn(clamp(t / .1))}px)`; doors(l, r, 1 - easeOut(clamp((t - .1) / .25))); }, () => { old.remove(); l.style.transform = r.style.transform = l.style.opacity = ""; });
  }

  // --- Now Playing ---------------------------------------------------------
  function drawNow(p) {
    const e = el("div", "sc wt");
    header(e, "Now Playing");
    const c = p.cover = el("div", "cv", e); el("i", "", c); el("u", "", c);
    const t = p.text = el("div", "tx", e);
    p.shuffle = svg("md sh", "0 0 16 14", shuffleMark, t); p.repeat = svg("md rp", "0 0 16 14", repeatMark, t);
    p.lines = ["t1", "t2", "t3", "t4"].map((k) => el("b", k, t));
    el("div", "lo", t);
    p.left = el("div", "tl", t); p.right = el("div", "tr", t);
    svg("sp l", "0 0 13 12", speaker(false), t); svg("sp r", "0 0 13 12", speaker(true), t);
    const b = el("div", "bar", t); p.fill = [el("i", "", el("p", "", b)), el("i", "", el("s", "", b))];
    p.el = e;
    fillNow(p);
    return e;
  }
  function fillNow(p) {
    const x = playing.songs[playing.at], a = albums[x.album], s = a.songs[x.song];
    [s.name, a.artist, a.name, `${playing.at + 1} of ${playing.songs.length}`].forEach((v, i) => { p.lines[i].textContent = v; });
    fade(p.lines);
    for (const i of p.cover.children) i.style.backgroundImage = cover(x.album);
    p.shuffle.classList.toggle("on", shuffle); p.repeat.classList.toggle("on", repeat !== "Off");
    drawTime(p);
  }
  function drawTime(p) {
    const x = playing.songs[playing.at], len = albums[x.album].songs[x.song].len, loud = clock < volumeUntil;
    const l = time(songAt), r = `-${time(len - Math.floor(songAt))}`;
    if (p.left.textContent !== l) { p.left.textContent = l; p.right.textContent = r; }
    p.el.classList.toggle("vol", loud);
    for (const i of p.fill) i.style.transform = `scaleX(${loud ? volume / 16 : songAt / len})`;
  }
  function start(songs, at) { playing = { songs, at, album: songs[at].album }; songAt = 0; paused = false; }
  function play(songs, at) { start(songs, at); toNow("push"); }
  function toNow() { slide({ kind: "now" }, 1); }
  function flyToNow(flow) {
    start(album(want), flow.panSel);
    const p = { kind: "now", flew: true };
    stack.push(p);
    const e = drawNow(p), old = shown;
    u.insertBefore(e, old); shown = e; u.classList.add("on");
    old.classList.remove("wt");
    p.cover.style.visibility = "hidden"; p.text.style.opacity = 0;
    flow.covers.forEach((c) => { c.style.display = "none"; }); flow.hd.style.display = "none"; flow.name.style.display = "none";
    animate(.5, (x) => { const f = clamp(x / .8); drawPanel(flow, 1, inOut(f)); if (f >= 1) { p.cover.style.visibility = ""; flow.pan.style.display = "none"; p.text.style.opacity = clamp((x - .8) / .2); } }, () => { old.remove(); p.text.style.opacity = 1; p.cover.style.visibility = ""; });
  }
  function flyBack() {
    const old = shown, was = playing.songs[playing.at];
    stack.pop();
    const p = now();
    want = spot = was.album; p.open = 1; p.panSel = was.song;
    const e = drawFlow(p);
    e.classList.remove("wt"); u.append(e); shown = e;
    p.covers.forEach((c) => { c.style.display = "none"; }); p.name.style.display = "none"; p.hd.style.display = "none";
    old.querySelector(".cv").style.visibility = "hidden"; old.querySelector(".tx").style.opacity = 0;
    animate(.4, (x) => drawPanel(p, 1, 1 - inOut(x)), () => { old.remove(); e.classList.add("wt"); p.covers.forEach((c) => { c.style.display = ""; }); p.name.style.display = p.hd.style.display = ""; drawCovers(p); drawPanel(p, 1); });
  }
  function skip(n) {
    if (!playing) return;
    if (n < 0 && songAt > 3) songAt = 0;
    else { playing.at = (playing.at + n + playing.songs.length) % playing.songs.length; songAt = 0; }
    if (now().kind === "now") fillNow(now());
  }

  // --- the controls --------------------------------------------------------
  function step(n) {
    const p = now();
    if (clock < busy) return;
    if (p.kind === "now") { volume = Math.max(0, Math.min(16, volume + n)); volumeUntil = clock + 1.6; drawTime(p); }
    else if (p.kind === "flow" && p.open) { p.panSel = Math.max(0, Math.min(albums[want].songs.length - 1, p.panSel + n)); selectSong(p); }
    else if (p.kind === "flow") want = Math.max(0, Math.min(albums.length - 1, want + n));
    else { p.sel = Math.max(0, Math.min(p.rows.length - 1, p.sel + n)); select(p); }
    wake();
  }
  function press(key) {
    const p = now();
    if (clock < busy) return;
    if (key === "next" || key === "prev") return skip(key === "next" ? 1 : -1);
    if (key === "play") {
      if (!playing) play(p.kind === "flow" ? album(want) : mix, 0);
      else { paused = !paused; u.classList.toggle("on", !paused); }
    } else if (key === "menu") {
      if (p.kind === "now" && p.flew) flyBack();
      else if (p.kind === "flow" && p.open) closePanel(p);
      else if (p.kind === "flow") fromFlow();
      else if (stack.length > 1) slide(null, -1);
    } else if (p.kind === "flow") { if (p.open) flyToNow(p); else openPanel(p); }
    else if (p.kind === "list") {
      const r = p.rows[p.sel];
      if (r.set) { r.set(); fillList(p); } else r.go();
    }
  }
  function setWheel(name) {
    if (name === color) return;
    color = name;
    const picture = new Image();
    picture.src = wheelURL(name).slice(5, -2);
    const swap = () => {
      if (color !== name) return;
      wheelNext.style.backgroundImage = wheelURL(name); wheelNext.style.opacity = 1;
      setTimeout(() => { if (color === name) { wheel.style.backgroundImage = wheelURL(name); wheelNext.style.transition = "none"; wheelNext.style.opacity = 0; void wheelNext.offsetWidth; wheelNext.style.transition = ""; } }, 380);
    };
    picture.decode().then(swap, swap);
    options.onWheel?.(name, wheels.find((w) => w[0] === name)[1]);
  }

  // --- a finger or a mouse on the wheel --------------------------------------
  /** Where a point is on the wheel: distance from the center (1 = the edge) and its angle. */
  function polar(x, y) {
    const r = wheel.getBoundingClientRect(), dx = x - r.left - r.width / 2, dy = y - r.top - r.height / 2;
    return { d: Math.hypot(dx, dy) / (r.width / 2), a: Math.atan2(dy, dx) * 180 / Math.PI };
  }
  /** The wheel gets darker under the finger, as the app draws it. */
  function press3D(on, d = 0, a = 0) {
    shade.style.opacity = on ? 1 : 0;
    if (on) { const x = 154 + Math.cos(a * Math.PI / 180) * d * 154, y = 154 + Math.sin(a * Math.PI / 180) * d * 154; shade.style.background = `radial-gradient(circle at ${x}px ${y}px,rgba(0,0,0,.4),rgba(0,0,0,0) 74px)`; }
  }
  /** @type {{ x: number, y: number, a: number, sum: number, moved: boolean, center: boolean } | null} */
  let hold = null;
  function down(x, y) { const q = polar(x, y); if (q.d > 1.04) return; hold = { x, y, a: q.a, sum: 0, moved: false, center: q.d < .36 }; press3D(true, q.d, q.a); }
  function drag(x, y) {
    if (!hold) return;
    const q = polar(x, y);
    let da = q.a - hold.a;
    if (da > 180) da -= 360; if (da < -180) da += 360;
    hold.a = q.a;
    if (hold.center) return;
    hold.sum += da;
    if (Math.abs(hold.sum) > 7) hold.moved = true;
    press3D(true, Math.min(q.d, .95), q.a);
    while (hold.moved && Math.abs(hold.sum) >= stepAngle) { step(Math.sign(hold.sum)); hold.sum -= Math.sign(hold.sum) * stepAngle; }
  }
  function up(tap) {
    if (hold && tap && !hold.moved) {
      const { a, center } = hold;
      press(center ? "center" : a > -135 && a <= -45 ? "menu" : a > -45 && a <= 45 ? "next" : a > 45 && a <= 135 ? "play" : "prev");
    }
    hold = null; press3D(false);
  }
  function mine() { stopTour(); options.onTouch?.(); wake(); }

  wheel.addEventListener("pointerdown", (e) => {
    if (e.pointerType === "touch" || e.button) return;
    mine(); wheel.setPointerCapture(e.pointerId); down(e.clientX, e.clientY);
  });
  wheel.addEventListener("pointermove", (e) => { if (e.pointerType !== "touch") drag(e.clientX, e.clientY); });
  wheel.addEventListener("pointerup", (e) => { if (e.pointerType !== "touch") up(true); });
  wheel.addEventListener("pointercancel", (e) => { if (e.pointerType !== "touch") up(false); });
  // Touch: a finger that goes around the wheel turns it. A finger that goes through it (up or down
  // over MENU or the center) still scrolls the page, so the phone never traps the visitor.
  let decided = false;
  wheel.addEventListener("touchstart", (e) => { if (e.touches.length > 1) return up(false); decided = false; const t = e.touches[0]; down(t.clientX, t.clientY); }, { passive: true });
  wheel.addEventListener("touchmove", (e) => {
    if (!hold) return;
    const t = e.touches[0], dx = t.clientX - hold.x, dy = t.clientY - hold.y;
    if (!decided) {
      if (!dx && !dy) return;  // the first real move decides: Safari starts the scroll if it is not stopped here
      const r = hold.a * Math.PI / 180, around = Math.abs(-Math.sin(r) * dx + Math.cos(r) * dy), through = Math.abs(Math.cos(r) * dx + Math.sin(r) * dy);
      if (hold.center || through > around * 1.2) return up(false);
      decided = true; mine();
    }
    if (e.cancelable) e.preventDefault();
    drag(t.clientX, t.clientY);
  }, { passive: false });
  wheel.addEventListener("touchend", (e) => { if (hold) { if (!decided) mine(); if (e.cancelable) e.preventDefault(); up(true); } });
  wheel.addEventListener("touchcancel", () => up(false));
  // A finger on the covers pushes them left and right.
  /** @type {{ x: number, from: number, moved: boolean } | null} */
  let flick = null;
  lcd.addEventListener("pointerdown", (e) => { const p = now(); if (p.kind !== "flow" || p.open || clock < busy) return; flick = { x: e.clientX, from: want, moved: false }; lcd.setPointerCapture(e.pointerId); });
  lcd.addEventListener("pointermove", (e) => {
    if (!flick) return;
    const d = e.clientX - flick.x, one = lcd.getBoundingClientRect().width / 4.2;
    if (Math.abs(d) > 6 && !flick.moved) { flick.moved = true; flick.from = want; mine(); }
    if (!flick.moved) return;  // a finger that only scrolls the page leaves the tour on
    want = Math.max(0, Math.min(albums.length - 1, Math.round(flick.from - d / one))); wake();
  });
  lcd.addEventListener("pointerup", () => { const f = flick; flick = null; if (f && !f.moved) { mine(); press("center"); } });
  lcd.addEventListener("pointercancel", () => { flick = null; });
  box.addEventListener("keydown", (e) => {
    const k = { ArrowRight: () => step(1), ArrowDown: () => step(1), ArrowLeft: () => step(-1), ArrowUp: () => step(-1), Enter: () => press("center"), " ": () => press("play"), Escape: () => press("menu"), Backspace: () => press("menu") }[e.key];
    if (!k || e.target !== box) return;
    e.preventDefault(); mine(); k();
  });

  // --- the tour ------------------------------------------------------------
  /** [start, length, steps] turns the wheel; [start, "key"] presses. Seconds in one round. */
  const tour = [[.9, 1.0, 2, -100], [2.5, 1.5, -4, 100], [4.6, .8, 2, -30], [6.1, "center"], [7.0, 1.5, 7, -80], [8.9, "center"], [11.4, .9, 4, -60], [14.6, "menu"], [15.5, "menu"], [16.4, "menu"], [17.4, 1.2, 5, -90], [19.1, 1.1, -4, 60], [20.8, "center"]];
  const round = 21.8;
  let tourFrom = 0, tourAt = -1, tourOn = false, given = 0;
  function runTour() {
    const t = (clock - tourFrom) % round;
    if (t < tourAt) { given = 0; tourAt = -1; want = Math.round(want); }
    let dotOn = 0, x = 0, y = 0;
    for (const g of tour) {
      if (typeof g[1] === "string") {
        if (tourAt < g[0] && t >= g[0]) press(g[1]);
        if (t > g[0] - .25 && t < g[0] + .22) { dotOn = 1; if (g[1] === "menu") y = -122; }
        continue;
      }
      const [from, len, steps, a0] = g, k = clamp((t - from) / len), a = a0 + inOut(k) * steps * stepAngle;
      if (t > from - .22 && t < from + len + .15) { dotOn = 1; x = Math.cos(a * Math.PI / 180) * 110; y = Math.sin(a * Math.PI / 180) * 110; }
      if (t >= from && tourAt < from + len) {
        if (tourAt < from) given = 0;
        const due = Math.trunc((a - a0) / stepAngle + Math.sign(steps) * 1e-6);
        while (given !== due) { const n = Math.sign(due - given); step(n); given += n; }
      }
    }
    dot.style.opacity = dotOn;
    if (dotOn) dot.style.transform = `translate(${x}px,${y}px)`;
    tourAt = t;
  }
  function startTour() { if (tourOn || options.tour === false || matchMedia("(prefers-reduced-motion: reduce)").matches) return; tourOn = true; tourFrom = clock; tourAt = -1; }
  function stopTour() { tourOn = false; dot.style.opacity = 0; }

  // --- the clock -----------------------------------------------------------
  let visible = false, last = 0, frame = 0;
  function wake() { if (visible && !frame) { last = performance.now(); frame = requestAnimationFrame(loop); } }
  function loop(t) {
    frame = 0;
    tick(Math.min(.05, Math.max(0, (t - last) / 1000)));
    last = t;
    if (visible) frame = requestAnimationFrame(loop);
  }
  /** One frame, `dt` seconds later. */
  function tick(dt) {
    clock += dt;
    if (tourOn) runTour();
    for (const m of [...moves]) {
      const x = m.len ? (clock - m.from) / m.len : 1;
      m.draw(Math.min(1, x));
      if (x >= 1) { moves = moves.filter((n) => n !== m); m.end?.(); }
    }
    const p = now();
    if (p.kind === "flow" && !p.open && (Math.abs(want - spot) > .0005 || Math.abs(speed) > .001)) {
      const w = 2 * Math.PI / .3;
      for (let i = 0; i < 8; i++) { const h = dt / 8; speed += (w * w * (want - spot) - 2 * w * speed) * h; spot += speed * h; }
      if (Math.abs(want - spot) < .001 && Math.abs(speed) < .01) { spot = want; speed = 0; }
      drawCovers(p);
    }
    if (playing && !paused) {
      songAt += dt;
      const x = playing.songs[playing.at];
      if (songAt >= albums[x.album].songs[x.song].len) skip(1);
    }
    if (p.kind === "now") drawTime(p);
    if (p.kind === "list") drawArt(p);
  }
  new IntersectionObserver((l) => { visible = l[l.length - 1].isIntersecting && !document.hidden; wake(); }, { threshold: .15 }).observe(box);
  document.addEventListener("visibilitychange", () => { if (document.hidden) visible = false; else { const r = box.getBoundingClientRect(); visible = r.bottom > 0 && r.top < innerHeight && r.width > 0; wake(); } });

  // It opens on the covers.
  stack.push({ kind: "flow" });
  show(drawFlow(now()));
  startTour();
  return { setWheel, step, press, tick, stopTour, get color() { return color; } };
}
