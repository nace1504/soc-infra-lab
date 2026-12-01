#!/usr/bin/env python3
"""Kiểm thử cục bộ TLS của configs/wazuh/integrations/custom-socwebhook.py (2026-11-28).

Chỉ chạy trên 127.0.0.1 với CA + chứng chỉ GIẢ sinh tạm bằng openssl (thư mục tạm, xoá khi xong) — không gửi gì
sang SOAR thật, không đụng VM. Chạy:  python -I tests/host/test_socwebhook_tls.py   (cần `openssl` trong PATH)

Ca kiểm:
  1. https + CA đúng + SAN IP:127.0.0.1         → gửi được 1 lần, HMAC khớp, exit 0
  2. https + CA_FILE là CA KHÁC                  → exit 1, server không nhận request nào, log "lỗi chứng chỉ", không thử lại
  3. https + CA đúng nhưng SAN không có 127.0.0.1 → exit 1 (kiểm tên/IP), không thử lại
  4. https + thiếu file CA                       → exit 1, không mở kết nối
  5. https + 5xx                                 → thử lại đủ 4 lần (TLS vẫn verify mỗi lần)
  6. http (mock)                                 → vẫn gửi được; scheme lạ (ftp) bị từ chối
  7. header (2026-11-28): X-SOC-Webhook-Key = secret, X-SOC-Timestamp là epoch giây nguyên, chữ ký = HMAC(body nhận được)
  8. 401 (thiếu/sai key)                         → chỉ 1 lần, không thử lại; 400 cũng vậy
  9. 429                                         → thử lại đủ 4 lần
 10. log integrations không chứa secret/X-SOC-Webhook-Key ở mọi ca trên
 11. body (2026-11-28): {"source":"wazuh","source_mode":"live","alert":<alert gốc>}; X-SOC-Signature = HMAC của đúng
     bytes nhận được (bọc), không phải của alert trần; Content-Length khớp
 12. V2 (2026-12-01, W-05): X-SOC-Signature-V2 = hex TRẦN HMAC(secret, X-SOC-Timestamp + "." + body) gửi song song V1;
     V1 không đổi; retry giữ cùng timestamp/V2
"""
import hashlib, hmac, http.server, json, os, shutil, ssl, subprocess, sys, tempfile, threading, unittest

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPT = os.path.join(REPO, "configs", "wazuh", "integrations", "custom-socwebhook.py")
SECRET = "test-secret-" + "x" * 32  # giả, chỉ dùng trong test
ALERT = {"id": "1795638887.1", "rule": {"id": "100101", "level": 10, "description": "SQLi thử — mô tả có dấu"},
         "agent": {"name": "web01"}}


