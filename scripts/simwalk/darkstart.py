"""iPhone Dark Mode: no light frame when the app starts (Jason's OK 21:15 JST 12-26).

Reads the frames that film_frames.swift writes (stdin) of a start with the Simulator in Dark
Mode. A pixel is light when it is near white or light grey: the light launch color #e3e5e8, the
White screen #ffffff to #f0f1f3 and its title bar. Text and marks are light too, but small. A
frame with more than LIMIT light pixels is a light frame.

It prints numbers only. GATE False: it reports and never fails the job. The pull request that
turns `Features.darkMode` on sets GATE to True; then a light frame, or no usable film, fails.
Run: film_frames film.mov | python3 darkstart.py
"""
import re
import sys

GATE = False
LIMIT = 0.05  # of the frame
LIGHT = 0xC0  # the darkest channel of a light pixel
GREY = 0x20  # the most its channels differ; the walk's drawn covers differ more or are darker


def frames(data):
    """(seconds, rgb bytes) of each frame."""
    at, out = 0, []
    while at < len(data):
        end = data.index(b"\n", at)
        head = re.fullmatch(rb"F (\S+) (\d+) (\d+)", data[at:end])
        if not head:
            raise ValueError("not a frame header")
        size = int(head[2]) * int(head[3]) * 3
        rgb = data[end + 1:end + 1 + size]
        if size == 0 or len(rgb) != size:
            raise ValueError("a frame is cut off")
        out.append((float(head[1]), rgb))
        at = end + 1 + size
    return out


def light(rgb):
    """The part of the frame that is light, 0 to 1."""
    n = 0
    for r, g, b in zip(rgb[0::3], rgb[1::3], rgb[2::3]):
        low = min(r, g, b)
        if low >= LIGHT and max(r, g, b) - low <= GREY:
            n += 1
    return n / (len(rgb) // 3)


def check(film):
    """(report lines, ok) for a list of frames."""
    if len(film) < 2:
        return ["dark start: FAIL, the film has %d frames" % len(film)], False
    if film[0][1] == film[-1][1]:
        return ["dark start: FAIL, the app does not show in the film"], False
    out, last, bad = [], None, []
    for t, rgb in film:
        part = light(rgb)
        if part > LIMIT:
            bad.append(t)
        if last is None or abs(part - last) >= 0.01:  # one line at each change
            out.append("dark start: %6.3f s, light %5.1f %%%s" % (t, part * 100, "  LIGHT" if part > LIMIT else ""))
            last = part
    if bad:
        out.append("dark start: FAIL, %d of %d frames are light, the first at %.3f s" % (len(bad), len(film), bad[0]))
    else:
        out.append("dark start: ok, no light frame in %d frames" % len(film))
    return out, not bad


def main():
    try:
        lines, ok = check(frames(sys.stdin.buffer.read()))
    except ValueError as e:
        lines, ok = ["dark start: FAIL, no usable film (%s)" % e], False
    print("\n".join(lines))
    if not ok and not GATE:
        print("dark start: report only until Dark Mode is on (GATE in darkstart.py)")
    return 1 if GATE and not ok else 0


if __name__ == "__main__":
    sys.exit(main())
