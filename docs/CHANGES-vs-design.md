# Thiết kế ban đầu so với thực tế triển khai

Tài liệu ngắn để giải thích trong báo cáo đồ án vì sao hệ thống chạy thật khác bản thiết kế trong
`specs/001-soc-infra-lab/`. Bản thiết kế **giữ nguyên**; từng chỗ khác được đánh dấu **Thay đổi (2026-11-2x)** hoặc
**DEFERRED** ngay trong spec/plan/research/data-model/quickstart/contracts/tasks. Nhật ký từng dòng: [decisions.md](decisions.md).

| # | Thiết kế ban đầu | Thực tế (2026-11-27) | Lý do |
|---|---|---|---|
| 1 | 8 kịch bản S1–S8; mỗi task có bằng chứng/nghiệm thu chính thức (`evidence/<id>/<ts>/`, constitution IV) | **7 kịch bản** S1, S2, S4, S5, S6, S7, S8 (**bỏ S3** command injection). Mỗi task chỉ smoke test (S1–S8 đạt 3/3), log gốc ở `evidence/raw/`. Task không còn đạt ghi DEFERRED kèm tên task | Thời hạn đồ án; mục tiêu chính là kịch bản chạy được và alert tới nhóm SOAR |
| 2 | WAF = Nginx + libmodsecurity3 + ModSecurity-nginx + CRS 4.x; chuyển block/detect; fail-closed | **Nginx :80 → Apache `127.0.0.1:8080` + mod_security2 + OWASP CRS 3.3.2 + DVWA**; CRS mặc định, không tinh chỉnh, không chuyển chế độ, không kiểm fail-closed. Mỗi loại tấn công một rule: 100101/100110 (SQLi), 100103 (XSS), 100120 (brute force) | Ubuntu 22.04 không có gói ModSecurity cho Nginx; `libapache2-mod-security2` + `modsecurity-crs` có sẵn. ModSecurity nằm trong chính Apache phục vụ DVWA (chỉ nghe localhost) nên không có đường vòng qua WAF |
| 3 | AD: ≥ 5 user, khoá tài khoản, audit rộng + Sysmon; S7 SMB + Kerberos; rule 100301–100306 | `corp.internal`, **3 user mẫu** (alice, bob, carol) + `it_admin`; audit 4625/4720/4728/4732; chỉ agent Wazuh (**bỏ Sysmon**); S7 chỉ brute force SMB (`netexec`); S8 `net rpc` thêm user vào Domain Admins; rule **100301, 100304, 100305** | Giảm thời gian dựng và RAM `dc01`; đủ minh hoạ brute force và leo thang đặc quyền |
| 4 | 100201 quét cổng ≥ 20 lần/30 s mọi nguồn; S6 100202/100203 | 100201 = ≥ 15 lần/60 s, **chỉ nguồn WAN-sim**; S6 dùng **100202–100206** (WAN→INT, WAN→SOC, DMZ→INT, DMZ→SOC, INT→SOC) | `dc01` sinh nhiều gói ra ngoài bị fw01 chặn → 100201 báo giả |
| 5 | Pull qua Wazuh API (`soar_ro`, RBAC — T081) + Indexer (`soar_reader`); header `X-Lab-*`; webhook level ≥ 8 | **Push là luồng chính**; pull Wazuh Indexer 9200, `wazuh-alerts-*`, **một** tài khoản dùng chung `soar` (role `soar_read`) để đối soát. Header **`X-SOC-Signature`** (`sha256=hex`, HMAC-SHA256 trên raw body), `X-SOC-Timestamp`, `X-SOC-Alert-Id`, `X-SOC-Rule-Id`; level ≥ 10; thử lại 3 lần khi lỗi mạng/5xx; bên nhận dedupe theo Alert-Id; URL = `SOAR_WEBHOOK_URL`: **HTTPS cổng 443, path `/api/webhook/wazuh`** (2026-11-28; trước: HTTP, cổng tạm 8443, path `/wazuh`), kiểm chứng chỉ bằng CA riêng `SOAR_WEBHOOK_CA`; egress `wazuh01` ra tailscale0 chỉ tcp 443 tới `100.64.0.0/10` / `fd7a:115c:a1e0::/48` | Alert chỉ nằm ở Indexer (API không trả alert); một tài khoản đơn giản hơn cho nhóm SOAR; role `readall` là reserved nên tạo role riêng |
| 6 | ACL tailnet trong repo, áp bằng `tailscale-policy-apply.ps1` (T078) + `tests` + drift check (T079) | **T078 DEFERRED**: ACL quản lý tay trong admin console; thiết bị nhóm SOAR (`soar-virtual-machine`) vào tailnet bằng auth key gắn `tag:soar`. T006 (kiểm ACL thực tế) chưa chạy | Ít thời gian; ACL chỉ có 2 rule accept, sửa tay đủ dùng |
| 7 | NIC NAT `wazuh01` `startConnected = FALSE`, `lab-up.ps1` nối khi bật profile và kiểm trước | **`startConnected = TRUE`** — tự nối khi bật máy (ngoại lệ có chủ đích cho chế độ ổn định, 2026-11-27). Bù: ufw chặn chiều ra (chỉ `tailscaled`, theo cgroup), `ip_forward=0`, netfilter-mode off; kiểm bằng `egress-check.sh` (PASS) | Nhóm SOAR cần `wazuh01` online liên tục; `lab-up.ps1` chưa kiểm chứng với VM thật (T044 DEFERRED) |
| 8 | Wazuh 4.x pin; sudo qua `sudo -n` NOPASSWD cho script | **Wazuh 4.14.11** all-in-one, heap Indexer 1g, mật khẩu trong `.env`, ISM 30 ngày, `apt-mark hold`. Sudo trên VM dùng `sudo -S` đọc mật khẩu từ `.env`; `wazuh01` chỉ NOPASSWD cho `egress-check.sh` và `harden-egress.sh --status` (+ `render-netplan.sh --check/--apply`) | Chạy không người qua SSH mà không mở rộng NOPASSWD |
| 9 | Snapshot `10-provisioned`, `20-baseline` + `lab-snapshot.ps1` | **`20-demo-ready`** cho cả 5 VM (tắt, không RAM); wazuh01 giữ `05-egress-hardened`, đã xoá `03-tailscale-joined`. Không có `20-baseline` | Đủ để quay về trạng thái demo; script khôi phục DEFERRED (T095) |
| 10 | Host 16 GB, ngân sách VM ≤ 12 GB, 3 profile qua `lab-up.ps1` | RAM khả dụng **13,7 GB**: profile `web` = fw01+wazuh01+web01+kali01, `ad` = fw01+wazuh01+dc01+kali01 (tắt web01); không chạy 5 VM cùng lúc; bật/tắt bằng `vmrun` tay. Nhóm SOAR chạy trên máy riêng | Đo thực tế (host còn ~150 MB trống ở profile `web`) |
| 11 | Đồng bộ giờ mọi VM (FR-017), gia hạn eval khi cần | **Còn mở**: dc01 Evaluation phải gia hạn **trước 2027-05-24** (T107); đồng hồ VM có thể lệch, đo được dc01 ~+5 s (T108 DEFERRED); T006 chưa chạy | Ngoài phạm vi chế độ nhanh |

