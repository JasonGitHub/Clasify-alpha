"""Tests of check.py on lines saved from Jason's phone logs (counts only, no names):
fixtures/150-log-3-move-traces.txt (build 150, the end bounce on the third fast Back) and
fixtures/153-log-2-moves-and-reloads.txt (build 153, the cover reload loop on a still Now
Playing, and one move started at stall). Run: python3 -m unittest discover scripts/simwalk
"""
import os
import unittest

import check

HERE = os.path.dirname(os.path.abspath(__file__))


def fixture(name):
    with open(os.path.join(HERE, "fixtures", name), encoding="utf-8") as f:
        return f.read()


class Bounce(unittest.TestCase):
    def test_the_150_bounce_is_found_on_the_third_moves_only(self):
        found = check.bounces(check.lines(fixture("150-log-3-move-traces.txt")))
        # The third fast Back (pop seq 6) is the bounce Jason saw. The third fast push (seq 3)
        # turns back too: its list box edge goes 432.6 -> 223.7 -> 414.2 and its screens -22 ->
        # -42.5 -> 24.3. The first two pushes and pops (seq 1, 2, 4, 5) go one way.
        self.assertEqual(sorted(f.split(":")[1] for f in found), [" move pop seq 6", " move push seq 3"])

    def test_a_move_whose_edge_goes_one_way_passes(self):
        log = check.lines("10:00:00.000 move trace pop seq 1 ticks 1 of 1: 0 e 10.0 s 1; 16 e 50.0 s 2; 33 e 90.0 s 3; 50 e 90.2 s 3")
        self.assertEqual(check.bounces(log), [])

    def test_a_trace_in_two_parts_is_read_as_one(self):
        log = check.lines("10:00:00.000 move trace pop seq 2 ticks 1 of 2: 0 e 10.0 s 1; 16 e 50.0 s 2\n"
                          "10:00:00.000 move trace pop seq 2 ticks 2 of 2: 33 e 40.0 s 3")
        self.assertEqual(len(check.bounces(log)), 1)


class Reloads(unittest.TestCase):
    def test_the_153_loop_on_a_still_now_playing_is_found(self):
        found = check.reloads(check.lines(fixture("153-log-2-moves-and-reloads.txt")))
        self.assertGreaterEqual(len(found), 3, found)  # 14:18:25.580, 26.583, 27.599

    def test_reloads_right_after_a_move_are_not_counted(self):
        log = check.lines("10:00:00.000 move fly: 374 ms\n"
                          "10:00:00.500 cover reloads: 45 loads in 1008 ms, 3 covers loaded more than once (most 19 times), 3 loaded again within 1 s of arriving, 0 of them wanted")
        self.assertEqual(check.reloads(log), [])

    def test_the_walk_still_lines_decide_when_present(self):
        line = "cover reloads: 9 loads in 1000 ms, 1 cover loaded more than once (most 2 times), 1 loaded again within 1 s of arriving, 0 of them wanted"
        moving = check.lines(f"10:00:00.000 simwalk still: end\n10:00:03.000 {line}")
        still = check.lines(f"10:00:00.000 simwalk still: begin\n10:00:03.000 {line}")
        self.assertEqual(check.reloads(moving), [])
        self.assertEqual(len(check.reloads(still)), 1)


class Others(unittest.TestCase):
    def test_the_153_stall_is_found(self):
        self.assertEqual(len(check.stalls(check.lines(fixture("153-log-2-moves-and-reloads.txt")))), 1)

    EXAMPLE = ("10:00:00.000 cover reloads: 0 loads in 1000 ms, 0 covers loaded more than once (most 1 times), "
               "0 loaded again within 1 s of arriving, 0 of them wanted; asks with no load: 3 "
               "(cover flow album 2, other 1; top now)")

    def test_the_example_line_parses(self):
        line = check.lines(self.EXAMPLE)[0][1]
        self.assertEqual(check.no_load_asks(line), (3, {"cover flow album": 2, "other": 1}, "now"))

    def test_the_line_after_not_held_parses(self):
        line = ("cover reloads: 0 loads in 1000 ms, 0 of them wanted; not held: 2 (main art 2); "
                "asks with no load: 1 (main art now 1; top main)")
        self.assertEqual(check.no_load_asks(line), (1, {"main art now": 1}, "main"))

    def test_a_half_screen_counts_as_its_screen(self):
        line = "10:00:00.000 cover reloads: 0 loads in 1000 ms; asks with no load: 2 (main art now 2; top main (half))"
        self.assertEqual(check.no_load_asks(check.lines(line)[0][1]), (2, {"main art now": 2}, "main"))
        self.assertEqual(len(check.no_loads(check.lines(line))), 1)

    def test_hidden_strip_asks_under_now_playing_are_reported_not_found(self):
        failed, report = check.run(self.EXAMPLE, gates={"noload"}, walk=False)
        self.assertEqual(check.no_loads(check.lines(self.EXAMPLE)), [])
        self.assertFalse(failed)
        self.assertTrue(any("expected" in r and "cover flow album 2" in r for r in report))

    def test_asks_of_the_top_screen_are_found(self):
        cases = [("cover flow album 4", "coverFlow"), ("cover flow album 1", "albumPanel"),
                 ("main art now 2", "main"), ("playing 1", "now")]
        for kinds, top in cases:
            line = f"10:00:00.000 cover reloads: 0 loads in 1000 ms; asks with no load: 5 ({kinds}; top {top})"
            found = check.no_loads(check.lines(line))
            self.assertEqual(len(found), 1, (kinds, top))
        failed, _ = check.run(line, gates={"noload"}, walk=False)
        self.assertTrue(failed)

    def test_a_walk_with_no_done_line_fails_even_in_report_only(self):
        failed, report = check.run("SimWalk-log 10:00:00.000 simwalk step main: ok", gates=set())
        self.assertTrue(failed)
        self.assertTrue(any("no 'simwalk done'" in r for r in report))

    def test_report_only_passes_a_finding_and_a_gate_fails_it(self):
        text = "SimWalk-log 10:00:00.000 move start: started at stall\nSimWalk-log 10:00:01.000 simwalk done"
        self.assertFalse(check.run(text, gates=set())[0])
        self.assertTrue(check.run(text, gates={"stall"})[0])

    def test_a_failed_step_fails(self):
        text = "SimWalk-log 10:00:00.000 simwalk step coverFlow: fail, screen main\nSimWalk-log 10:00:01.000 simwalk done"
        self.assertTrue(check.run(text, gates=set())[0])


