#!/usr/bin/env python3
"""Prints the heaviest frames of the main thread from a macOS `sample` or `spindump` file
(CLA-385): the frames where the main thread itself was (self samples, children taken off), most
first, and spindump's own "Heaviest stack" of the main thread. Plain Python, no packages.
Usage: sample_top.py sample-<name>.txt [count] [app binaries to name our frames with]"""
import re
import sys
from collections import Counter

NODE = re.compile(r"^(\s*[+!:| ]*?)(\d+) (.+?)(?:\s+\(in ([^)]+)\))?(?:\s+\+ \S+)?(?:\s+\[[^\]]*\])?\s*$")
THREAD = re.compile(r"^\s*\d+ Thread_")


SPIN_THREAD = re.compile(r"^\s*Thread 0x[0-9a-fA-F]+")
# "271  name + 8 (image + 2908) [0x1]", "271  ??? (<UUID> + 152012) [0x1]" and "271  ??? [0x1]":
# Simulator frames often have no symbol and no image (#1138 walks).
SPIN_NODE = re.compile(r"^(\s*\*?)(\d+)\s+(.+?)(?:\s+\((.+?)(?: \+ \d+)?\))?(?:\s+\[(0x[0-9a-fA-F]+)\])?(?:\s+\((?:running\)|blocked by .*))?\s*$")
BINARY_IMAGE = re.compile(r"^\s*(0x[0-9a-fA-F]+) -.*<([0-9A-Fa-f-]{36})>")


def spin_main_thread(text, names=None):
    """The same nodes from a spindump file: the first main thread (the target process's).
    A frame with no symbol is "??? <address>", or its name from `names` (image "app")."""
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
            symbol = re.sub(r" \+ \d+$", "", m[3].strip())
            image = m[4] or "?"
            if symbol == "???" and m[5] and (image == "?" or image.startswith("<")):
                address = int(m[5], 16)
                symbol, image = ((names[address], "app") if names and address in names
                                 else (f"??? {m[5]}", image))
            nodes.append((len(m[1]), int(m[2]), symbol, image))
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


def app_addresses(text, uuid):
    """(load address, sorted frame addresses) of the image `uuid` in a spindump file."""
    uuid = uuid.upper()
    load = next((int(m[1], 16) for m in map(BINARY_IMAGE.match, text.splitlines())
                 if m and m[2].upper() == uuid), None)
    addrs = {int(a, 16) for a in re.findall(r"\(<" + uuid + r"> \+ \d+\) \[(0x[0-9a-fA-F]+)\]", text, re.I)}
    return load, sorted(addrs)


def atos_names(addrs, output):
    """address -> "name (File.swift:12)" from `atos` output (one line per address, in order).
    A line atos could not name ("0x... (in image) + 5") is left out."""
    names = {}
    for address, line in zip(addrs, output.splitlines()):
        line = line.strip()
        if not line or line.startswith("0x"):
            continue
        names[address] = re.sub(r" \(in [^)]+\)", "", line)
    return names


def symbolicate(text, binaries):
    """Names our own frames with `dwarfdump --uuid` and `atos` (macOS only): spindump leaves the
    Simulator app's frames unnamed. Binaries whose UUID is not in the file are skipped."""
    import subprocess
    names = {}
    for path in binaries:
        try:
            out = subprocess.run(["xcrun", "dwarfdump", "--uuid", path], capture_output=True, text=True).stdout
        except OSError:
            continue
        for uuid in re.findall(r"UUID: ([0-9A-Fa-f-]{36})", out):
            load, addrs = app_addresses(text, uuid)
            if load is None or not addrs:
                continue
            res = subprocess.run(["xcrun", "atos", "-o", path, "-l", hex(load)] + [hex(a) for a in addrs],
                                 capture_output=True, text=True)
            names.update(atos_names(addrs, res.stdout))
    return names


def app_frames(nodes):
    """Counter of our named frames -> samples with that frame on the stack (callees included).
    A frame inside itself (recursion) counts once."""
    out, path = Counter(), []
    for depth, count, symbol, image in nodes:
        while path and path[-1][0] >= depth:
            path.pop()
        if image == "app" and symbol not in (p[1] for p in path):
            out[symbol] += count
        path.append((depth, symbol))
    return out


def main_thread(text, names=None):
    """(depth, count, symbol, image) nodes of the main thread's call graph."""
    if "Call graph:" not in text:
        return spin_main_thread(text, names)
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


def top(text, count=15, names=None):
    nodes = main_thread(text, names)
    if not nodes:
        graph = text.partition("Call graph:")[2].partition("Total number in stack")[0]
        if "Call graph:" in text and not graph.strip():
            return ["sample: the call graph is empty (sample read no stacks)"]
        return ["sample: no main thread in the file"] + heaviest(text)
    total = nodes[0][1]
    lines = [f"sample: main thread {total} samples, heaviest frames (self):"]
    for (symbol, image), n in self_counts(nodes).most_common(count):
        lines.append(f"sample: {n:6} {100 * n / total:5.1f} %  {symbol[:90]}  ({image})")
    frames = app_frames(nodes)
    if frames:
        lines.append("sample: app frames on the main thread (with what they call):")
        for symbol, n in frames.most_common(count):
            lines.append(f"sample: {n:6} {100 * n / total:5.1f} %  {symbol[:110]}")
    return lines + heaviest(text)


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8", errors="replace") as f:
        data = f.read()
    print("\n".join(top(data, int(sys.argv[2]) if len(sys.argv) > 2 else 15,
                        symbolicate(data, sys.argv[3:]) if len(sys.argv) > 3 else None)))
