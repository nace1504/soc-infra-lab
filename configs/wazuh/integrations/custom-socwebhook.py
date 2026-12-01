#!/usr/bin/env python3
"""custom-socwebhook — integration Wazuh (integratord) đẩy alert tới webhook của nhóm SOAR (T084).

Wazuh gọi: custom-socwebhook <alert_file> <api_key> <hook_url> [...]
  - body   : (2026-11-28, SOAR yêu cầu) JSON bọc, UTF-8, compact:
             {"source":"wazuh","source_mode":"live","alert":{<alert Wazuh gốc, alert_format=json>}}
             S1/S5… là sự kiện thật do agent Wazuh phát hiện → luôn "live". Serialize MỘT lần; ký và gửi đúng bytes đó.
  - header : X-SOC-Signature: sha256=<hex HMAC-SHA256(secret=api_key, body)>
             X-SOC-Webhook-Key: <api_key> (2026-11-28, SOAR yêu cầu; thiếu → 401) — cùng khoá ký HMAC, KHÔNG BAO GIỜ ghi log
             X-SOC-Timestamp: <unix giây, số nguyên — không nằm trong chuỗi ký V1>, X-SOC-Alert-Id: <alert id>,
             X-SOC-Rule-Id: <rule id>
             X-SOC-Signature-V2 (2026-12-01, W-05): <hex TRẦN HMAC-SHA256(secret, "<X-SOC-Timestamp>" + "." + body)> — KHÔNG
             có tiền tố "sha256=" (khác V1): SOAR kiểm V2 mỗi khi header có mặt (kể cả khi chưa bắt buộc) và trả 401
             "invalid webhook HMAC v2 signature" với dạng có tiền tố (đo 2026-12-01)
             — gửi SONG SONG với V1 (V1 không đổi); cùng khoá; timestamp = đúng giá trị header X-SOC-Timestamp.
  - retry  : 4 lần (0, 2, 4, 8 s) khi lỗi mạng, HTTP 429 hoặc HTTP >= 500; 4xx khác (401, 400, …) thì không thử lại.
  - TLS (2026-11-28): hook_url https:// → kiểm chứng chỉ server CHỈ bằng CA tin cậy của webhook
             (CA_FILE = /var/ossec/etc/soar-webhook-ca.pem, configure.sh cài từ file mà SOAR_WEBHOOK_CA trong .env
             trỏ tới) + kiểm tên/IP trong SAN. Thiếu CA → không gửi. Lỗi chứng chỉ → không thử lại. Không bao giờ
             tắt verify. http:// chỉ còn cho mock 127.0.0.1 (SOAR_WEBHOOK_MOCK=1); scheme khác bị từ chối.
Log (không bí mật) vào /var/ossec/logs/integrations.log.
Biến môi trường chỉ dùng cho kiểm thử cục bộ (tests/host/test_socwebhook_tls.py): SOC_WEBHOOK_CA_FILE, SOC_WEBHOOK_LOG,
SOC_WEBHOOK_DELAYS (vd. "0,0,0,0").
"""
import hashlib, hmac, json, os, ssl, sys, time, urllib.error, urllib.parse, urllib.request

LOG = os.environ.get("SOC_WEBHOOK_LOG", "/var/ossec/logs/integrations.log")
CA_FILE = os.environ.get("SOC_WEBHOOK_CA_FILE", "/var/ossec/etc/soar-webhook-ca.pem")
DELAYS = [int(x) for x in os.environ.get("SOC_WEBHOOK_DELAYS", "0,2,4,8").split(",")]


def log(msg):
    try:
        with open(LOG, "a", encoding="utf-8") as f:
            f.write(time.strftime("%Y/%m/%d %H:%M:%S", time.gmtime()) + " custom-socwebhook: " + msg + "\n")
    except OSError:
        pass


def tls_context():
    """SSLContext chỉ tin CA_FILE (không dùng kho CA hệ thống), verify + check_hostname bật, TLS >= 1.2."""
    if not os.path.isfile(CA_FILE):
        raise FileNotFoundError(CA_FILE)
    ctx = ssl.create_default_context(ssl.Purpose.SERVER_AUTH, cafile=CA_FILE)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_2
    assert ctx.verify_mode == ssl.CERT_REQUIRED and ctx.check_hostname
    return ctx


