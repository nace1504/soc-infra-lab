# Contract: Push — Webhook alert từ Wazuh

**Phiên bản contract**: 0.3.0 (draft) · Truy cập qua [integration-channel.md](./integration-channel.md)

> **Thay đổi (2026-11-26) — contract ĐANG CHẠY = `docs/phu-luc/interface-tich-hop-soar.md` §3** (bản xuất bản, T093/T084). Bảng/ví dụ
> bên dưới là bản nháp 0.3.0 giữ để đối chiếu; khác biệt:
> - Header **`X-SOC-Signature: sha256=<hex>`** (HMAC-SHA256 trên **raw body**, khoá `SOAR_WEBHOOK_SECRET`),
>   **`X-SOC-Timestamp`** (Unix giây), **`X-SOC-Alert-Id`** (= `id` của alert), **`X-SOC-Rule-Id`** — thay cho `X-Lab-*`;
>   `User-Agent: soc-lab-wazuh-webhook/1`.
> - URL = `SOAR_WEBHOOK_URL` trong `.env` (đề xuất path **`/wazuh`**), **HTTP qua tailnet** *(thay bởi mục 2026-11-28 bên dưới)*; hiện trỏ mock
>   `http://127.0.0.1:8443/wazuh` trên `wazuh01` (`SOAR_WEBHOOK_MOCK=1`) cho tới khi nhóm SOAR có endpoint thật.
> - Điều kiện gửi: `rule.level >= 10` (không phải 8). Timeout 10 s mỗi lần.
> - Thử lại 3 lần khi lỗi mạng/5xx, 4xx không thử lại. **Lệch còn lại**: quyết định ghi 1/5/15 s, code đang chạy
>   (`configs/wazuh/integrations/custom-socwebhook.py`) chờ **2/4/8 s** — bên nhận không phụ thuộc khoảng chờ; đổi
>   code cần đồng bộ lại `wazuh01` (chưa làm).
> - Bên nhận khử trùng theo `X-SOC-Alert-Id`. Lỗi gửi ghi `/var/ossec/logs/integrations.log`; rule 100405 DEFERRED (T086).
>
> **Thay đổi (2026-11-28)** — [docs/phu-luc/interface-tich-hop-soar.md](../../../docs/phu-luc/interface-tich-hop-soar.md):
> - Webhook **HTTPS cổng 443** (`SOAR_WEBHOOK_PORT=443`, thay 8443 tạm), path **`/api/webhook/wazuh`**:
>   `SOAR_WEBHOOK_URL=https://<IP/FQDN tailnet SOAR>/api/webhook/wazuh`. HTTP chỉ còn cho mock loopback.
> - TLS: `custom-socwebhook.py` kiểm chứng chỉ bằng **CA riêng của webhook** (`SOAR_WEBHOOK_CA` trong `.env` →
>   `/var/ossec/etc/soar-webhook-ca.pem`), kiểm SAN theo host trong URL, TLS ≥ 1.2, không bao giờ tắt verify; thiếu CA →
>   không gửi; lỗi chứng chỉ → không thử lại. Kiểm thử cục bộ: `tests/host/test_socwebhook_tls.py`.
> - Egress `wazuh01` (ufw [T2]): ra `tailscale0` chỉ tcp 443 tới dải tailnet `100.64.0.0/10` (v4) / `fd7a:115c:a1e0::/48` (v6).
> - Ví dụ `Host: …:8443` và `POST /wazuh/alerts` bên dưới là bản nháp cũ; thực tế: `POST /api/webhook/wazuh`, cổng 443.
>
> **Thay đổi (2026-11-28, sau) — header `X-SOC-Webhook-Key`** (SOAR yêu cầu; [CHANGELOG](../../../docs/phu-luc/interface-tich-hop-soar.md)):
> - Thêm **`X-SOC-Webhook-Key: <SOAR_WEBHOOK_SECRET>`** (cùng khoá ký HMAC). Bên nhận kiểm **cả** header này **và**
>   `X-SOC-Signature`; thiếu/sai → `401`. Phía lab không ghi giá trị này vào log.
> - Chữ ký không đổi: HMAC-SHA256 của **đúng bytes body đã gửi**; `X-SOC-Timestamp` (epoch giây, số nguyên) **không**
>   nằm trong chuỗi ký.
> - Thử lại khi lỗi mạng, **429** hoặc 5xx (2/4/8 s); 4xx khác (gồm 401) không thử lại.
> - Đã cài trên `wazuh01` 2026-11-28; đo S1/S5: SOAR trả **202 ngay lần 1** cho 90/90 alert (xem
>   `docs/phu-luc/phien-ban-va-tien-do.md` mục "Kết quả kênh SOAR").
>
> **Thay đổi (2026-11-28, sau nữa) — body bọc `live`** (SOAR yêu cầu):
> - Body = `{"source":"wazuh","source_mode":"live","alert":{<alert Wazuh gốc>}}` thay cho alert trần; `source_mode` luôn
>   `"live"` (sự kiện thật do agent Wazuh phát hiện). Trường `alert` vẫn đúng [alert.schema.json](./alert.schema.json).
> - `X-SOC-Signature` tính trên **đúng bytes body đã bọc** (serialize một lần, gửi nguyên chuỗi đó); bên nhận kiểm HMAC
>   trên bytes thô trước khi parse. Header `X-SOC-Webhook-Key`, `X-SOC-Timestamp`, `X-SOC-Alert-Id`, `X-SOC-Rule-Id` giữ nguyên.
>
> **Thay đổi (2026-12-01) — W-05 `X-SOC-Signature-V2`** ([CHANGELOG](../../../docs/phu-luc/interface-tich-hop-soar.md)):
> - Thêm **`X-SOC-Signature-V2: <hex trần>`** = HMAC-SHA256(secret, `"<X-SOC-Timestamp>" + "." + body`), gửi **song song**
>   `X-SOC-Signature` (V1, không đổi). Timestamp = đúng giá trị header `X-SOC-Timestamp` (epoch giây). Không có tiền tố
>   `sha256=` — SOAR trả 401 nếu có. Bật bắt buộc V2 (`SOAR_WEBHOOK_HMAC_V2_REQUIRED`) do nhóm SOAR tự quyết.

