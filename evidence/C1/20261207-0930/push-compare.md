# T088 / V-31 + V-32 — Push S1 (SQLi) tới SOAR THẬT + đối chiếu trường — 2026-12-07

- **SOAR = THẬT, endpoint Quang** (hook_url `https://<SOAR>/api/webhook/wazuh`, MOCK=0 — xem T087/real-soar).
- **Kích hoạt**: `ssh kali@10.10.10.66 "bash scenarios.sh s1"` lúc 2026-12-07T09:29:37Z (4 curl SQLi → HTTP 403 +
  sqlmap bị WAF chặn). ModSecurity CRS 942xxx → Wazuh rule **100101** (SQLi WAF) / 100110 (WAF-403).
- **Alert theo dõi** (alert 100101 mới nhất của lần chạy): `id = 1796635781.665896`.
- Mật khẩu `soar` truyền qua curl-config 600 (đã shred). Script tích hợp tạm ghi thêm thân phản hồi SOAR để lấy
  `ingress_id`, sau đó **đã khôi phục đúng bản repo** (`cmp … IDENTICAL`); bản trong repo KHÔNG đổi.

## V-31 — S1 → webhook
| | giá trị |
|---|---|
| alert sinh (epoch từ id) | 2026-12-07T09:29:41Z |
| webhook giao (integrations.log) | 2026-12-07T09:30:19Z, **HTTP 202** |
| **độ trễ giao** | **38 s → PASS (≤ 60 s)** |
| thời gian SOAR xử lý 1 request (đo tại webhook) | 561 ms |

> 38 s chủ yếu là **thời gian chờ hàng đợi** (integratord giao tuần tự, phía sau backlog của các alert sinh trước
> trong cùng cửa sổ), không phải SOAR chậm (SOAR trả 202 trong 561 ms). Vẫn đạt SC-011 ≤ 60 s cho lần đo này.
> (Phép đo lặp đầy đủ cho SC-011 ≥95% là **T089**, DEFERRED.)

## V-32 — Đối chiếu 5 trường: phía mình (Wazuh Indexer) ↔ phía SOAR (Quang)
Lệnh phía mình: pull `wazuh-alerts-4.x-*` bằng tài khoản `soar` (`--cacert`), lấy đúng `_source` của alert trên.

| Trường | Phía mình (Wazuh Indexer) | Phía SOAR nhận (Quang) |
|---|---|---|
| `id` | `1796635781.665896` | ✅ **KHỚP** — SOAR echo `event_id="1796635781.665896"` (== id) trong phản hồi 202 |
| `timestamp` | `2026-12-07T09:29:41.389+0000` | ⏳ **CHỜ QUANG XÁC NHẬN** (gửi trong body webhook; cần Quang đối chiếu bản lưu) |
| `rule.id` | `100101` | ⏳ **CHỜ QUANG XÁC NHẬN** |
| `rule.level` | `10` | ⏳ **CHỜ QUANG XÁC NHẬN** |
| `agent.name` | `web01` | ⏳ **CHỜ QUANG XÁC NHẬN** |
| (phụ) `data.srcip` | `10.10.10.66` | ⏳ **CHỜ QUANG XÁC NHẬN** |

### Bằng chứng giao (integrations.log, URL đã lược bỏ)
```
2026/12/07 09:30:19 custom-socwebhook: rule=100101 alert=1796635781.665896 lần 1: HTTP 202 (561 ms) \
  resp={"status":"ACCEPTED","mode":"ASYNC_WORKER","delivery":"queued","ingress_id":"ing-8da9fb94139c4bbc",\
  "event_id":"1796635781.665896","durable":true,"queue_backend":"postgresql"}
```

### Trạng thái T088 (không tự suy ra phía Quang)
- ✅ **V-31**: ĐẠT — S1 → webhook 38 s (≤ 60 s), HTTP 202.
- 🟡 **V-32**: phía mình đã lấy đủ 5 trường; SOAR **xác nhận `id`** (echo `event_id` == id, `durable:true`,
  `ingress_id=ing-8da9fb94139c4bbc`). **4 trường còn lại (timestamp/rule.id/rule.level/agent.name) CHỜ Quang
  đối chiếu bản lưu phía SOAR** — theo yêu cầu "phần đối chiếu với log phía Quang phải có xác nhận thật từ Quang".
- ⛔ **Rule 100401** (alert khi webhook trả 2xx) thuộc **T086 (DEFERRED)** — chưa có, nên không sinh alert 100401.

### Nhờ Quang xác nhận (đối chiếu trong log/DB SOAR)
- `event_id = 1796635781.665896`  →  `ingress_id = ing-8da9fb94139c4bbc`
- Cần Quang xác nhận bản lưu có: `timestamp=2026-12-07T09:29:41.389Z`, `rule.id=100101`, `rule.level=10`,
  `agent.name=web01`, `data.srcip=10.10.10.66`.
