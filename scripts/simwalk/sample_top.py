#!/usr/bin/env python3
"""Prints the heaviest frames of the main thread from a macOS `sample` or `spindump` file
(CLA-385): the frames where the main thread itself was (self samples, children taken off), most
first, and spindump's own "Heaviest stack" of the main thread. Plain Python, no packages.
Usage: sample_top.py sample-<name>.txt [count]"""
import re
import sys
from collections import Counter

NODE = re.compile(r"^(\s*[+!:| ]*?)(\d+) (.+?)(?:\s+\(in ([^)]+)\))?(?:\s+\+ \S+)?(?:\s+\[[^\]]*\])?\s*$")
THREAD = re.compile(r"^\s*\d+ Thread_")


SPIN_THREAD = re.compile(r"^\s*Thread 0x[0-9a-fA-F]+")
SPIN_NODE = re.compile(r"^(\s*\*?)(\d+)\s+(.+?)(?: \+ \d+)?\s+\((.+?)(?: \+ \d+)?\)(?:\s+\[[^\]]*\])?\s*$")


def spin_main_thread(text):
    """The same nodes from a spindump file: the first main thread (the target process's)."""
    nodes, inside = [], False
    for line in text.splitlines():
        if SPIN_THREAD.match(line):
            if nodes:
                break
            inside = "com.apple.main-thread" in line
            continue
        if not inside:
            continue
        m = SPIN_NODE.match(line)
        if m:
            nodes.append((len(m[1]), int(m[2]), m[3].strip(), m[4]))
        elif nodes:
            break
    return nodes


def heaviest(text, limit=25):
    """spindump's "Heaviest stack for the main thread" lines, as they are."""
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if line.startswith("Heaviest stack for the main thread"):
            out = []
            for frame in lines[i + 1:]:
                if not frame.strip():
                    break
                out.append("sample: heaviest " + frame.strip()[:140])
            return out[:limit]
    return []


def main_thread(text):
    """(depth, count, symbol, image) nodes of the main thread's call graph."""
    if "Call graph:" not in text:
        return spin_main_thread(text)
    nodes, inside = [], False
    for line in text.splitlines():
        if THREAD.match(line):
            inside = "com.apple.main-thread" in line
            continue
        if not inside:
            continue
        if not line.strip() or not line.lstrip().startswith(("+", "!", ":", "|")) and nodes:
            if line.strip().startswith("Total number"):
                break
            continue
        m = NODE.match(line)
        if m:
            nodes.append((len(m[1]), int(m[2]), m[3].strip(), m[4] or "?"))
    return nodes


def self_counts(nodes):
    """Counter of (symbol, image) -> samples where that frame was the top of the stack."""
    out = Counter()
    for i, (depth, count, symbol, image) in enumerate(nodes):
        children, child_depth = 0, None
        for d, c, _, _ in nodes[i + 1:]:
            if d <= depth:
                break
            if child_depth is None:
                child_depth = d
            if d == child_depth:
                children += c
        if count - children > 0:
            out[(symbol, image)] += count - children
    return out


def top(text, count=15):
    nodes = main_thread(text)
    if not nodes:
        graph = text.partition("Call graph:")[2].partition("Total number in stack")[0]
        if "Call graph:" in text and not graph.strip():
            return ["sample: the call graph is empty (sample read no stacks)"]
        return ["sample: no main thread in the file"] + heaviest(text)
    total = nodes[0][1]
    lines = [f"sample: main thread {total} samples, heaviest frames (self):"]
    for (symbol, image), n in self_counts(nodes).most_common(count):
        lines.append(f"sample: {n:6} {100 * n / total:5.1f} %  {symbol[:90]}  ({image})")
    return lines + heaviest(text)


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8", errors="replace") as f:
        print("\n".join(top(f.read(), int(sys.argv[2]) if len(sys.argv) > 2 else 15)))
