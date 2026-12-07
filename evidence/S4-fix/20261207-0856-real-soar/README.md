# S4 Active-Response end-to-end tới SOAR THẬT (endpoint Quang) — 2026-12-07

Tiếp nối `evidence/S4-fix/20261207-0814/` (fix guard restart, kiểm bằng **mock** SOAR chậm). Lần này SOAR thật
(Quang) đã online → xác nhận alert AR tới được SOAR thật, không chỉ mock.

## 1. Kiểm config trước khi chạy (yêu cầu 1)
- `.env`: `SOAR_WEBHOOK_MOCK=0`; `SOAR_WEBHOOK_URL=https://<SOAR_URL>/api/webhook/wazuh`.
- `ossec.conf` (wazuh01): cả 2 khối `<integration>` có `hook_url=https://<SOAR_URL>` (**không** phải mock).
- Mock `127.0.0.1:18443` **KHÔNG** chạy. → trỏ đúng SOAR thật.
- Reachability probe (body rỗng): **HTTP 401 trong 0,507 s** → SOAR online (`probe-soar.txt`). Khác hẳn phiên trước
  (11-27/12-06: lần 1 luôn 500/timeout 10 s).

## 2–3. Trigger lại AR 3 lần + bằng chứng HAI PHÍA (`delivery-real-soar.txt`, `run.log`)
S4 brute force (kali→web01, rule 100120) rồi 3 lần gọi `PUT /active-response firewall-drop` (srcip test
.231/.232/.233) → rule **651** mỗi lần.

| # | AR 651 alert_id (event_id) | HTTP | SOAR resp (phía SOAR) |
|---|---|---|---|
| 1 | 1796633622.540165 | **202** | ACCEPTED, durable=true, ingress_id=`ing-953a592a743f41df` |
| 2 | 1796633626.541862 | **202** | ACCEPTED, durable=true, ingress_id=`ing-b62ee761907b4c38` |
| 3 | 1796633630.542626 | **202** | ACCEPTED, durable=true, ingress_id=`ing-610f1d08e04e418c` |
| (ctx) 100120 | 1796633618.399738 | **202** | ACCEPTED, durable=true, ingress_id=`ing-01ccc6099b494750` |

- **Phía Wazuh**: `integrations.log` ghi mỗi alert gửi đi + mã HTTP 202 (nguồn: wazuh01).
- **Phía SOAR**: thân phản hồi `resp=...` do **chính server SOAR** trả về — `"status":"ACCEPTED"`, `"durable":true`
  (`queue_backend:postgresql`), **echo `event_id` = alert id**, cấp `ingress_id` riêng từng alert. Đây là xác nhận
  máy-đối-máy rằng SOAR đã nhận và lưu bền. (Để bắt được thân phản hồi, `custom-socwebhook.py` trên VM được vá tạm
  ghi thêm `resp=` rồi **khôi phục nguyên trạng** = bản repo sau khi đo — cmp IDENTICAL.)

→ **3/3 alert AR 651 tới SOAR thật, HTTP 202 ACCEPTED, durable=true.** Đây chính là loại alert BỊ MẤT ngày 03/12.

## Còn lại — xác nhận độc lập phía Quang (yêu cầu 3, theo điều kiện ở cuối nhiệm vụ)
Phản hồi 202/ACCEPTED/ingress_id ở trên là xác nhận **từ server SOAR**. Việc Quang **tự kiểm log/DB SOAR** đối chiếu
các id dưới đây là bước đối chiếu người-xác-nhận, **CHƯA lấy được trong phiên này** (không có kênh liên lạc với Quang):
- event_id cần đối chiếu: `1796633622.540165`, `1796633626.541862`, `1796633630.542626`
- ingress_id tương ứng: `ing-953a592a743f41df`, `ing-b62ee761907b4c38`, `ing-610f1d08e04e418c`
→ Nhờ Quang xác nhận 3 ingress_id/event_id này có trong log/DB SOAR. Trước khi có: coi là **đã tới SOAR (202 ACCEPTED)**,
  **chờ Quang đối chiếu log** — không tự coi là đã khép hoàn toàn.

## Ghi chú phụ (củng cố fix 20261207-0814)
Bản thân S4 brute force sinh một burst alert level≥10 (100110 WAF-403 + 31151) → integratord **tồn đọng ~0,89 MB**;
3 alert AR 651 xếp **sau** burst nhưng **vẫn tới đủ** vì (a) SOAR thật nhanh (~0,5 s) và (b) **không có restart** nào
xảy ra. Đúng như kết luận: nguy hiểm chỉ khi restart lúc còn tồn đọng — guard `safe-restart-manager.sh` chặn đúng ca đó.
