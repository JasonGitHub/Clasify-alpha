// The iPhone on the launch page: draws each live iPhone, its wheel colours and the pen's hint, and on
// an iPhone keeps an App Store button in reach. The page works without this file.
import { phone, pictures, wheels } from "./iphone.js";

const pen = (/** @type {string} */ path, /** @type {string} */ box, /** @type {string} */ size) =>
  `<svg viewBox="${box}" width="${size.split(" ")[0]}" height="${size.split(" ")[1]}" fill="none" stroke="#a9d0ff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${path}"/></svg>`;
const ring = '<svg viewBox="0 0 40 40" fill="none" stroke="#a9d0ff" stroke-width="2.1" stroke-linecap="round" aria-hidden="true"><path pathLength="1" d="M28 7C18.5 1.5 5.5 7.5 4.6 19.5 3.8 31 13 37.3 22.8 35.6 32.2 34 37.2 26 35.6 17 34 8.6 24.5 3.2 13.5 8.6"/></svg>';
const here = new URL(".", import.meta.url).pathname;
const isPhone = document.body.classList.contains("ios");

if (isPhone) {
  // The Mac app: the "Email me the link" form goes to its card.
  const form = document.getElementById("wl"), place = document.querySelector(".mailmac");
  if (form && place) place.after(form);
  // The bar shows while no other App Store button is on screen.
  const bar = document.querySelector(".sbar"), seen = new Set();
  const look = new IntersectionObserver((list) => {
    for (const e of list) if (e.isIntersecting) seen.add(e.target); else seen.delete(e.target);
    bar?.classList.toggle("up", !seen.size);
  });
  for (const b of document.querySelectorAll(".hbuy .store, .pan-ip .store, .pan-mac, .foot2")) look.observe(b);
}

await pictures();
for (const box of /** @type {NodeListOf<HTMLElement>} */ (document.querySelectorAll("[data-iphone]"))) {
  if (getComputedStyle(box).display === "none") continue;
  const screen = document.createElement("div"), hint = document.createElement("div");
  hint.className = "pen";
  hint.setAttribute("aria-hidden", "true");
  // Beside the phone the arrow goes to the wheel; under it, it goes up.
  hint.innerHTML = box.classList.contains("hip") && !isPhone
    ? pen("M4 32C3 20 7 11 17 5M9 4.500 17.500 4.500 17 13", "0 0 22 36", "22 36") + "<span>turn the wheel</span>"
    : "<span>turn the wheel</span>" + pen("M8 3C8 21 22 31 47 30M38.500 22.500 47.500 30 38.500 37.500", "0 0 52 42", "52 42");
  box.prepend(screen, hint);
  const picker = box.querySelector(".wpk"), name = document.createElement("span");
  const live = phone(screen, {
    onTouch: () => box.classList.add("used"),
    onWheel: (color, text) => { name.textContent = text; for (const b of picker?.querySelectorAll("button") ?? []) { b.classList.toggle("on", b.dataset.wheel === color); b.setAttribute("aria-pressed", String(b.dataset.wheel === color)); } },
  });
  if (!picker) continue;
  for (const [color, text] of wheels) {
    const b = document.createElement("button"), i = document.createElement("i");
    b.type = "button"; b.dataset.wheel = color; b.setAttribute("aria-label", `${text} wheel`); b.setAttribute("aria-pressed", String(color === "black"));
    b.className = color === "black" ? "on" : "";
    i.style.backgroundImage = `url("${here}iphone/wheel-${color}.webp")`;
    b.innerHTML = ring; b.prepend(i);
    b.addEventListener("click", () => { picker.classList.add("pk"); live.setWheel(color); });
    picker.append(b);
  }
  name.textContent = "Black";
  picker.append(name);
}
