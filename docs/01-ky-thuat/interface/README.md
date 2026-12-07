# Interface cho nhóm SOAR/AI — nhận alert từ Wazuh (push webhook + pull API)

Bản chế độ nhanh (2026-11-26). Giá trị bí mật (mật khẩu, secret HMAC, IP/tên tailnet) **không** nằm trong repo: lấy từ
chủ dự án (file `.env` của lab) qua kênh riêng.

> **Thay đổi (2026-11-26/27)**: **push webhook là luồng chính**, pull Indexer để đối soát. Phạm vi 7 kịch bản S1, S2,
> S4–S8 (không có S3). ACL tailnet quản lý tay trong admin console; thiết bị SOAR vào tailnet bằng auth key `tag:soar`.
> `wazuh01` tự nối NIC NAT khi bật (online liên tục trên tailnet). Không có tài khoản Wazuh API riêng cho SOAR.
>
> **Thay đổi (2026-11-28)**: webhook dùng **HTTPS cổng 443**, path **`/api/webhook/wazuh`** (trước: HTTP, cổng tạm 8443,
> path `/wazuh`). Chi tiết: [CHANGELOG.md](CHANGELOG.md).

## 1. Địa chỉ và cổng

| Mục | Giá trị |
|---|---|
| Máy Wazuh | `wazuh01` — trên tailnet: `${WAZUH_TAILNET_FQDN}` / `${WAZUH_TAILNET_IP}` (thiết bị `tag:wazuh`) |
| Bên SOAR | thiết bị `tag:soar` trên cùng tailnet (ACL chỉ cho `tag:soar` → `tag:wazuh`:9200, :55000 và `tag:wazuh` → `tag:soar`:`${SOAR_WEBHOOK_PORT}` = **443**) |
| Pull alert | **OpenSearch/Wazuh Indexer** `https://${WAZUH_TAILNET_FQDN}:9200` — index `wazuh-alerts-*` |
| (tuỳ chọn) Wazuh server API | `https://${WAZUH_TAILNET_FQDN}:55000` (agent, rule; KHÔNG chứa alert) |
| Push webhook | Wazuh gọi `POST ${SOAR_WEBHOOK_URL}` = `https://<IP hoặc FQDN tailnet của SOAR>/api/webhook/wazuh` (**HTTPS, cổng 443**, trong tailnet) cho mọi alert **level ≥ 10** |
| TLS của webhook | SOAR phục vụ chứng chỉ có SAN chứa **đúng** IP/FQDN dùng trong URL, do một CA mà nhóm SOAR giao (file PEM, công khai). `wazuh01` chỉ tin CA đó (`SOAR_WEBHOOK_CA` → `/var/ossec/etc/soar-webhook-ca.pem`), không tắt verify; chứng chỉ sai/không tin cậy → không gửi, không thử lại |
| Egress của `wazuh01` | ufw [T2]: ra `tailscale0` chỉ tcp 443 tới dải tailnet `100.64.0.0/10` (v4) / `fd7a:115c:a1e0::/48` (v6) (+ DNS tới MagicDNS); cổng cũ 8443 không còn mở |
| TLS | chứng chỉ do root CA của lab ký, SAN gồm IP + FQDN tailnet → kiểm bằng [`root-ca.pem`](root-ca.pem) (công khai, hạn 2036) |

## 2. Pull (API) — user dùng chung

User **`soar`** (mật khẩu `SOAR_API_PASSWORD`), role `soar_read`: **chỉ đọc** `wazuh-alerts-*` (ghi → 403).

```bash
# alert mới nhất level >= 10 trong 15 phút qua
curl --cacert root-ca.pem -u "soar:$SOAR_API_PASSWORD" -H 'Content-Type: application/json'   "https://$WAZUH_TAILNET_FQDN:9200/wazuh-alerts-*/_search" -d '{
  "size": 50, "sort": [{"timestamp": "desc"}],
  "query": {"bool": {"filter": [
    {"range": {"timestamp": {"gte": "now-15m"}}},
    {"range": {"rule.level": {"gte": 10}}} ]}}}'
```
Kéo tăng dần: lưu `timestamp` của alert cuối, lần sau dùng `"gt": "<timestamp>"`. Khoá duy nhất của alert: trường `id`.

