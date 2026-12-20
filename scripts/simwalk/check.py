#!/usr/bin/env python3
"""Reads the iPhone play log of a Simulator walk (SimWalk) and finds the faults that, before,
only Jason's phone found. Plain Python, no packages.

Input: the walk's stdout, where each play log line is "SimWalk-log HH:MM:SS.mmm text", or a play
log as the app shares it ("HH:MM:SS.mmm text" per line).

Checks (each one a name for --gate):
  bounce   a move trace's list box edge moves one way, then back (the 150 end bounce)
  reloads  a "cover reloads" line with covers loaded again within 1 s of arriving while the
           screen is still (the 153 Now Playing loop)
  noload   a "cover reloads" line whose "asks with no load" names a kind that belongs to the top
           screen (Cover Flow album on Cover Flow or the album panel, main art now on the main
           menu, playing on Now Playing). Other refused asks are expected (the hidden Cover Flow
           strip under Now Playing is refused by design) and only reported
  stall    "move start: started at stall" (those in the CLA-393 "Back at landing" block are
           counted on their own line and never fail the run)
  steps    a walk step that failed, or no "simwalk done" (a crash or a stuck screen)

steps always fails the run. The others fail it only when named in --gate (report only until
the CTO turns them on). Exit 0 = pass, 1 = fail.
"""
import argparse
import re
import sys

TIME = re.compile(r"^(\d\d):(\d\d):(\d\d)\.(\d\d\d) (.*)$")
TRACE = re.compile(r"^move trace (\S+(?: back)?) seq (\d+) ticks (\d+) of (\d+): (.*)$")
RELOADS = re.compile(r"^cover reloads: .*?(\d+) loaded again within 1 s of arriving")
# The top screen is `NotHeldAsker.screenName`: a half screen ends in " (half)" ("main (half)").
NO_LOAD = re.compile(r"asks with no load: (\d+) \((.*?); top (\S+)(?: \(half\))?\)$")
NO_LOAD_KIND = re.compile(r"^(.+) (\d+)$")
# A refused ask of one of these kinds is a fault when its screen is on top.
OWN_KINDS = {"cover flow album": {"coverFlow", "albumPanel"}, "main art now": {"main"}, "playing": {"now"}}
# A line that says the screen or the wheel moved (a still window has none of these).
ACTIVITY = ("move ", "wheel ", "flow ", "cover flow ", "glide", "touch ")
STILL_WINDOW = 1.0  # a "cover reloads" line counts the second before it
EDGE_TOLERANCE = 0.5  # points
# Runner speed (report only): the same fixed loop, timed at walk start.
PROBE = re.compile(r"^simwalk probe: main (\d+) ms, off main (\d+) ms")
SAMPLE_START = re.compile(r"^simwalk sample: [a-z-]+ \d+$")
CHECKS = ("bounce", "reloads", "noload", "stall")


def lines(text):
    """(seconds, text) for each play log line, oldest first. The day rolls over at midnight."""
    out, day, last = [], 0.0, None
    for raw in text.splitlines():
        raw = raw.strip()
        if raw.startswith("SimWalk-log "):
            raw = raw[len("SimWalk-log "):]
        m = TIME.match(raw)
        if not m:
            continue
        t = int(m[1]) * 3600 + int(m[2]) * 60 + int(m[3]) + int(m[4]) / 1000
        if last is not None and t + day < last - 3600:
            day += 86400
        last = t + day
        out.append((last, m[5]))
    return out


def traces(log):
    """{(name, seq): [(time ms, [edge x])]} from the "move trace … ticks i of k" lines."""
    found = {}
    for _, text in log:
        m = TRACE.match(text)
        if not m:
            continue
        ticks = found.setdefault((m[1], int(m[2])), [])
        for tick in m[5].split(";"):
            parts = tick.split()
            if not parts or "e" not in parts:
                continue
            e = parts.index("e")
            s = parts.index("s") if "s" in parts else len(parts)
            try:
                ticks.append((float(parts[0]), [float(x) for x in parts[e + 1:s]]))
            except ValueError:
                continue
    return found


def bounces(log):
    """The traces whose list box edge turns back: one finding per trace."""
    findings = []
    for (name, seq), ticks in sorted(traces(log).items(), key=lambda kv: kv[0][1]):
        turn = None
        way = {}  # edge index -> +1 or -1, for the run of ticks with the same edge count
        for (t0, a), (t1, b) in zip(ticks, ticks[1:]):
            if len(a) != len(b):
                way = {}
                continue
            for i, (x0, x1) in enumerate(zip(a, b)):
                d = x1 - x0
                if abs(d) <= EDGE_TOLERANCE:
                    continue
                sign = 1 if d > 0 else -1
                if i in way and way[i] != sign:
                    turn = turn or (t1, i, x0, x1)
                way[i] = sign
        if turn:
            t, i, x0, x1 = turn
            findings.append(f"bounce: move {name} seq {seq}: edge {i} turns back at {t:g} ms ({x0:g} -> {x1:g})")
    return findings


def still(log, at):
    """True when no line in the second before `at` says the screen or the wheel moved, or the
    walk said the screen is still (its "simwalk still" lines)."""
    marks = [(t, text) for t, text in log if text.startswith("simwalk still")]
    if marks:
        state = None
        for t, text in marks:
            if t > at:
                break
            state = (t, text == "simwalk still: begin")
        return bool(state and state[1] and at - state[0] >= STILL_WINDOW)
    return not any(at - STILL_WINDOW <= t < at and text.startswith(ACTIVITY) for t, text in log)


