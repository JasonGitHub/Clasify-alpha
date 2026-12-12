#!/usr/bin/env python3
"""Reads the newest TestFlight crash reports of the iPhone app from the App Store Connect API
and prints, for each one, only the crash reason and the stack of the crashed thread.

The job log of a public repository is public. So this script never prints a tester's name or
email, the feedback comment, the device model, an identifier of the device or the report, or
a secret. It prints lines of the crash log only when they match the allow list below.

Standard library and the `openssl` command only. Environment: ASC_KEY_FILE (path of the .p8
key), ASC_KEY_ID, ASC_ISSUER_ID, BUNDLE_ID, and LIMIT (how many reports, newest first).
"""
import base64
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.appstoreconnect.apple.com"


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der: bytes) -> bytes:
    """An ECDSA signature from DER (two INTEGERs in a SEQUENCE) to the 64 bytes that JWT wants."""
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        if der[i] != 0x02:
            raise ValueError("not an ECDSA signature")
        n = der[i + 1]
        parts.append(int.from_bytes(der[i + 2:i + 2 + n], "big").to_bytes(32, "big"))
        i += 2 + n
    return parts[0] + parts[1]


def token() -> str:
    head = {"alg": "ES256", "kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}
    now = int(time.time())
    body = {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}
    signed = b64(json.dumps(head).encode()) + "." + b64(json.dumps(body).encode())
    der = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", os.environ["ASC_KEY_FILE"]],
        input=signed.encode(), capture_output=True, check=True).stdout
    return signed + "." + b64(der_to_raw(der))


def get(path: str, bearer: str):
    request = urllib.request.Request(API + path, headers={"Authorization": "Bearer " + bearer})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        # The status and Apple's error codes only: an error body can repeat request details.
        try:
            codes = [e.get("code", "?") for e in json.load(error).get("errors", [])]
        except Exception:
            codes = []
        print(f"::error::App Store Connect answered {error.code} for {path.split('?')[0]} {codes}")
        sys.exit(1)


# Lines of a text crash report that are safe and useful. Everything else is dropped.
KEEP = re.compile(
    r"^(Version|Code Type|Role|Exception Type|Exception Subtype|Exception Codes|Exception Note|"
    r"Exception Message|Termination Reason|Termination Description|Triggered by Thread|"
    r"Application Specific Information|Last Exception Backtrace|Thread \d+ Crashed|"
    r"Thread \d+ name|Crashed Thread)\b")
FRAME = re.compile(r"^\d+\s+\S")  # "0   myPod   0x... symbol + 12"
MAX_FRAMES = 40


def from_text(text: str) -> list[str]:
    out, block, frames = [], False, 0
    for line in text.splitlines():
        if KEEP.match(line):
            out.append(line)
            block = line.startswith(("Last Exception Backtrace", "Thread")) and "name" not in line.split(":")[0]
            if line.startswith("Application Specific Information"):
                block = True
            frames = 0
        elif block and line.strip() == "":
            block = False
        elif block and frames < MAX_FRAMES:
            # A frame line, or the text under "Application Specific Information".
            if FRAME.match(line) or not line.startswith(("Thread", "Binary Images")):
                out.append("    " + line.strip()[:300])
                frames += 1
    return out


def from_ips(report: dict) -> list[str]:
    """The newer JSON crash report (.ips body)."""
    out = []
    exception = report.get("exception", {})
    out.append(f"Exception Type: {exception.get('type', '?')} ({exception.get('signal', '?')})")
    if exception.get("codes"):
        out.append(f"Exception Codes: {exception['codes']}")
    if exception.get("subtype"):
        out.append(f"Exception Subtype: {str(exception['subtype'])[:300]}")
    termination = report.get("termination", {})
    if termination:
        out.append(f"Termination Reason: {termination.get('namespace', '?')} {termination.get('code', '?')} "
                   f"{str(termination.get('indicator', ''))[:200]}")
    for key, value in (report.get("asi") or {}).items():
        out.append(f"Application Specific Information ({key}): {str(value)[:600]}")
    images = report.get("usedImages", [])

    def frame(f: dict) -> str:
        index = f.get("imageIndex", -1)
        image = images[index].get("name", "?") if 0 <= index < len(images) else "?"
        where = f.get("symbol") or hex(f.get("imageOffset", 0))
        source = f" ({f['sourceFile']}:{f.get('sourceLine', '?')})" if f.get("sourceFile") else ""
        return f"    {image}  {where} + {f.get('symbolLocation', 0)}{source}"

    last = report.get("lastExceptionBacktrace")
    if last:
        out.append("Last Exception Backtrace:")
        out += [frame(f) for f in last[:MAX_FRAMES]]
    for number, thread in enumerate(report.get("threads", [])):
        if thread.get("triggered"):
            out.append(f"Thread {number} Crashed ({thread.get('queue', '?')}):")
            out += [frame(f) for f in thread.get("frames", [])[:MAX_FRAMES]]
    return out


def reason(text: str) -> list[str]:
    stripped = text.lstrip()
    if stripped.startswith("{"):
        # An .ips file is one JSON line of metadata, then the JSON report.
        first, _, rest = stripped.partition("\n")
        for candidate in (rest, stripped):
            try:
                report = json.loads(candidate)
                if "exception" in report or "threads" in report:
                    try:
                        build = json.loads(first).get("build_version")
                    except Exception:
                        build = None
                    return ([f"Build: {build}"] if build else []) + from_ips(report)
            except Exception:
                continue
    return from_text(text)


def main() -> None:
    bearer = token()
    bundle = urllib.parse.quote(os.environ["BUNDLE_ID"])
    apps = get(f"/v1/apps?filter[bundleId]={bundle}&fields[apps]=bundleId&limit=5", bearer)["data"]
    if not apps:
        print("::error::No app with this bundle ID in App Store Connect.")
        sys.exit(1)
    limit = max(1, min(int(os.environ.get("LIMIT", "5")), 20))
    # The Mac app is in the same app record (same bundle ID), so ask for iPhone reports only.
    query = f"filter[devicePlatform]=IOS&sort=-createdDate&limit={limit}&fields[betaFeedbackCrashSubmissions]=createdDate"
    crashes = get(f"/v1/apps/{apps[0]['id']}/betaFeedbackCrashSubmissions?{query}", bearer)["data"]
    print(f"{len(crashes)} crash report(s), newest first.")
    for number, crash in enumerate(crashes, 1):
        created = crash.get("attributes", {}).get("createdDate", "?")
        print(f"\n===== Crash {number}, sent {created} (UTC as Apple gives it) =====")
        log = get(f"/v1/betaFeedbackCrashSubmissions/{crash['id']}/crashLog?fields[betaCrashLogs]=logText", bearer)
        text = (log.get("data") or {}).get("attributes", {}).get("logText") or ""
        lines = reason(text)
        if lines:
            print("\n".join(lines))
        else:
            # Nothing matched: say only the shape of the log, never its content.
            print(f"No known crash lines found. The log has {len(text.splitlines())} lines and starts with "
                  f"{'JSON' if text.lstrip().startswith('{') else 'text'}.")


if __name__ == "__main__":
    main()