## 3. Push (webhook)

- Method `POST`, `Content-Type: application/json`, body = **JSON bọc** *(từ 2026-11-28; trước đó là alert trần)*:
  ```json
  {"source":"wazuh","source_mode":"live","alert":{ …alert JSON nguyên bản của Wazuh (mẫu ở §4): id, rule.id, rule.level, rule.description… }}
  ```
  `source_mode` luôn là `"live"`: S1–S8 là sự kiện thật do agent Wazuh phát hiện (không phải dữ liệu mô phỏng).
  Body serialize **một lần** (UTF-8, compact), ký và gửi đúng chuỗi bytes đó → bên nhận kiểm HMAC trên **bytes thô nhận
  được**, không parse rồi serialize lại.
- Header:
  - `X-SOC-Signature: sha256=<hex>` — HMAC-SHA256 của **body thô** (đúng các byte đã gửi) với khoá `SOAR_WEBHOOK_SECRET`;
    chuỗi ký **chỉ** là body (timestamp không nằm trong chuỗi ký)
  - `X-SOC-Webhook-Key: <SOAR_WEBHOOK_SECRET>` — *(thêm 2026-11-28, theo yêu cầu SOAR)* cùng giá trị với khoá ký HMAC;
    SOAR kiểm **cả** header này **và** chữ ký, thiếu/sai → **401**. Phía lab không bao giờ ghi giá trị này vào log.
  - `X-SOC-Timestamp` (Unix epoch **giây**, số nguyên, vd. `1795638887`), `X-SOC-Alert-Id` (= `id` của alert), `X-SOC-Rule-Id`
  - `X-SOC-Signature-V2: <hex>` *(thêm 2026-12-01, W-05)* — HMAC-SHA256(`SOAR_WEBHOOK_SECRET`, `"<X-SOC-Timestamp>" + "." + body thô`),
    **hex trần** (không có `sha256=`). Gửi **song song** V1; SOAR kiểm V2 khi header có mặt (cờ `SOAR_WEBHOOK_HMAC_V2_REQUIRED`
    phía SOAR quyết định có *bắt buộc* hay không)
- Trả **2xx** = đã nhận. Lỗi mạng, **429** hoặc **5xx** → Wazuh thử lại 4 lần (0, 2, 4, 8 s); **4xx khác** (401, 400, …) hoặc
  **lỗi chứng chỉ TLS** → không thử lại. *(2026-11-28: thêm 429 vào nhóm thử lại.)*
  (= 1 lần gửi + **3 lần thử lại** sau 2, 4, 8 s. *Thay đổi (2026-11-26): quyết định ghi 1/5/15 s; code đang chạy là 2/4/8 s — bên nhận không cần phụ thuộc khoảng chờ.*)
  Có thể nhận trùng khi thử lại → khử trùng theo `X-SOC-Alert-Id`.

