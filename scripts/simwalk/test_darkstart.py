"""Tests of darkstart.py on drawn frames. Run: python3 -m unittest discover scripts/simwalk"""
import io
import os
import types
import unittest
import zlib
from unittest import mock

import darkstart

W, H = 40, 80
SETTINGS = (0x1C, 0x1C, 0x1E)


def frame(color, rows=H, under=(0, 0, 0)):
    """`rows` rows of `color`, the rest `under`."""
    return bytes(color) * (W * rows) + bytes(under) * (W * (H - rows))


def film(*pictures):
    return [(i / 60, p, W) for i, p in enumerate(pictures)]


DARK = frame((0x22, 0x26, 0x2B), 32)


def pale_cover():
    """The frame that made the check red in run 53091105993 (CLA-422): a dark main menu, and in its
    right half the walk's drawn cover of album 75, pale beige. Made-up names and a drawn cover only."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fixtures", "darkstart-pale-cover.bin.z")
    with open(path, "rb") as f:
        return darkstart.frames(zlib.decompress(f.read()))[0]


def plain(rgb):
    """The light part with every light pixel counted, a pale cover's too."""
    return sum(map(darkstart.is_light, rgb[0::3], rgb[1::3], rgb[2::3])) / (len(rgb) // 3)


def painted(rgb, width, color, columns, rows):
    """`rgb` with the area `columns` x `rows` (ranges) in one color."""
    out = bytearray(rgb)
    for y in rows:
        at = (y * width + columns.start) * 3
        out[at:at + len(columns) * 3] = bytes(color) * len(columns)
    return bytes(out)


class DarkStart(unittest.TestCase):
    def test_a_dark_start_passes(self):
        # Settings, the black launch, the Dark screen, then with 2 rows of white text and marks.
        texts = bytes((0xF2, 0xF4, 0xF6)) * (W * 2) + DARK[W * 2 * 3:]
        lines, ok = darkstart.check(film(frame(SETTINGS), frame((0, 0, 0)), DARK, texts))
        self.assertTrue(ok, lines)

    def test_one_light_launch_frame_fails(self):
        lines, ok = darkstart.check(film(frame(SETTINGS), frame((0xE3, 0xE5, 0xE8)), DARK))
        self.assertFalse(ok)
        self.assertIn("1 of 3 frames are light, the first at 0.017 s", lines[-1])

    def test_one_white_screen_frame_on_the_black_body_fails(self):
        _, ok = darkstart.check(film(frame(SETTINGS), frame((0, 0, 0)), frame((0xF6, 0xF7, 0xF8), 32), DARK))
        self.assertFalse(ok)

    def test_a_launch_that_still_grows_fails(self):
        _, ok = darkstart.check(film(frame(SETTINGS), frame((0xE3, 0xE5, 0xE8), 6), DARK))
        self.assertFalse(ok)

    def test_the_walks_drawn_covers_are_not_light(self):
        # SimWalkCovers: the album's tint plus 0 to 63 of noise, for all 80 albums.
        for a in range(80):
            base = [(a * k) % 256 for k in (47, 91, 13)]
            cover = b"".join(bytes((c + n) % 256 for c in base) for n in range(64))
            self.assertLess(plain(cover) / 2, darkstart.LIMIT, a)  # at most half a frame

    def test_a_pale_drawn_cover_on_a_dark_menu_passes(self):
        t, rgb, width = pale_cover()
        self.assertGreater(plain(rgb), darkstart.LIMIT)  # it was red
        lines, ok = darkstart.check([(0, bytes(len(rgb)), width), (t, rgb, width)])
        self.assertTrue(ok, lines)

    def test_a_light_part_beside_or_over_a_pale_cover_still_fails(self):
        # The screen is columns 5 to 77 and rows 17 to 86; the cover starts at column 41.
        t, rgb, width = pale_cover()
        for color in [(0xE3, 0xE5, 0xE8), (0xFF, 0xFF, 0xFF), (0xF0, 0xF1, 0xF3), (0xE0, 0xD0, 0xC1)]:
            for name, columns, rows in [("whole frame", range(82), range(179)), ("screen", range(5, 77), range(17, 86)),
                                        ("menu beside the cover", range(5, 41), range(17, 86)),
                                        ("cover's place", range(41, 77), range(17, 86)),
                                        ("a part over the cover", range(41, 77), range(30, 60))]:
                lit = painted(rgb, width, color, columns, rows)
                lines, ok = darkstart.check([(0, bytes(len(rgb)), width), (t, lit, width), (t + 1, rgb, width)])
                self.assertFalse(ok, (color, name))
                self.assertIn("1 of 3 frames are light", lines[-1])

    def test_a_light_screen_with_text_and_a_blue_row_counts_in_full(self):
        # White rows with dark and blue text, and the selected row's blue, top to bottom.
        white, ink, blue = bytes((0xF8, 0xF9, 0xFA)), bytes((0x1D, 0x24, 0x36)), bytes((0x1F, 0x6F, 0xD6))
        row = (white * 3 + ink + white * 2 + blue + white) * (W // 8)
        picture = row * 30 + b"".join(bytes((c0, c1, 0xF0)) * W for c0, c1 in [(0x5B, 0xA3), (0x3D, 0x86), (0x1F, 0x6F)]) + row * 7
        picture += bytes(W * H * 3 - len(picture))
        self.assertEqual(darkstart.light(picture, W), plain(picture))

    def test_a_red_check_names_the_light_area_and_the_frame_after_it(self):
        # A light area in the right half, 12 rows from row 8, and one row of text at the bottom.
        text = bytes((0xF2, 0xF4, 0xF6)) * W
        area = (bytes((0x22, 0x26, 0x2B)) * 20 + bytes((0xE3, 0xE5, 0xE8)) * 20) * 12
        lit = bytes(W * 8 * 3) + area + bytes(W * (H - 21) * 3) + text
        after = bytes(W * (H - 1) * 3) + text
        pictures = film(frame(SETTINGS), lit, lit, after, DARK)
        self.assertEqual(darkstart.proof(pictures), [(1, "darkstart-light"), (3, "darkstart-after")])
        lines, ok = darkstart.check(pictures)
        self.assertFalse(ok)
        self.assertIn("darkstart-light: 0.017 s, light 8.8 %, light area x 320 to 640, y 128 to 320 of 640 x 1280 (15 squares)", lines[-3])
        self.assertIn("darkstart-after: 0.050 s, light 1.2 %, no light area", lines[-2])

    def test_a_light_part_to_the_end_has_no_frame_after_it(self):
        white = frame((0xE3, 0xE5, 0xE8))
        self.assertEqual(darkstart.proof(film(DARK, white, white)), [(1, "darkstart-light")])
        self.assertEqual(darkstart.proof(film(DARK, DARK)), [])

    def test_no_film_fails(self):
        self.assertFalse(darkstart.check([])[1])
        self.assertFalse(darkstart.check(film(DARK, DARK))[1])  # the app never came

    def test_frames_are_read_back(self):
        data = b"F 0.5 %d %d\n" % (W, H) + DARK + b"F 0.75 %d %d\n" % (W, H) + DARK
        self.assertEqual(darkstart.frames(data), [(0.5, DARK, W), (0.75, DARK, W)])
        with self.assertRaises(ValueError):
            darkstart.frames(data[:-1])

    def test_only_the_gate_fails_the_job(self):
        def run(gate):
            stdin = types.SimpleNamespace(buffer=io.BytesIO(b""))
            with mock.patch.object(darkstart, "GATE", gate), mock.patch("sys.stdin", stdin), mock.patch("sys.argv", ["darkstart.py"]), mock.patch("builtins.print"):
                return darkstart.main()
        self.assertEqual((run(False), run(True)), (0, 1))


if __name__ == "__main__":
    unittest.main()