class Drift(unittest.TestCase):
    def test_the_158_drift_is_found_once_and_report_only(self):
        # The set 158 walk, pop seq 9: the clock said 0.00 for "screen in 8", the screen drew 0.13.
        text = ("SimWalk-log 10:00:00.000 move trace pop seq 9 ticks 1 of 3: "
                "270 e 218.6 s 0.0 last screen in 8 0.05, screen out 9 -0.95 drawn screen in 8 0.05, screen out 9 -0.95; "
                "278 e 218.6 s 51.5 last screen in 8 0.00, screen out 9 -1.00 drawn screen in 8 0.13, screen out 9 -1.00; "
                "414 e 218.6 s 40.0 last screen in 8 0.00 drawn screen in 8 0.10\n"
                "SimWalk-log 10:00:01.000 move trace push seq 10 ticks 1 of 1: 10 e 218.6 s 0 last none drawn none\n"
                "SimWalk-log 10:00:02.000 simwalk done")
        failed, report = check.run(text, gates=set())
        self.assertFalse(failed)
        self.assertIn("drift: 1 found (report only)", report)
        self.assertIn("  drift: move pop seq 9 at 278 ms: screen in 8 drawn 0.13, computed 0", report)

    def test_drawn_equal_to_computed_passes(self):
        log = check.lines("10:00:00.000 move trace pop seq 1 ticks 1 of 1: 0 e 10.0 s 1 last screen in 1 0.50 drawn screen in 1 0.50")
        self.assertEqual(check.drift(log), ["drift: 0 found (report only)"])


class SamplePass(unittest.TestCase):
    LOG = "\n".join([
        "10:00:00.000 move start: started at stall",
        "10:00:01.000 simwalk sample: now-flight 10",
        "10:00:02.000 move start: started at stall",
        "10:00:03.000 simwalk sample pass back to main: ok",
        "10:00:04.000 move start: started at stall",
        "10:00:05.000 simwalk done"])

    def test_the_sampled_pass_is_left_out_of_the_checks(self):
        self.assertEqual(len(check.stalls(check.checked(check.lines(self.LOG)))), 2)
        _, report = check.run(self.LOG, gates=set())
        self.assertIn("stall: 2 found (report only)", report)

    def test_a_sample_pass_that_never_ends_leaves_out_the_rest(self):
        log = check.lines("10:00:00.000 move start: started at stall\n10:00:01.000 simwalk sample: now-flight 10\n"
                          "10:00:02.000 move start: started at stall")
        self.assertEqual(len(check.stalls(check.checked(log))), 1)


if __name__ == "__main__":
    unittest.main()


class BackAtLanding(unittest.TestCase):
    LOG = "\n".join([
        "10:00:00.000 move start: started at stall",
        "10:00:01.000 simwalk back at landing: begin",
        "10:00:01.500 move start: started at stall",
        "10:00:02.000 simwalk back at landing: menu 30 ms after the album answer",
        "10:00:02.100 move start: started at stall",
        "10:00:03.000 simwalk back at landing: albums yes, album yes, back yes, main yes",
        "10:00:04.000 move start: started at stall",
        "10:00:05.000 simwalk done"])

    def test_its_stalls_are_counted_on_their_own_line(self):
        log = check.lines(self.LOG)
        self.assertEqual(len(check.stalls(check.split_landing(check.checked(log))[0])), 2)
        self.assertEqual(len(check.landing_stalls(log)), 2)
        _, report = check.run(self.LOG, gates={"stall"})
        self.assertIn("stall: 2 found (gate)", report)
        self.assertIn("stall at a Back during a landing: 2 (report only, expected there)", report)


class Probe(unittest.TestCase):
    def test_the_runner_speed_leads_the_report(self):
        _, report = check.run("10:00:00.000 simwalk probe: main 412 ms, off main 398 ms (check 0)\n"
                              "10:00:01.000 simwalk done", gates=set())
        self.assertEqual(report[0], "runner speed: probe main 412 ms, off main 398 ms (report only)")

    def test_no_probe_line_says_so(self):
        _, report = check.run("10:00:01.000 simwalk done", gates=set())
        self.assertEqual(report[0], "runner speed: no probe line")