def sh(*a, cwd):
    subprocess.run(a, cwd=cwd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def make_pki(d):
    """ca.pem/ca.key, other-ca.pem, srv.pem/srv.key (SAN IP:127.0.0.1), badsan.pem/badsan.key (SAN DNS:other.example)."""
    for ca in ("ca", "other-ca"):
        sh("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1", "-subj", f"/CN=test-{ca}",
           "-keyout", f"{ca}.key", "-out", f"{ca}.pem",
           "-addext", "basicConstraints=critical,CA:TRUE", "-addext", "keyUsage=critical,keyCertSign,cRLSign", cwd=d)
    for name, san in (("srv", "IP:127.0.0.1"), ("badsan", "DNS:other.example")):
        with open(os.path.join(d, f"{name}.ext"), "w") as f:
            f.write(f"subjectAltName={san}\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n")
        sh("openssl", "req", "-newkey", "rsa:2048", "-nodes", "-subj", f"/CN={name}", "-keyout", f"{name}.key",
           "-out", f"{name}.csr", cwd=d)
        sh("openssl", "x509", "-req", "-in", f"{name}.csr", "-CA", "ca.pem", "-CAkey", "ca.key", "-CAcreateserial",
           "-days", "1", "-extfile", f"{name}.ext", "-out", f"{name}.pem", cwd=d)


class Receiver:
    """Server nhận webhook tối giản (HTTP hoặc HTTPS) trên 127.0.0.1, cổng ngẫu nhiên."""

    def __init__(self, certfile=None, keyfile=None, status=200):
        self.hits, self.sig_ok, self.headers, self.bodies = 0, [], [], []
        outer = self

        class H(http.server.BaseHTTPRequestHandler):
            def do_POST(self):
                body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
                want = "sha256=" + hmac.new(SECRET.encode(), body, hashlib.sha256).hexdigest()
                outer.hits += 1
                outer.sig_ok.append(hmac.compare_digest(want, self.headers.get("X-SOC-Signature", "")))
                outer.headers.append(self.headers)
                outer.bodies.append(body)  # Message: get() không phân biệt hoa thường
                self.send_response(status); self.end_headers()

            def log_message(self, *a):
                pass

        self.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.scheme = "http"
        if certfile:
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.load_cert_chain(certfile, keyfile)
            self.srv.socket = ctx.wrap_socket(self.srv.socket, server_side=True)
            self.scheme = "https"
        self.url = f"{self.scheme}://127.0.0.1:{self.srv.server_address[1]}/api/webhook/wazuh"
        threading.Thread(target=self.srv.serve_forever, daemon=True).start()

    def close(self):
        self.srv.shutdown(); self.srv.server_close()


class TlsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not shutil.which("openssl"):
            raise unittest.SkipTest("cần openssl trong PATH")
        cls.d = tempfile.mkdtemp(prefix="socwebhook-tls-")
        make_pki(cls.d)
        cls.alert = os.path.join(cls.d, "alert.json")
        with open(cls.alert, "w", encoding="utf-8") as f:
            json.dump(ALERT, f)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.d, ignore_errors=True)

    def p(self, n):
        return os.path.join(self.d, n)

    def run_hook(self, url, ca="ca.pem"):
        logf = self.p("integrations.log")
        open(logf, "w").close()
        env = dict(os.environ, SOC_WEBHOOK_CA_FILE=self.p(ca), SOC_WEBHOOK_LOG=logf, SOC_WEBHOOK_DELAYS="0,0,0,0")
        r = subprocess.run([sys.executable, "-I", SCRIPT, self.alert, SECRET, url], env=env, timeout=60,
                           capture_output=True, text=True)
        with open(logf, encoding="utf-8") as f:
            log = f.read()
        for out in (log, r.stdout, r.stderr):  # ca 10: secret không bao giờ lọt ra log/stdout/stderr
            self.assertNotIn(SECRET, out); self.assertNotIn("X-SOC-Webhook-Key", out)
        return r.returncode, log

    def test_1_trusted_ca_ok(self):
        s = Receiver(self.p("srv.pem"), self.p("srv.key"))
        try:
            code, log = self.run_hook(s.url)
        finally:
            s.close()
        self.assertEqual(code, 0, log)
        self.assertEqual(s.hits, 1); self.assertEqual(s.sig_ok, [True])
        self.assertIn("HTTP 200", log)
        self.assertRegex(log, r"lần 1: HTTP 200 \(\d+ ms\)")

    def test_2_untrusted_ca_rejected(self):
        s = Receiver(self.p("srv.pem"), self.p("srv.key"))
        try:
            code, log = self.run_hook(s.url, ca="other-ca.pem")
        finally:
            s.close()
        self.assertEqual(code, 1); self.assertEqual(s.hits, 0)
        self.assertIn("lỗi chứng chỉ TLS", log); self.assertIn("không thử lại", log)
        self.assertEqual(log.count("lần "), 1, log)

    def test_3_san_mismatch_rejected(self):
        s = Receiver(self.p("badsan.pem"), self.p("badsan.key"))
        try:
            code, log = self.run_hook(s.url)
        finally:
            s.close()
        self.assertEqual(code, 1); self.assertEqual(s.hits, 0)
        self.assertIn("lỗi chứng chỉ TLS", log)

    def test_4_missing_ca_no_send(self):
        s = Receiver(self.p("srv.pem"), self.p("srv.key"))
        try:
            code, log = self.run_hook(s.url, ca="khong-co.pem")
        finally:
            s.close()
        self.assertEqual(code, 1); self.assertEqual(s.hits, 0)
        self.assertIn("thiếu/hỏng CA", log)

    def test_5_https_5xx_retries(self):
        s = Receiver(self.p("srv.pem"), self.p("srv.key"), status=503)
        try:
            code, log = self.run_hook(s.url)
        finally:
            s.close()
        self.assertEqual(code, 1); self.assertEqual(s.hits, 4); self.assertIn("BỎ sau 4 lần", log)

    def test_6_http_mock_and_bad_scheme(self):
        s = Receiver()
        try:
            code, log = self.run_hook(s.url, ca="khong-co.pem")  # http không cần CA
        finally:
            s.close()
        self.assertEqual(code, 0, log); self.assertEqual(s.hits, 1)
        code, log = self.run_hook("ftp://127.0.0.1/x")
        self.assertEqual(code, 1); self.assertIn("không hỗ trợ", log)

    def test_7_headers_key_timestamp_signature(self):
        s = Receiver(self.p("srv.pem"), self.p("srv.key"))
        try:
            code, log = self.run_hook(s.url)
        finally:
            s.close()
        self.assertEqual(code, 0, log); self.assertEqual(s.sig_ok, [True])
        h = s.headers[0]
        self.assertEqual(h.get("X-SOC-Webhook-Key"), SECRET)
        self.assertRegex(h.get("X-SOC-Timestamp", ""), r"^\d{10}$")  # epoch giây, số nguyên
        self.assertEqual(h.get("X-SOC-Alert-Id"), ALERT["id"]); self.assertEqual(h.get("X-SOC-Rule-Id"), "100101")

    def test_8_4xx_no_retry(self):
        for status in (401, 400):
            s = Receiver(self.p("srv.pem"), self.p("srv.key"), status=status)
            try:
                code, log = self.run_hook(s.url)
            finally:
                s.close()
            self.assertEqual(code, 1); self.assertEqual(s.hits, 1, f"HTTP {status} bị thử lại")
            self.assertIn(f"lần 1: HTTP {status}", log); self.assertNotIn("lần 2", log)

    def test_9_429_retries(self):
        s = Receiver(self.p("srv.pem"), self.p("srv.key"), status=429)
        try:
            code, log = self.run_hook(s.url)
        finally:
            s.close()
        self.assertEqual(code, 1); self.assertEqual(s.hits, 4); self.assertIn("BỎ sau 4 lần", log)

    def test_11_live_envelope_signed_bytes(self):
        s = Receiver(self.p("srv.pem"), self.p("srv.key"))
        try:
            code, log = self.run_hook(s.url)
        finally:
            s.close()
        self.assertEqual(code, 0, log)
        raw, h = s.bodies[0], s.headers[0]
        self.assertEqual(int(h["Content-Length"]), len(raw))
        env = json.loads(raw.decode("utf-8"))
        self.assertEqual(set(env), {"source", "source_mode", "alert"})
        self.assertEqual(env["source"], "wazuh"); self.assertEqual(env["source_mode"], "live")
        self.assertEqual(env["alert"], ALERT)  # alert gốc nguyên vẹn (rule.id, rule.level, rule.description…)
        want = "sha256=" + hmac.new(SECRET.encode(), raw, hashlib.sha256).hexdigest()
        self.assertEqual(h["X-SOC-Signature"], want)  # ký trên bytes thực gửi
        bare = json.dumps(ALERT, ensure_ascii=False, separators=(",", ":")).encode()
        self.assertNotEqual(want, "sha256=" + hmac.new(SECRET.encode(), bare, hashlib.sha256).hexdigest())

    def test_12_signature_v2_alongside_v1(self):
        """W-05 (2026-12-01): X-SOC-Signature-V2 = hex trần HMAC(secret, ts + "." + body), ts = header X-SOC-Timestamp;
        V1 giữ nguyên công thức cũ; V2 khác V1; retry gửi cùng (ts, V2) và V2 vẫn khớp."""
        s = Receiver(self.p("srv.pem"), self.p("srv.key"), status=503)   # 503 → 4 lần gửi để kiểm retry
        try:
            code, log = self.run_hook(s.url)
        finally:
            s.close()
        self.assertEqual(s.hits, 4, log)
        for raw, h in zip(s.bodies, s.headers):
            ts = h.get("X-SOC-Timestamp", "")
            self.assertRegex(ts, r"^\d{10}$")
            v1 = "sha256=" + hmac.new(SECRET.encode(), raw, hashlib.sha256).hexdigest()
            v2 = hmac.new(SECRET.encode(), ts.encode() + b"." + raw, hashlib.sha256).hexdigest()   # hex trần
            self.assertEqual(h.get("X-SOC-Signature"), v1)        # V1 không đổi
            self.assertEqual(h.get("X-SOC-Signature-V2"), v2)     # V2 đúng công thức
            self.assertNotEqual(v1, v2)
            self.assertRegex(h.get("X-SOC-Signature-V2", ""), r"^[0-9a-f]{64}$")   # không tiền tố sha256=
        self.assertEqual(len({h["X-SOC-Timestamp"] for h in s.headers}), 1)       # retry giữ timestamp
        self.assertEqual(len({h["X-SOC-Signature-V2"] for h in s.headers}), 1)
        self.assertNotIn(SECRET, log)


if __name__ == "__main__":
    unittest.main(verbosity=2)
