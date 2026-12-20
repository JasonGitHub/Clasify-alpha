"""Tests of sample_top.py on a small call graph in the form macOS `sample` writes."""
import unittest

import sample_top

SAMPLE = """Analysis of sampling myPod (pid 9727) every 1 millisecond
Call graph:
    100 Thread_1   DispatchQueue_1: com.apple.main-thread  (serial)
    + 100 start  (in dyld) + 1942  [0x18d0]
    +   100 main  (in myPod.debug.dylib) + 52  [0x1]
    +     100 UIApplicationMain  (in UIKitCore) + 340  [0x2]
    +       70 CFRunLoopRunSpecific  (in CoreFoundation) + 572  [0x3]
    +       ! 50 AG::Graph::update_attribute(AG::data::ptr<AG::Node>, unsigned int)  (in AttributeGraph) + 400  [0x4]
    +       ! : 20 ArtworkLoader.image(for:)  (in myPod.debug.dylib) + 10  [0x5]
    +       ! 20 mach_msg2_trap  (in libsystem_kernel.dylib) + 8  [0x6]
    +       30 PhoneModel.tick()  (in myPod.debug.dylib) + 4  [0x7]
    40 Thread_2
    + 40 worker  (in myPod.debug.dylib) + 1  [0x8]

Total number in stack (recursive counted multiple times):
"""


class SampleTop(unittest.TestCase):
    def test_only_the_main_thread_is_read(self):
        self.assertNotIn("worker", [n[2] for n in sample_top.main_thread(SAMPLE)])

    def test_self_samples_take_the_children_off(self):
        counts = sample_top.self_counts(sample_top.main_thread(SAMPLE))
        self.assertEqual(counts[("AG::Graph::update_attribute(AG::data::ptr<AG::Node>, unsigned int)", "AttributeGraph")], 30)
        self.assertEqual(counts[("ArtworkLoader.image(for:)", "myPod.debug.dylib")], 20)
        self.assertEqual(counts[("PhoneModel.tick()", "myPod.debug.dylib")], 30)
        self.assertNotIn(("UIApplicationMain", "UIKitCore"), counts)

    def test_the_report_names_the_total_and_the_heaviest_first(self):
        lines = sample_top.top(SAMPLE, 2)
        self.assertEqual(lines[0], "sample: main thread 100 samples, heaviest frames (self):")
        self.assertEqual(len(lines), 3)
        self.assertIn("30.0 %", lines[1])

    def test_an_empty_call_graph_is_named(self):
        text = "Call graph:\n\nTotal number in stack (recursive counted multiple, when >=5):\n"
        self.assertEqual(sample_top.top(text), ["sample: the call graph is empty (sample read no stacks)"])
