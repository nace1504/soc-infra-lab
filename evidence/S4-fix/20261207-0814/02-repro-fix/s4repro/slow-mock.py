#!/usr/bin/env python3
"""slow-mock.py — SIMULATED SLOW SOAR receiver for the S4 lost-alert reproduction (NOT the real SOAR).

Stands in for the real SOAR webhook endpoint, which on 2026-12-03 took ~12.5 s/alert (attempt-1 TimeoutError
10 s + retry 200). This mock deliberately responds SLOWLY (fixed delay, env SLOW_DELAY seconds) so that a burst
of alerts builds a visible, sequential integratord backlog — the exact precondition of the 2026-12-03 loss.

It does NOT verify the HMAC signature (irrelevant to the queue/restart bug). It records EVERY alert actually
DELIVERED to it, one JSON line per alert, into MOCK_OUT. Comparing that record against the alerts GENERATED in
alerts.json is how we detect whether an Active-Response alert was lost.

Listens on 127.0.0.1:<MOCK_PORT> (HTTP). Local only — nothing leaves wazuh01.
"""
import json, os, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("MOCK_PORT", "18443"))
OUT = os.environ.get("MOCK_OUT", "/tmp/s4repro/slow-mock-recv.jsonl")
DELAY = float(os.environ.get("SLOW_DELAY", "3"))
os.makedirs(os.path.dirname(OUT), exist_ok=True)


class H(BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length", "0") or 0)
        body = self.rfile.read(n)
        aid = self.headers.get("X-SOC-Alert-Id", "?")
        rid = self.headers.get("X-SOC-Rule-Id", "?")
        time.sleep(DELAY)                      # <-- simulated slow SOAR
        rec = {"recv_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
               "alert_id": aid, "rule_id": rid, "delay_s": DELAY}
        with open(OUT, "a", encoding="utf-8") as f:
            f.write(json.dumps(rec) + "\n")
        self.send_response(200); self.end_headers(); self.wfile.write(b"ok\n")

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    print(f"slow-mock on 127.0.0.1:{PORT} delay={DELAY}s out={OUT}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