def reloads(log):
    findings = []
    for t, text in log:
        m = RELOADS.match(text)
        if m and int(m[1]) > 0 and still(log, t):
            findings.append(f"reloads: {m[1]} loaded again within 1 s of arriving on a still screen ({text[:80]}…)")
    return findings


def no_load_asks(text):
    """(total, {kind: count}, top screen) of a line's "asks with no load" part, or None."""
    m = NO_LOAD.search(text)
    if not m:
        return None
    kinds = {}
    for part in m[2].split(", "):
        k = NO_LOAD_KIND.match(part.strip())
        if k:
            kinds[k[1]] = int(k[2])
    return int(m[1]), kinds, m[3]


def no_loads(log, expected=None):
    """Refused asks of the top screen's own kind. Other refused asks go to `expected` if given."""
    findings = []
    for _, text in log:
        asks = no_load_asks(text)
        if not asks:
            continue
        _, kinds, top = asks
        for kind, n in kinds.items():
            if n <= 0:
                continue
            if top in OWN_KINDS.get(kind, ()):
                findings.append(f"noload: {kind} {n} with top {top} ({text[:80]}…)")
            elif expected is not None:
                expected.append(f"noload expected: {kind} {n} with top {top}")
    return findings


def stalls(log):
    return [f"stall: {text}" for _, text in log if text == "move start: started at stall"]


def steps(log):
    findings = [f"steps: {text}" for _, text in log if text.startswith("simwalk step ") and ": ok" not in text]
    if not any(text == "simwalk done" for _, text in log):
        findings.append("steps: no 'simwalk done' line (the app crashed, quit or got stuck)")
    return findings


def drift(log, tolerance=0.01):
    """Report only (CLA-393): the traced ticks where a screen is drawn at another side than its
    clocked side computed ("last … drawn …"). One finding per trace, at its first such tick."""
    findings, seen = [], set()
    side = re.compile(r"^(.+) (-?\d+(?:\.\d+)?)$")
    for _, text in log:
        m = TRACE.match(text)
        if not m or (m[1], m[2]) in seen:
            continue
        for tick in m[5].split(";"):
            parts = re.match(r"^\s*(\S+) .* last (.*) drawn (.*)$", tick)
            if not parts:
                continue
            last, drawn = ({k[1]: float(k[2]) for k in map(side.match, p.strip().split(", ")) if k} for p in parts.group(2, 3))
            off = [f"{k} drawn {v:g}, computed {last[k]:g}" for k, v in sorted(drawn.items()) if k in last and abs(v - last[k]) > tolerance]
            if off:
                seen.add((m[1], m[2]))
                findings.append(f"drift: move {m[1]} seq {m[2]} at {parts[1]} ms: " + "; ".join(off))
                break
    return [f"drift: {len(findings)} found (report only)"] + ["  " + f for f in findings]


def checked(log):
    """The log without the sampled second pass (CLA-385, Codex on #1138): from "simwalk sample:
    <name> <seconds>" to "simwalk sample pass back to main", or to the end if that never comes.
    `sample` slows the app there, so its moves, stalls and loads are not the walk's numbers."""
    out, sampling = [], False
    for t, text in log:
        if SAMPLE_START.match(text):
            sampling = True
        elif sampling and text.startswith("simwalk sample pass back to main"):
            sampling = False
        elif not sampling:
            out.append((t, text))
    return out


def split_landing(log):
    """(outside, inside) the "Back at landing" block (CLA-393): from "simwalk back at landing:
    begin" to its summary line "simwalk back at landing: albums ...". Its Back is sent 30 ms
    after a read answers, so a move started at stall is expected there and gets its own line."""
    outside, inside, within = [], [], False
    for t, text in log:
        if text == "simwalk back at landing: begin":
            within = True
        elif within and text.startswith("simwalk back at landing: albums "):
            within = False
        (inside if within else outside).append((t, text))
    return outside, inside


def landing_stalls(log):
    return stalls(split_landing(checked(log))[1])


def run(text, gates, walk=True):
    """(failed, report lines)."""
    log = lines(text)
    expected = []
    base = checked(log)
    outside, inside = split_landing(base)
    found = {"bounce": bounces(base), "reloads": reloads(base), "noload": no_loads(base, expected), "stall": stalls(outside)}
    probe = next((m for _, text in log for m in [PROBE.match(text)] if m), None)
    report = [f"runner speed: probe main {probe[1]} ms, off main {probe[2]} ms (report only)" if probe
              else "runner speed: no probe line"]
    failed = False
    for name in CHECKS:
        gated = name in gates
        report.append(f"{name}: {len(found[name])} found ({'gate' if gated else 'report only'})")
        report += ["  " + f for f in found[name]]
        if name == "noload":
            report += ["  " + e for e in expected]
        if name == "stall":
            report.append(f"stall at a Back during a landing: {len(stalls(inside))} (report only, expected there)")
        failed |= gated and bool(found[name])
    report += drift(base)
    if walk:
        missing = steps(log)
        report.append(f"steps: {len(missing)} found (gate)")
        report += ["  " + f for f in missing]
        failed |= bool(missing)
    return failed, report


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("log")
    parser.add_argument("--gate", default="", help="comma list of checks that fail the run: " + ",".join(CHECKS))
    args = parser.parse_args()
    gates = {g for g in args.gate.split(",") if g}
    unknown = gates - set(CHECKS)
    if unknown:
        parser.error("unknown checks: " + ",".join(sorted(unknown)))
    with open(args.log, encoding="utf-8", errors="replace") as f:
        failed, report = run(f.read(), gates)
    print("\n".join(report))
    print("RESULT " + ("fail" if failed else "pass"))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