## Lệch còn lại giữa quyết định và cấu hình đang chạy

- **Khoảng chờ thử lại webhook**: quyết định ghi 1/5/15 s; `configs/wazuh/integrations/custom-socwebhook.py` đang chạy
  trên `wazuh01` chờ **2/4/8 s** (cũng 3 lần thử lại sau lần gửi đầu). Bên nhận không phụ thuộc khoảng chờ. Sửa code thì
  phải đồng bộ lại `wazuh01` (`sync-to-wazuh01.ps1`), chưa làm vì yêu cầu không đổi VM đang chạy.
- ~~Webhook đang trỏ mock~~ — **đã chuyển sang SOAR thật 2026-11-28** (`https://<SOAR_TAILNET_IP>/api/webhook/wazuh`, CA riêng,
  script kiểm TLS đã cài trên `wazuh01`). Service `soc-webhook-mock` vẫn chạy trên 127.0.0.1:8443 nhưng không còn được dùng.
- ~~**SOAR trả 500 ở lần gửi đầu** của mọi alert (retry 2 s → 200): giao được nhưng tốn gấp đôi, hàng đợi integratord dồn
  (100201 của S5 tới SOAR trễ ~5 phút). Lỗi phía SOAR — chưa sửa.~~ **Hết 2026-11-28**: sau khi lab gửi thêm
  `X-SOC-Webhook-Key`, SOAR trả 202 ngay lần 1 — xem mục "Kết quả kênh SOAR".

