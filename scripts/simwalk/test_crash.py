"""Tests of crash.py on a small made-up .ips report (two JSON parts, as iOS writes them)."""
import json
import unittest

import crash

REPORT = json.dumps({"app_name": "myPod"}) + "\n" + json.dumps({
    "exception": {"type": "EXC_BREAKPOINT", "signal": "SIGTRAP"},
    "termination": {"namespace": "SIGNAL", "indicator": "Trace/BPT trap: 5"},
    "usedImages": [{"name": "myPod.debug.dylib"}, {"name": "libswiftCore.dylib"}],
    "threads": [{"queue": "other"},
                {"triggered": True, "queue": "com.apple.main-thread",
                 "frames": [{"imageIndex": 1, "symbol": "_assertionFailure", "symbolLocation": 12},
                            {"imageIndex": 0, "symbol": "ArtworkLoader.image(for:)", "symbolLocation": 40}]}]})


class Crash(unittest.TestCase):
    def test_the_crashed_thread_and_its_frames_are_printed(self):
        out = crash.summary(REPORT)
        self.assertIn("crash: app myPod", out)
        self.assertIn("crash: exception EXC_BREAKPOINT SIGTRAP", out)
        self.assertIn("crash: thread 1 com.apple.main-thread", out)
        self.assertIn("crash:  1 myPod.debug.dylib ArtworkLoader.image(for:) +40", out)

    def test_a_report_that_is_not_json_prints_its_first_lines(self):
        self.assertEqual(crash.summary("Incident Identifier: x\nCrashed Thread: 0")[0],
                         "crash: not a JSON .ips report; first lines:")