def main():
    if len(sys.argv) < 4:
        log("thiếu tham số"); return 1
    alert_file, secret, url = sys.argv[1], sys.argv[2], sys.argv[3]
    scheme = urllib.parse.urlsplit(url).scheme.lower()
    ctx = None
    if scheme == "https":
        try:
            ctx = tls_context()
        except (OSError, ssl.SSLError) as e:
            log(f"không gửi: thiếu/hỏng CA tin cậy của webhook {CA_FILE} ({type(e).__name__})"); return 1
    elif scheme != "http":
        log(f"không gửi: scheme '{scheme}' không hỗ trợ (chỉ https, hoặc http cho mock)"); return 1
    with open(alert_file, "rb") as f:
        raw = f.read()
    try:
        alert = json.loads(raw)
    except ValueError:
        log("alert không phải JSON"); return 1
    envelope = {"source": "wazuh", "source_mode": "live", "alert": alert}
    body = json.dumps(envelope, ensure_ascii=False, separators=(",", ":")).encode("utf-8")  # serialize một lần duy nhất
    rid = str(alert.get("rule", {}).get("id", "?")); aid = str(alert.get("id", "?"))
    key = secret.encode("utf-8")
    sig = hmac.new(key, body, hashlib.sha256).hexdigest()  # V1: ký đúng bytes `body` gửi đi (data=body) — KHÔNG đổi
    # V2 (2026-12-01, W-05): HMAC-SHA256(secret, "<X-SOC-Timestamp>" + "." + body). Timestamp tính MỘT lần, dùng cho cả
    # header lẫn chuỗi ký → mọi lần retry gửi cùng cặp (timestamp, V2) khớp nhau. Gửi song song với V1.
    ts = str(int(time.time()))
    sig_v2 = hmac.new(key, ts.encode("ascii") + b"." + body, hashlib.sha256).hexdigest()
    # X-SOC-Webhook-Key = secret: chỉ nằm trong header gửi đi, không log, không in (log chỉ có rule/alert/HTTP code).
    headers = {"Content-Type": "application/json", "X-SOC-Signature": "sha256=" + sig,
               "X-SOC-Signature-V2": sig_v2,  # hex TRẦN (không "sha256=") — SOAR từ chối 401 nếu có tiền tố
               "X-SOC-Webhook-Key": secret,
               "X-SOC-Timestamp": ts, "X-SOC-Alert-Id": aid, "X-SOC-Rule-Id": rid,
               "User-Agent": "soc-lab-wazuh-webhook/1"}
    for i, delay in enumerate(DELAYS, 1):
        if delay:
            time.sleep(delay)
        t0 = time.monotonic()
        ms = lambda: f"{(time.monotonic() - t0) * 1000:.0f} ms"  # thời lượng lần gửi (2026-11-28, đo độ trễ SOAR)
        try:
            req = urllib.request.Request(url, data=body, headers=headers, method="POST")
            with urllib.request.urlopen(req, timeout=10, context=ctx) as r:
                log(f"rule={rid} alert={aid} lần {i}: HTTP {r.status} ({ms()})")
                return 0
        except urllib.error.HTTPError as e:
            log(f"rule={rid} alert={aid} lần {i}: HTTP {e.code} ({ms()})")
            if e.code < 500 and e.code != 429:  # 4xx (trừ 429) không thử lại; 429/5xx thử lại
                return 1
        except Exception as e:  # mạng, timeout, TLS
            reason = getattr(e, "reason", e)
            if isinstance(reason, ssl.SSLCertVerificationError):
                # Chứng chỉ không do CA tin cậy ký / sai tên-IP / hết hạn: thử lại không giúp gì → dừng
                log(f"rule={rid} alert={aid} lần {i}: lỗi chứng chỉ TLS ({reason.verify_message}) — không thử lại")
                return 1
            log(f"rule={rid} alert={aid} lần {i}: lỗi {type(reason).__name__} ({ms()})")
    log(f"rule={rid} alert={aid}: BỎ sau {len(DELAYS)} lần")
    return 1


if __name__ == "__main__":
    sys.exit(main())