## Kết quả kênh SOAR

Đo bằng `tests/host/soar-latency.sh` (độ trễ = lệnh tấn công trên kali01 → lab nhận 2xx, giây log ±1 s); mỗi lần S5 chỉ
bắn khi hàng đợi của S1 đã rỗng (0 alert chờ kết quả).
- **Trước** — 2026-11-27, SOAR trả 500 lần đầu ([`soar-500-first-attempt.txt`](../evidence/raw/soar-500-first-attempt.txt)).
- **Sau ①** — 2026-11-28 14:15Z, thêm header `X-SOC-Webhook-Key`, body còn là alert trần
  ([S1](../evidence/raw/soar-latency-s1-after-key-20261128.txt), [S5](../evidence/raw/soar-latency-s5-after-key-20261128.txt)).
- **Sau ②** — 2026-11-28 14:22Z, body bọc `{"source":"wazuh","source_mode":"live","alert":…}` (bản đang chạy)
  ([S1](../evidence/raw/soar-latency-s1-live-20261128.txt), [S5](../evidence/raw/soar-latency-s5-live-20261128.txt)).

| Kịch bản | Alert ≥ 10 | 2xx ngay lần 1: trước / ① / ② | Trễ min / trung vị / max — trước | ① key | ② key + `live` |
|----------|------------|-------------------------------|----------------------------------|-------|----------------|
| S1       | 89         | 0 % (500 × 89) / **100 %** (202 × 89) / **100 %** (202 × 89) | 6 s / 147 s / 288 s | 2 s / 19 s / 36 s | **4 s / 32 s / 52 s** |
| S5       | 1 (100201) | 0 % / **100 %** / **100 %**   | 327 s                            | 29 s  | **29 s**       |

- Thời lượng mỗi lần gửi (S1, 89 lần): ① min 53 / trung vị 152 / max 332 ms; ② min 62 / trung vị **223** / max 1850 ms.
  Không lần nào phải thử lại ở ① và ②.
- S1 trung vị **147 s → 32 s** (②): hết 500 + chờ 2 s nên integratord (gửi tuần tự) xả 89 alert trong ~50 s thay vì ~4,8 phút.
  ② chậm hơn ① (19 s → 32 s) vì SOAR trả chậm hơn mỗi lần (trung vị 152 → 223 ms, có lần 1,85 s) — phía SOAR, có thể do
  xử lý alert `live`; phía lab không đổi gì ngoài body.
- S5: alert 100201 sinh ở giây ~28 của kịch bản, gửi ~1 s sau → 29 s gần như là thời lượng kịch bản (trước: 327 s, xếp sau backlog).
- 202 chỉ cho biết SOAR đã nhận; việc SOAR lưu đúng `source_mode="live"` cần nhóm SOAR xác nhận theo `X-SOC-Alert-Id`.
- Mỗi kịch bản đo một lần (không phải 3/3); S2 không đo lại.

## Thứ đã giữ đúng thiết kế

4 vùng mạng + OPNsense default deny (P01–P15); Tailscale chỉ trong `wazuh01` (`tag:wazuh`, không route, không exit node,
không Tailscale SSH); egress `wazuh01` chỉ `tailscaled` (SP1/SP2, egress-check C01–C21); không VM nào bridged; bí mật
chỉ ở `.env`; chứng chỉ có SAN tailnet + `root-ca.pem` cho nhóm SOAR.
