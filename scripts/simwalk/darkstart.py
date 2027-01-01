"""iPhone Dark Mode: no light frame when the app starts (Jason's OK 21:15 JST 12-26).

Reads the frames that film_tool.m writes (stdin) of a start with the Simulator in Dark
Mode. A pixel is light when it is near white or light grey: the light launch color #e3e5e8, the
White screen #ffffff to #f0f1f3 and its title bar. Text and marks are light too, but small. A
frame with more than LIMIT light pixels is a light frame. The walk's drawn covers are colored
noise, and a pale one has many light pixels: squares with that noise do not count (CLA-422).

It prints numbers only: also, for the first light frame and the first frame after the light part,
the box that the light area fills (#1474). With a file name as its argument it writes these two
frames' numbers there, and darkstart.sh saves them as pictures. GATE True, since Dark Mode is on: a light frame, or no usable film, fails
the job. GATE False: it only reports.
Run: film_tool frames film.mov | python3 darkstart.py [file for the frame numbers]
"""
import re
import sys

GATE = True
LIMIT = 0.05  # of the frame
LIGHT = 0xC0  # the darkest channel of a light pixel
GREY = 0x20  # the most its channels differ; the walk's drawn covers differ more or are darker


STEP = 16  # film pixels between two pixels that film_tool.m keeps
CELL = 4  # `box` looks at squares of 4 x 4 kept pixels
DENSE = 5  # so many light pixels of a square's 16 make it a light square: text has fewer
PALE = 0x80  # the darkest channel of a pale pixel; the blue of the selected row and of values is darker
NOISE = 4  # so many pale pixels of a square's 16 with a color (over GREY) make it a pale cover's noise


def frames(data):
    """(seconds, rgb bytes, width) of each frame."""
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
        out.append((float(head[1]), rgb, int(head[2])))
        at = end + 1 + size
    return out


def is_light(r, g, b):
    low = min(r, g, b)
    return low >= LIGHT and max(r, g, b) - low <= GREY


def is_pale_color(r, g, b):
    low = min(r, g, b)
    return low >= PALE and max(r, g, b) - low > GREY


def squares(flags, width):
    """How many flagged pixels each square of CELL x CELL has, by (column, row)."""
    count = {}
    for i, flag in enumerate(flags):
        if flag:
            at = (i % width // CELL, i // width // CELL)
            count[at] = count.get(at, 0) + 1
    return count


def light_squares(rgb, width):
    """How many light pixels each square has, without the squares that show a pale cover's noise. A
    light screen is flat and near grey, so it has no such square."""
    noise = squares(map(is_pale_color, rgb[0::3], rgb[1::3], rgb[2::3]), width)
    count = squares(map(is_light, rgb[0::3], rgb[1::3], rgb[2::3]), width)
    return {at: n for at, n in count.items() if noise.get(at, 0) < NOISE}


def light(rgb, width):
    """The part of the frame that is light, 0 to 1."""
    return sum(light_squares(rgb, width).values()) / (len(rgb) // 3)


def box(rgb, width):
    """Where the light area is, in film pixels: the box around the squares with many light pixels."""
    dense = [at for at, n in light_squares(rgb, width).items() if n >= DENSE]
    if not dense:
        return "no light area"
    side = CELL * STEP
    height = len(rgb) // 3 // width
    xs, ys = [x for x, _ in dense], [y for _, y in dense]
    right, bottom = min((max(xs) + 1) * side, width * STEP), min((max(ys) + 1) * side, height * STEP)
    return "light area x %d to %d, y %d to %d of %d x %d (%d squares)" % (
        min(xs) * side, right, min(ys) * side, bottom, width * STEP, height * STEP, len(dense))


def proof(film):
    """[(frame number, name)]: the first light frame, and the first frame after it that is not."""
    lit = [light(f[1], f[2]) > LIMIT for f in film]
    if True not in lit:
        return []
    first = lit.index(True)
    out = [(first, "darkstart-light")]
    if False in lit[first:]:
        out.append((lit.index(False, first), "darkstart-after"))
    return out


def check(film):
    """(report lines, ok) for a list of frames."""
    if len(film) < 2:
        return ["dark start: FAIL, the film has %d frames" % len(film)], False
    if film[0][1] == film[-1][1]:
        return ["dark start: FAIL, the app does not show in the film"], False
    out, last, bad = [], None, []
    for t, rgb, width in film:
        part = light(rgb, width)
        if part > LIMIT:
            bad.append(t)
        if last is None or abs(part - last) >= 0.01:  # one line at each change
            out.append("dark start: %6.3f s, light %5.1f %%%s" % (t, part * 100, "  LIGHT" if part > LIMIT else ""))
            last = part
    if bad:
        for number, name in proof(film):
            t, rgb, width = film[number]
            out.append("dark start: %s: %.3f s, light %.1f %%, %s" % (name, t, light(rgb, width) * 100, box(rgb, width)))
        out.append("dark start: FAIL, %d of %d frames are light, the first at %.3f s" % (len(bad), len(film), bad[0]))
    else:
        out.append("dark start: ok, no light frame in %d frames" % len(film))
    return out, not bad


def main():
    film = []
    try:
        film = frames(sys.stdin.buffer.read())
        lines, ok = check(film)
    except ValueError as e:
        lines, ok = ["dark start: FAIL, no usable film (%s)" % e], False
    print("\n".join(lines))
    if len(sys.argv) > 1:
        with open(sys.argv[1], "w") as f:
            f.writelines("%d %s\n" % p for p in proof(film))
    if not ok and not GATE:
        print("dark start: report only (GATE in darkstart.py)")
    return 1 if GATE and not ok else 0


if __name__ == "__main__":
    sys.exit(main())
