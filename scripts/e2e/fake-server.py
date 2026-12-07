#!/usr/bin/env python3
"""The fake server of the paid-flow e2e test (app-e2e.yml), on 127.0.0.1:8787.

It answers as api.getmypod.app does for a launch build, and serves the launch feed:
- GET /v1/status: {"state": "locked"} until this Mac is paid, then "active".
- POST /v1/open: a new one-time code. Each open after the second makes the Mac paid 4 s
  later (the test cancels the first two: Sign in in Settings, then Join myPod).
- POST /v1/signout: the Mac is not paid any more.
- POST /v1/key: the test's key (KEY) makes the Mac paid at once; another key changes nothing.
- GET /launch/latest.json: {"build": FEED_BUILD} (env, 0 = no file).
Each request is one line on stdout. No real data: no device ID is printed.
"""
import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

KEY = "E2E-test-key-" + "a" * 30  # E2EConfig.key in Clasify/E2ETest.swift
FEED_BUILD = int(os.environ.get("FEED_BUILD", "0"))
lock = threading.Lock()
opens = 0
paid_at = None


class Handler(BaseHTTPRequestHandler):
    def answer(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
        device = "yes" if self.headers.get("Authorization", "").startswith("Device ") else "no"
        print(f"{time.strftime('%H:%M:%S')} {self.command} {self.path} device={device} -> {status} {body}", flush=True)

    def status(self):
        with lock:
            paid = paid_at is not None and time.time() >= paid_at
        if paid:
            return self.answer(200, {"state": "active", "account": "e2e-test", "email": "e***@example.com",
                                     "since": int(time.time() * 1000), "macs": 1})
        return self.answer(200, {"state": "locked"})

    def do_GET(self):
        if self.path == "/v1/status":
            return self.status()
        if self.path == "/launch/latest.json":
            if FEED_BUILD <= 0:
                return self.answer(404, {})
            return self.answer(200, {"build": FEED_BUILD, "date": "2026-12-07", "file": f"myPod-{FEED_BUILD}.dmg",
                                     "url": f"https://dl.getmypod.app/launch/myPod-{FEED_BUILD}.dmg"})
        self.answer(404, {})

    def do_POST(self):
        global opens, paid_at
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length)
        if self.path == "/v1/open":
            with lock:
                opens += 1
                if opens >= 3:
                    paid_at = time.time() + 4
                code = f"E2ECODE{opens}"
            return self.answer(200, {"code": code})
        if self.path == "/v1/signout":
            with lock:
                paid_at = None
            return self.answer(200, {"state": "locked"})
        if self.path == "/v1/key":
            try:
                good = json.loads(body or b"{}").get("k") == KEY
            except ValueError:
                good = False
            with lock:
                if good:
                    paid_at = time.time()
            print(f"key {'right' if good else 'wrong'}", flush=True)
            return self.status()
        self.answer(404, {})

    def log_message(self, *args):
        pass


ThreadingHTTPServer(("127.0.0.1", 8787), Handler).serve_forever()
