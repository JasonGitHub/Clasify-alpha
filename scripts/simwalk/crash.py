#!/usr/bin/env python3
"""Prints the head of an iOS crash report (.ips): the exception, the termination reason and the
first frames of the crashed thread. Plain Python, no packages. Usage: crash.py report.ips"""
import json
import sys

FRAMES = 15


def summary(text):
    """Lines that say why and where the app ended, from the text of an .ips file."""
    head, _, rest = text.partition("\n")
    try:
        body = json.loads(rest)
    except ValueError:
        return ["crash: not a JSON .ips report; first lines:"] + text.splitlines()[:FRAMES]
    out = []
    try:
        out.append("crash: app " + str(json.loads(head).get("app_name", "?")))
    except ValueError:
        pass
    exc = body.get("exception") or {}
    if exc:
        out.append(f"crash: exception {exc.get('type', '?')} {exc.get('signal', '')} {exc.get('subtype', '')}".rstrip())
    term = body.get("termination") or {}
    if term:
        out.append(f"crash: termination {term.get('namespace', '?')} {term.get('indicator', '')}".rstrip())
        for line in (term.get("reasons") or [])[:3]:
            out.append("crash: reason " + str(line))
    images = body.get("usedImages") or []
    threads = body.get("threads") or []
    crashed = next((t for t in threads if t.get("triggered")), None)
    if crashed is None:
        out.append("crash: no crashed thread in the report")
        return out
    out.append(f"crash: thread {threads.index(crashed)} {crashed.get('queue', crashed.get('name', ''))}".rstrip())
    for i, frame in enumerate((crashed.get("frames") or [])[:FRAMES]):
        index = frame.get("imageIndex")
        image = images[index].get("name", "?") if isinstance(index, int) and index < len(images) else "?"
        symbol = frame.get("symbol", "?")
        out.append(f"crash: {i:2} {image} {symbol} +{frame.get('symbolLocation', frame.get('imageOffset', ''))}")
    return out


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8", errors="replace") as f:
        print("\n".join(summary(f.read())))