## Gửi

| Thuộc tính | Giá trị |
|---|---|
| Phương thức | `POST` |
| URL | `${SOAR_WEBHOOK_URL}` — mặc định `https://${SOAR_TAILNET_FQDN}:${SOAR_WEBHOOK_PORT}/wazuh/alerts`. `wazuh01` phân giải tên MagicDNS qua Tailscale và gửi thẳng qua `tailscale0` (không relay). HTTPS khuyến nghị (phía SOAR có thể dùng `tailscale cert`); HTTP chấp nhận vì tailnet đã mã hoá đầu-cuối |
| IP nguồn phía SOAR thấy | IP tailnet của `wazuh01` (`${WAZUH_TAILNET_IP}`) |
| Điều kiện gửi | `rule.level >= ${SOAR_WEBHOOK_MIN_LEVEL}` (mặc định 8) |
| Body | một alert, `Content-Type: application/json`, đúng [alert.schema.json](./alert.schema.json) (nguyên văn alert Wazuh) — *Thay đổi (2026-11-28): bọc `{"source":"wazuh","source_mode":"live","alert":<alert>}`* |
| Header | `X-Lab-Alert-Id: <alert.id>`; `X-Lab-Signature: sha256=<hex HMAC-SHA256(SOAR_WEBHOOK_SECRET, raw body)>`; `User-Agent: soc-lab-webhook/1` — *Thay đổi (2026-11-28): thực tế `X-SOC-Signature`, `X-SOC-Webhook-Key: <SOAR_WEBHOOK_SECRET>`, `X-SOC-Timestamp`, `X-SOC-Alert-Id`, `X-SOC-Rule-Id`, `User-Agent: soc-lab-wazuh-webhook/1`* |
| Timeout | 5 s mỗi lần |
| Thử lại | 3 lần (1 s, 5 s, 15 s) khi lỗi mạng hoặc mã 5xx; không thử lại khi 4xx — *Thay đổi (2026-11-28): 2/4/8 s; thử lại cả 429; 4xx khác không thử lại* |
| Thất bại | ghi `/var/ossec/logs/integrations.log` → rule 100405; alert vẫn còn trong Indexer để pull |

## Phía nhận (nhóm SOAR/AI) phải

1. Kiểm `X-Lab-Signature` bằng so sánh thời gian hằng (constant-time); sai → `401`.
   > **Thay đổi (2026-11-26)**: header là `X-SOC-Signature`.
   > **Thay đổi (2026-11-28)**: kiểm thêm `X-SOC-Webhook-Key` (= `SOAR_WEBHOOK_SECRET`, so sánh constant-time); thiếu/sai → `401`.
2. Trả `2xx` trong ≤ 5 s (xử lý bất đồng bộ nếu lâu).
3. Khử trùng lặp theo `X-Lab-Alert-Id` (có thể nhận lại khi thử lại).
   > **Thay đổi (2026-11-26)**: header là `X-SOC-Alert-Id`.
4. Không giả định thứ tự; dùng `timestamp` để sắp xếp.

## Ví dụ

```http
# Thay đổi (2026-11-26): ví dụ thực tế dùng POST /wazuh, header X-SOC-Signature / X-SOC-Timestamp / X-SOC-Alert-Id / X-SOC-Rule-Id
POST /wazuh/alerts HTTP/1.1
Host: soar-box.example-tailnet.ts.net:8443   # bản nháp cũ, đã đổi sang 443/HTTPS (2026-11-28)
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
# Thay đổi (2026-11-26): dùng request.headers["X-SOC-Signature"]
```
