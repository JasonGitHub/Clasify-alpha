"""Tests of darkstart.py on drawn frames. Run: python3 -m unittest discover scripts/simwalk"""
import io
import types
import unittest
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
            self.assertLess(darkstart.light(cover) / 2, darkstart.LIMIT, a)  # at most half a frame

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
