#!/usr/bin/env python3
"""webhook-mock — mock receiver tối giản của nhóm SOAR (T085), chạy trên wazuh01 khi .env không có SOAR_WEBHOOK_URL thật.

Nghe 127.0.0.1:<port> (mặc định 8443, HTTP), nhận POST, kiểm HMAC (X-SOC-Signature = sha256=HMAC(secret, body)),
ghi mỗi alert một dòng JSONL vào /var/log/soc-webhook-mock/alerts.jsonl:
  {"recv_utc", "sig_ok", "source_mode", "rule_id", "level", "description", "agent", "srcip", "alert_id"}
Trả 200 nếu chữ ký đúng, 401 nếu sai. Secret đọc từ /etc/soc-webhook-mock/secret (600 root, systemd LoadCredential).
"""
import hashlib, hmac, json, os, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("MOCK_PORT", "8443"))
OUT = os.environ.get("MOCK_OUT", "/var/log/soc-webhook-mock/alerts.jsonl")
cred = os.path.join(os.environ.get("CREDENTIALS_DIRECTORY", "/etc/soc-webhook-mock"), "secret")
SECRET = open(cred, encoding="utf-8").read().strip().encode("utf-8")


class H(BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length", "0") or 0)
        body = self.rfile.read(n)
        want = "sha256=" + hmac.new(SECRET, body, hashlib.sha256).hexdigest()
        ok = hmac.compare_digest(want, self.headers.get("X-SOC-Signature", ""))
        try:
            a = json.loads(body)
        except ValueError:
            a = {}
        mode = a.get("source_mode") if isinstance(a, dict) else None
        if isinstance(a, dict) and isinstance(a.get("alert"), dict):  # body bọc (2026-11-28): {"source","source_mode","alert"}
            a = a["alert"]
        rec = {"recv_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "sig_ok": ok, "source_mode": mode,
               "rule_id": a.get("rule", {}).get("id"), "level": a.get("rule", {}).get("level"),
               "description": a.get("rule", {}).get("description"), "agent": a.get("agent", {}).get("name"),
               "srcip": a.get("data", {}).get("srcip"), "alert_id": a.get("id")}
        with open(OUT, "a", encoding="utf-8") as f:
            f.write(json.dumps(rec, ensure_ascii=False) + "\n")
        self.send_response(200 if ok else 401); self.end_headers(); self.wfile.write(b"ok\n" if ok else b"bad signature\n")

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
