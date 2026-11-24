# Contract: Push — Webhook alert từ Wazuh

**Phiên bản contract**: 0.3.0 (draft) · Truy cập qua [integration-channel.md](./integration-channel.md)

## Gửi

| Thuộc tính | Giá trị |
|---|---|
| Phương thức | `POST` |
| URL | `${SOAR_WEBHOOK_URL}` — mặc định `https://${SOAR_TAILNET_FQDN}:${SOAR_WEBHOOK_PORT}/wazuh/alerts`. `wazuh01` phân giải tên MagicDNS qua Tailscale và gửi thẳng qua `tailscale0` (không relay). HTTPS khuyến nghị (phía SOAR có thể dùng `tailscale cert`); HTTP chấp nhận vì tailnet đã mã hoá đầu-cuối |
| IP nguồn phía SOAR thấy | IP tailnet của `wazuh01` (`${WAZUH_TAILNET_IP}`) |
| Điều kiện gửi | `rule.level >= ${SOAR_WEBHOOK_MIN_LEVEL}` (mặc định 8) |
| Body | một alert, `Content-Type: application/json`, đúng [alert.schema.json](./alert.schema.json) (nguyên văn alert Wazuh) |
| Header | `X-Lab-Alert-Id: <alert.id>`; `X-Lab-Signature: sha256=<hex HMAC-SHA256(SOAR_WEBHOOK_SECRET, raw body)>`; `User-Agent: soc-lab-webhook/1` |
| Timeout | 5 s mỗi lần |
| Thử lại | 3 lần (1 s, 5 s, 15 s) khi lỗi mạng hoặc mã 5xx; không thử lại khi 4xx |
| Thất bại | ghi `/var/ossec/logs/integrations.log` → rule 100405; alert vẫn còn trong Indexer để pull |

## Phía nhận (nhóm SOAR/AI) phải

1. Kiểm `X-Lab-Signature` bằng so sánh thời gian hằng (constant-time); sai → `401`.
2. Trả `2xx` trong ≤ 5 s (xử lý bất đồng bộ nếu lâu).
3. Khử trùng lặp theo `X-Lab-Alert-Id` (có thể nhận lại khi thử lại).
4. Không giả định thứ tự; dùng `timestamp` để sắp xếp.

## Ví dụ

```http
POST /wazuh/alerts HTTP/1.1
Host: soar-box.example-tailnet.ts.net:8443
Content-Type: application/json
X-Lab-Alert-Id: 1764835200.1234567
X-Lab-Signature: sha256=3f1c...e9

{"timestamp":"2026-12-04T08:00:00.123+0000","id":"1764835200.1234567",
 "rule":{"id":"100101","level":8,"description":"ModSecurity: SQL injection bị WAF chặn",
         "groups":["modsecurity","waf","attack","sqli"],"mitre":{"id":["T1190"]}},
 "agent":{"id":"001","name":"web01","ip":"10.10.20.10"},
 "manager":{"name":"wazuh01"},
 "data":{"srcip":"10.10.10.66","url":"/vulnerabilities/sqli/?id=1%27+OR+1%3D1--+-",
         "modsec":{"rule_id":"942100","action":"denied","status":"403"}},
 "location":"/var/log/nginx/error.log",
 "full_log":"... ModSecurity: Access denied with code 403 ... [id \"942100\"] ..."}
```

Kiểm chữ ký (Python, phía SOAR):

```python
import hmac, hashlib
expected = "sha256=" + hmac.new(secret.encode(), raw_body, hashlib.sha256).hexdigest()
ok = hmac.compare_digest(expected, request.headers["X-Lab-Signature"])
```
