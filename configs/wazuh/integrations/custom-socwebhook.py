#!/usr/bin/env python3
"""custom-socwebhook — integration Wazuh (integratord) đẩy alert tới webhook của nhóm SOAR (T084).

Wazuh gọi: custom-socwebhook <alert_file> <api_key> <hook_url> [...]
  - body   : alert JSON nguyên bản (alert_format=json), UTF-8
  - header : X-SOC-Signature: sha256=<hex HMAC-SHA256(secret=api_key, body)>
             X-SOC-Timestamp: <unix giây>, X-SOC-Alert-Id: <alert id>, X-SOC-Rule-Id: <rule id>
  - retry  : 4 lần (0, 2, 4, 8 s) khi lỗi mạng hoặc HTTP >= 500; HTTP 4xx thì không thử lại.
Log (không bí mật) vào /var/ossec/logs/integrations.log.
"""
import hashlib, hmac, json, sys, time, urllib.error, urllib.request

LOG = "/var/ossec/logs/integrations.log"


def log(msg):
    try:
        with open(LOG, "a", encoding="utf-8") as f:
            f.write(time.strftime("%Y/%m/%d %H:%M:%S", time.gmtime()) + " custom-socwebhook: " + msg + "\n")
    except OSError:
        pass


def main():
    if len(sys.argv) < 4:
        log("thiếu tham số"); return 1
    alert_file, secret, url = sys.argv[1], sys.argv[2], sys.argv[3]
    with open(alert_file, "rb") as f:
        raw = f.read()
    try:
        alert = json.loads(raw)
    except ValueError:
        log("alert không phải JSON"); return 1
    body = json.dumps(alert, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    rid = str(alert.get("rule", {}).get("id", "?")); aid = str(alert.get("id", "?"))
    sig = hmac.new(secret.encode("utf-8"), body, hashlib.sha256).hexdigest()
    headers = {"Content-Type": "application/json", "X-SOC-Signature": "sha256=" + sig,
               "X-SOC-Timestamp": str(int(time.time())), "X-SOC-Alert-Id": aid, "X-SOC-Rule-Id": rid,
               "User-Agent": "soc-lab-wazuh-webhook/1"}
    for i, delay in enumerate([0, 2, 4, 8], 1):
        if delay:
            time.sleep(delay)
        try:
            req = urllib.request.Request(url, data=body, headers=headers, method="POST")
            with urllib.request.urlopen(req, timeout=10) as r:
                log(f"rule={rid} alert={aid} lần {i}: HTTP {r.status}")
                return 0
        except urllib.error.HTTPError as e:
            log(f"rule={rid} alert={aid} lần {i}: HTTP {e.code}")
            if e.code < 500:
                return 1
        except Exception as e:  # mạng, timeout
            log(f"rule={rid} alert={aid} lần {i}: lỗi {type(e).__name__}")
    log(f"rule={rid} alert={aid}: BỎ sau 4 lần")
    return 1


if __name__ == "__main__":
    sys.exit(main())