Kiểm chữ ký (Python):
```python
import hmac, hashlib
def verify(body: bytes, header: str, secret: str) -> bool:
    want = "sha256=" + hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(want, header or "")

def verify_v2(body: bytes, ts_header: str, v2_header: str, secret: str) -> bool:   # 2026-12-01: hex trần
    want = hmac.new(secret.encode(), ts_header.encode() + b"." + body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(want, v2_header or "")
```
Mock receiver tham khảo (chạy được): [`configs/wazuh/integrations/webhook-mock.py`](../../configs/wazuh/integrations/webhook-mock.py).
**Từ 2026-11-28 lab đẩy tới SOAR thật**: `SOAR_WEBHOOK_URL=https://<SOAR_TAILNET_IP>/api/webhook/wazuh`, `SOAR_WEBHOOK_MOCK=0`,
CA `SOC-AIsoar-Lab-CA` (`configs/wazuh/soar-ca.pem`). Mock (`http://127.0.0.1:8443/wazuh`) chỉ còn để thử khi `SOAR_WEBHOOK_MOCK=1`.
Quan sát 2026-11-28 (S1/S2/S5): mọi alert tới SOAR nhận **200**, nhưng lần gửi đầu luôn bị SOAR trả **500** rồi retry mới 200 —
bên SOAR cần xem; hệ quả phía lab: mỗi alert tốn ~3 s, hàng đợi dồn khi nhiều alert (đo được trễ ~5 phút).

## 4. Mẫu alert (thật, S1 SQLi — rút gọn)

Đây là giá trị của trường `alert` trong body webhook (§3); pull từ Indexer (§2) trả đúng dạng này, không bọc.

```json
{
  "timestamp": "2026-11-25T20:34:47.127+0000",
  "rule": {
    "id": "100101",
    "level": 10,
    "description": "S1 SQLi vào DVWA bị WAF phát hiện từ 10.10.10.66 (CRS 942xxx)",
    "groups": [
      "soc_lab",
      "web",
      "attack",
      "sqlinjection",
      "modsecurity"
    ],
    "firedtimes": 69
  },
  "agent": {
    "id": "001",
    "name": "web01",
    "ip": "10.10.20.10"
  },
  "manager": {
    "name": "wazuh01"
  },
  "id": "1795638887.3508210",
  "decoder": {
    "parent": "apache-errorlog",
    "name": "apache-errorlog"
  },
  "data": {
    "srcip": "10.10.10.66",
    "id": "ModSecurity"
  },
  "location": "/var/log/apache2/error.log",
  "full_log": "[Wed Nov 25 20:34:44.701935 2026] [:error] [pid 16184] [client 10.10.10.66:0] [client 10.10.10.66] ModSecurity: Warning. Pattern match \"(?i:(?:^[\\\\\\\\W\\\\\\\\d]+\\\\\\\\s*?(?:(?:alter\\\\\\\\s*(?:a(?:(?:pplication\\\\\\\\s*rol|ggregat)e..."
}
```

## 5. Rule ID theo kịch bản

| Kịch bản | Rule | Level | Nguồn |
|---|---|---|---|
| S1 SQLi vào DVWA | 100101 (WAF phát hiện), 100110 (WAF chặn 403) | 10 | web01 (ModSecurity/CRS) |
| S2 XSS | 100103 (+100110) | 10 | web01 |
| S4 brute force đăng nhập DVWA | 100120 | 10 | web01 (access log) |
| S5 quét cổng | 100201 | 10 | fw01 (filterlog) |
| S6 truy cập trái phép | 100202, 100203 (WAN→INT/SOC), 100204–100206 | 10 | fw01 |
| S7 brute force AD / S8 thêm Domain Admins | 1003xx (đang làm) | 10 | dc01 |
| S7 brute force SMB vào AD (`netexec smb`) | 100301 (≥ 8 lần 4625 / 120 s) | 10 | dc01 (Security) |
| S8 tạo user + thêm Domain Admins (`net rpc`) | 100305 (tạo user, 4720), 100304 (thêm nhóm đặc quyền) | 10 / 12 | dc01 (Security) |

> **Thay đổi (2026-11-26)**: dòng "1003xx (đang làm)" ở trên là bản 2026-11-26 sáng; rule thực tế là hai dòng S7/S8 ngay dưới. 100201 (S5) chỉ tính nguồn WAN-sim `10.10.10.0/24`.

Trường hay dùng: `rule.id`, `rule.level`, `rule.description`, `agent.name`, `data.srcip`, `data.dstip`,
`data.dstport`, `timestamp` (UTC), `full_log`.
