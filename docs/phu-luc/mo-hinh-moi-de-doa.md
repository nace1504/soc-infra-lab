# Mô hình mối đe doạ — SOC infra lab

> Phân tích ở mức **thiết kế/đồ án**. Chi tiết kỹ thuật: [`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md`](architecture.md),
> [`docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md`](scenarios/), [`docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`](test-plan.md),
> [`docs/phu-luc/nhat-ky-quyet-dinh.md`](decisions.md),
> [`specs/001-soc-infra-lab/contracts/active-response-api.md`](../specs/001-soc-infra-lab/contracts/active-response-api.md)
> (v1.1.0). Rủi ro nêu ở đây **chỉ** lấy từ bằng chứng trong repo; mục nào thiếu nguồn ghi **TODO**, không suy đoán.

---

## 1. Phạm vi & giả định

- **Đây là lab/đồ án**, không phải hệ thống sản xuất. Mục tiêu: dựng hạ tầng SOC (firewall, SIEM, AD, máy tấn
  công) phát hiện 7 kịch bản và cung cấp **kênh + API** cho nhóm SOAR/AI. DVWA trên web01 là **bia tấn công cố ý
  dễ bị khai thác** — không phải tài sản cần làm "an toàn".
- **Hai nhóm, hai phạm vi trách nhiệm**:
  - **Nhóm hạ tầng (repo này)**: fw01, wazuh01, web01, dc01, kali01, kênh Tailscale, rule Wazuh, **API Active
    Response**, webhook push, pull Indexer.
  - **Nhóm SOAR/AI (ngoài repo)**: nhận alert (webhook/pull), triage, **quyết định & gọi** Active Response, và
    **luồng phê duyệt con người (Four-Eyes)**. Dựng máy riêng `tag:soar`, tự giữ endpoint webhook.
- **Ranh giới tin cậy (trust boundary)** — nơi dữ liệu/lệnh vượt từ bên này sang bên kia:
  - **TB-1 — Kênh Tailscale**: đường **duy nhất** nối lab với ngoài host (constitution nguyên tắc I). Mọi thứ
    khác bị chặn hai lớp (ACL tailnet + `ufw` wazuh01).
  - **TB-2 — Wazuh Manager API `:55000`**: SOAR (tài khoản `soar_response`) gọi vào để **chặn/gỡ IP**. Đây là
    điểm SOAR **ra lệnh** cho hạ tầng → ranh giới tin cậy quan trọng nhất về mặt tác động.
  - **TB-3 — Indexer `:9200`**: SOAR (tài khoản `soar`, chỉ đọc) pull alert đối soát.
  - **TB-4 — Webhook push `:443`**: hạ tầng **gửi** alert sang endpoint của SOAR (HTTPS + HMAC).
  - **TB-5 — Phê duyệt Four-Eyes**: **nằm hoàn toàn ở phía SOAR** (xem §4). Hạ tầng **giả định** SOAR đã phê
    duyệt trước khi gọi TB-2; hạ tầng **không** tự kiểm chứng được.
- **Giả định tin cậy**: (a) thiết bị `tag:soar` và người vận hành nó là **đáng tin** trong phạm vi quyền đã cấp;
  (b) bí mật (`SOAR_RESPONSE_API_PASSWORD`, `SOAR_WEBHOOK_SECRET`, khoá SSH) được giao qua kênh riêng, **không**
  nằm trong repo; (c) host VMware và mạng VMnet nội bộ không bị kẻ địch ngoài kiểm soát.

## 2. Tài sản cần bảo vệ

| # | Tài sản | Vì sao quan trọng |
|---|---|---|
| A1 | **Tính toàn vẹn & đầy đủ của cảnh báo** (alert tới SIEM và tới webhook SOAR) | Mất/không gửi alert = SOC "mù"; đã có sự cố mất alert thật (§4, R-AR3) |
| A2 | **Độ chính xác của Active Response** (chặn đúng IP, đúng agent, tự gỡ đúng hạn) | Chặn sai → tự cô lập chính mình/kali (§4, R-AR4) |
| A3 | **Không tự gây DoS hạ tầng của mình** (hàng đợi integratord, syslog, SIEM) | Flood alert làm nghẽn pipeline (§4, R-AR3) |
| A4 | **Bí mật & danh tính** (mật khẩu API, khoá HMAC webhook, IP/tên tailnet) | Lộ → giả mạo webhook hoặc gọi API AR trái phép |
| A5 | **Độ chính xác thời gian (timestamp)** trên mọi nguồn log | Lệch giờ → sai tương quan, sai thứ tự sự kiện (§5, R-OPS1) |
| A6 | **Phạm vi quyền của tài khoản liên nhóm** (`soar_response`, `soar`) tối thiểu đúng nhu cầu | Quyền thừa → tác động ngoài ý muốn (§4, R-AR1) |

## 3. Phân tích STRIDE theo thành phần

> STRIDE = Spoofing / Tampering / Repudiation / Information disclosure / Denial of service / Elevation of
> privilege. Cột "Biện pháp / trạng thái" tóm tắt; tổng hợp đầy đủ ở §6.

### 3.1 fw01 — OPNsense 26.7 (router/firewall)

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S | Giả nguồn qua WAN-sim (RFC1918 10.10.10.0/24) | Zoning P01–P15 theo vùng; `filterlog` ghi vùng + UUID rule |
| T | Sửa `config.xml` / cấu hình | SSH **chỉ khoá** nghe SOC; GUI chỉ SOC; **console có mật khẩu** (T022/T027); hash backup trong `evidence/` |
| R | Chối bỏ hành vi chặn | `filterlog` → syslog TCP 514 → wazuh01 (decoder `pf`) |
| I | Lộ GUI/SSH ra vùng khác | GUI/SSH chỉ nghe SOC; redirect HTTP tắt; IPv6 tắt |
| D | Quét cổng (S5) sinh nhiều `filterlog` | Rule **100201** có ngưỡng (≥15/60 s) + chỉ nguồn WAN-sim để tránh báo giả |
| E | Console vào thẳng shell root | **Đã sửa**: password-protect console menu (T022) |
| ⚠️ | **Lệch giờ sau host sleep** (02/12: −20,57 h; lần sớm hơn 25/11: −2400,6 s/40 phút) → sai timestamp log | §5 R-OPS1 |

### 3.2 wazuh01 — Wazuh 4.14.11 all-in-one + Tailscale (`tag:wazuh`) — thành phần trọng yếu

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S | Giả tài khoản API | 3 tài khoản tách bạch: `wazuh` (admin), `soar_response` (AR), `soar` (đọc Indexer); RBAC `rbac_mode=white` |
| T | **Mất alert khi integratord nghẽn + restart manager** | §4 R-AR3 (rủi ro thật, chưa vá code) |
| T | SOAR sửa rule/decoder/manager | **Phủ định bằng RBAC**: `soar_response` gọi rules/logtest/manager/cluster → **403**; tạo/xoá/đổi agent → 403 |
| R | Chối bỏ gửi webhook | `integrations.log` ghi mã HTTP + ms mỗi lần gửi; `alerts.json` lưu alert gốc |
| I | Lộ bí mật HMAC / mật khẩu | Bí mật trong `.env` (gitignored), **không** ghi vào `integrations.log`; Indexer `soar` chỉ đọc (ghi → 403) |
| D | **Flood alert** (đo thật: 616 alert level≥10 trong 30 phút → hàng đợi ~2 giờ) | §4 R-AR3 |
| E | SOAR leo quyền | `allow_run_as=false`; scope chỉ `agent:id:001,002`; **nhưng** không khoá được theo tên lệnh → §4 R-AR1 |

### 3.3 web01 — Ubuntu + Nginx→Apache mod_security2 + CRS 3.3.2 + DVWA (agent 001)

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S/T/I | DVWA **cố ý dễ bị khai thác** (SQLi/XSS/brute force) | Không phải lỗ hổng cần vá — là bia tấn công; cô lập ở **DMZ** |
| T | Từ web01 đánh sâu vào Internal/SOC | fw01 chặn DMZ→Internal/SOC (rule 100204/100205) |
| D | WAF phát hiện nhiều → flood alert (vd S2 XSS) | Góp phần vào R-AR3 (nguồn chính của đợt 616 alert) |
| E/AR | `firewall-drop` (agent 001) chặn sai IP | iptables `-s <IP>/32` mỗi lần một IP; tự gỡ 900 s; rủi ro chặn sai → §4 R-AR4 |
| — | WAF chạy CRS **mặc định**, **không** kiểm fail-closed, **không** detect-only | Phạm vi đã cắt (DEFERRED T056/T058/T059) |

### 3.4 dc01 — Windows Server 2022, AD `corp.internal` (agent 002)

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S | Brute force/spray SMB (S7) | Audit 4625 → rule **100301** (≥8/120 s) |
| E/T | Leo đặc quyền: tạo user + thêm **Domain Admins** (S8, dùng creds `it_admin` bị lộ) | Rule **100304** (lv12)/**100305** phát hiện — **chỉ phát hiện, không ngăn** |
| ⚠️ | **User test `soc_bd*` còn sót trong Domain Admins** sau S8 | Phải dọn thủ công (đã dọn 4 user 2026-12-01); không có AR tự dọn → §6 |
| — | **Không** cảnh báo khoá tài khoản (bỏ 4740) | Phạm vi đã cắt → brute force không bị tự khoá |
| E/AR | `netsh` (agent 002) chặn sai IP | 2 rule Windows FW In+Out `/32`; tự gỡ 900 s; rủi ro chặn sai → §4 R-AR4 |
| ⚠️ | Đồng hồ dc01 nhanh ~+5 s | V-02 DEFERRED → sai timestamp nhẹ (§5) |

### 3.5 Kênh Tailscale (TB-1)

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S | Thiết bị lạ vào tailnet | ACL theo `tag`; xác thực thiết bị bởi Tailscale |
| T/I | Nghe lén/sửa trên đường | Mesh **mã hoá đầu-cuối**; không subnet router, không exit node, không quảng bá route |
| I | Lộ danh tính tailnet trong repo | Đã redact (`<…_TAILNET_IP>`, `<WAZUH_TAILNET_FQDN>`), rewrite lịch sử git + gitleaks |
| D | Kênh sập → ngừng webhook/pull | Phụ thuộc thiết bị SOAR online; là **dependency khả dụng**, không tự khắc phục |
| E | Luồng ngoài 3 luồng cho phép | Default-deny: ACL tailnet **và** `ufw` cgroup `tailscaled`, `ip_forward=0`, `--netfilter-mode=off` |
| — | Tự động **áp + test ACL** (T078) | DEFERRED → ACL hiện áp tay, có khối `tests` accept/deny nhưng chưa tự kiểm định kỳ |

Ba luồng duy nhất: **T01** `tag:soar→tag:wazuh:55000` (API AR), **T02** `:9200` (pull), **T03**
`tag:wazuh→tag:soar:443` (webhook).

### 3.6 Kênh webhook / API Active Response (TB-2, TB-4)

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S | Giả webhook gửi tới SOAR | HMAC-SHA256 **V1** (`X-SOC-Signature`) + **V2** (`X-SOC-Signature-V2`) + `X-SOC-Webhook-Key`; thiếu → SOAR 401 |
| T | Sửa body trên đường | Ký trên **đúng bytes** body đã gửi; `X-SOC-Timestamp`; HTTPS verify bằng `soar-webhook-ca.pem` (CA `SOC-AIsoar-Lab-CA`, không `-k`) |
| R | Chối bỏ đã gửi/nhận | `integrations.log` ghi từng lần (HTTP, ms, `X-SOC-Alert-Id`) |
| I | Lộ khoá/bí mật | Khoá HMAC không ghi log; TLS ≥ 1.2 |
| D | Lần gửi đầu **500** rồi retry 200 (ghi nhận thật) | retry 2/4/8 s; "KHÔNG còn 500" ở lần đo sau (28/11) |
| ⚠️ | **Trùng lặp alert** do timeout 10 s + retry 2 s | §4 R-AR5 (NGHI VẤN chưa xác minh) |
| — | Điều khiển AR (API `:55000`) | Toàn bộ §4 |

---

## 4. Mô hình tin cậy Active Response / Four-Eyes

### 4.1 Ai có quyền gì (TB-2)

Tài khoản **`soar_response`** trên Wazuh Manager API (`scripts/wazuh01/soar-response-rbac.sh`, idempotent):

- `rbac_mode = white` (mọi thứ không cấp đều bị cấm);
- policy `soar_response_ar_command` = action **`active-response:command`** trên **`agent:id:001`, `agent:id:002`**;
- policy `soar_response_agent_read` = action **`agent:read`** trên 001, 002;
- role `soar_response` = **đúng 2 policy** trên; user chỉ có role này, **`allow_run_as=false`**.

Kiểm **âm tính** đã làm (contract §âm tính / CHANGELOG 2026-11-30): agent ngoài 001/002, tạo/xoá/restart agent,
đổi user, manager/cluster/rules/logtest → **403**; `run_as` → **401**; endpoint liệt kê trả 200 nhưng **đã lọc**
(chỉ 001/002). → phạm vi **agent** đã khoá đúng.

### 4.2 R-AR1 — RBAC Wazuh KHÔNG giới hạn theo tên lệnh (rủi ro thật đã phát hiện)

**Sự thật kỹ thuật** (ghi ở CHANGELOG 2026-11-30 và contract): RBAC Wazuh chỉ phân quyền tới mức
`agent:id`/`agent:group`, **không** tới mức *tên script AR*. Vì vậy tài khoản `soar_response` — tuy mục đích chỉ
để gọi `firewall-drop`/`netsh` — **về mặt kỹ thuật có thể gọi BẤT KỲ active-response script nào** đã khai báo
trên agent 001/002 (ví dụ `restart-wazuh`), không chỉ 2 lệnh dự kiến.

- **Đã giảm thiểu**: scope chỉ 2 agent; `rbac_mode=white`; `allow_run_as=false`; trên các agent này chỉ khai báo
  đúng các script cần thiết trong `ar.conf` (`firewall-drop900`, `netsh900`); mọi lần gọi AR đều sinh alert
  (651/652/100150/100151/100152) có thể giám sát.
- **Còn thiếu**: không có cách ép giới hạn theo tên lệnh ở phía Wazuh → **phải tin** SOAR chỉ gọi đúng lệnh.
  Khuyến nghị: giám sát 657/651/652/100151/100152 để phát hiện lệnh AR ngoài dự kiến.
- **Xác nhận chéo**: ghi chú trong code repo SOAR (Quang) cũng xác nhận cùng phát hiện — *"Wazuh RBAC không lọc được
  theo tên lệnh"* (comment trong `.env.example`, dòng cấu hình `SOAR_EDR_AR_ALLOWED_COMMANDS`) — 2 bên độc lập phát
  hiện cùng 1 rủi ro. (Nguồn: repo SOC-AIsoar-HybridRAG (Quang), branch `release/2026-11-28-baseline`, công khai —
  chưa tự kiểm chứng.)

### 4.3 R-AR2 — Four-Eyes là kiểm soát TẦNG SOAR (dependency bên ngoài, không phải kiểm soát của hệ thống này)

Phê duyệt hai người (Four-Eyes / human-in-the-loop) **nằm hoàn toàn ở phía SOAR/AI**. Hạ tầng **chỉ** cung cấp
API chặn/gỡ (TB-2) và **không** triển khai, **không** tự enforce bất kỳ bước phê duyệt nào
(`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md` §5.4 ghi **TODO — không tìm thấy nguồn trong repo**; không có từ
"Four-Eyes"/"duyệt người"/"phê duyệt" trong repo hạ tầng).

- **Bản chất**: đây là một **trust boundary + giả định bên ngoài** — không phải tính năng của repo này. Bất kỳ
  ai giữ creds `soar_response` đều có thể chặn IP **mà không cần** phê duyệt, vì hạ tầng không phân biệt được một
  lệnh AR đã-duyệt với chưa-duyệt.
- **Đã giảm thiểu (phía hạ tầng)**: giảm *tác động* chứ không phải *kiểm soát duyệt* — timeout 900 s tự gỡ (giới
  hạn thời gian chặn sai); scope 2 agent; mọi AR đều để lại alert.
- **Còn thiếu / phụ thuộc**: SOAR **phải** tự dựng luồng phê duyệt và bảo vệ creds. Nếu cần mô tả Four-Eyes
  trong báo cáo bảo vệ → lấy tài liệu từ nhóm SOAR (ngoài phạm vi repo này).
- **Cập nhật — đã có bằng chứng công khai control này tồn tại** (trước đây hoàn toàn không rõ): Four-Eyes được
  **backend-enforce** ở phía SOAR (không phải UI) — kiểm `requested_by != approver_id` cả trong code
  (`soar/approval_store.py`) lẫn DB CHECK constraint `ck_soar_approvals_four_eyes`, có bộ test riêng
  (`tests/test_mission4n32_four_eyes_e2e.py`); kèm cơ chế Break-Glass khẩn cấp (TTL 15 phút, role
  `BREAK_GLASS_SUPERUSER`, audit log riêng). **Nguồn**: `README.md` + `docs/security/SECURITY.md` +
  `soar/approval_store.py` của repo SOC-AIsoar-HybridRAG (Quang), branch `release/2026-11-28-baseline` —
  tài liệu/code công khai, **CHƯA tự kiểm chứng bằng diễn tập thật từ phía lab hạ tầng**. Bản chất rủi ro vẫn là
  **trust boundary + dependency bên ngoài** vì control nằm ngoài repo hạ tầng.

### 4.4 R-AR3 — Nghẽn hàng đợi integratord + mất alert khi restart manager (rủi ro toàn vẹn cảnh báo, thật)

Dẫn chứng `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-04 (đo trên `integrations.log` wazuh01, 03/12):

- Mỗi alert gửi webhook mất ~12,5 s (lần 1 **luôn** `TimeoutError` ~10 s → chờ 2 s → lần 2 HTTP 200); integratord
  gửi **tuần tự**.
- Đợt bùng nổ **616 alert** (level≥10, chủ yếu S2 100103/100110) trong 17:00–17:30Z → hàng đợi **~2 giờ**.
- **Hệ quả**: 4 alert AR của **diễn tập D** (651/652, 17:28–17:59Z) kẹt sau hàng trăm alert và **bị MẤT** khi
  wazuh-manager bị restart nhiều lần (18:18–18:36Z) lúc đang chẩn đoán sai log_format — **không tới SOAR**.
- **Rủi ro chung**: **bất kỳ** lần restart wazuh-manager lúc hàng đợi còn tồn đều có thể làm mất alert chưa gửi
  (mọi loại alert).

- **Đã giảm thiểu**: khuyến nghị vận hành — trước khi restart, `tail /var/ossec/logs/integrations.log`; nếu
  `alert.id` đang gửi cũ hơn nhiều so với hiện tại thì hàng đợi còn tồn → đợi hoặc chấp nhận rủi ro.
- **Còn thiếu**: **chưa vá code** — không có cơ chế backpressure/giữ bền hàng đợi hay chặn restart khi còn tồn
  đọng. (Nghẽn gốc do webhook lần đầu luôn timeout 10 s — liên quan R-AR5.)

### 4.5 R-AR4 — Cấu hình sai danh sách "không chặn" → tự chặn mình (rủi ro vận hành phía SOAR)

Nếu phía SOAR quyết định chặn **cả một dải** (vd `10.10.10.0/24` hay `10.10.30.0/24`) thay vì một IP, hệ thống sẽ
**tự chặn kali01 lẫn chính các máy lab** trong dải đó.

- **Lưu ý nguồn**: repo hạ tầng **không chứa** biến/danh sách `SOAR_EDR_NEVER_BLOCK` (đã tìm: không có). Repo chỉ
  có `SOAR_EDR_RULE_IDS` (ADR-63, **phía SOAR**). Việc duy trì danh sách "không bao giờ chặn" (gateway, chính
  wazuh01, dải quản trị…) là **kiểm soát phía SOAR**, không phải của hệ thống này → ghi là **giả định/TODO phía
  SOAR**.
- **Đã giảm thiểu (phía hạ tầng)**: `firewall-drop`/`netsh` chặn theo `alert.data.srcip` dạng **`/32` mỗi lần một
  IP**; **auto-unblock 900 s** giới hạn bán kính thiệt hại (tự hồi phục sau 15 phút).
- **Còn thiếu**: hạ tầng **không** đối chiếu `srcip` với một allowlist trước khi chặn → phụ thuộc hoàn toàn vào
  SOAR duy trì danh sách không-chặn và không truyền dải CIDR rộng.

### 4.6 R-AR5 — Trùng lặp xử lý alert do timeout + retry (NGHI VẤN, chưa xác minh)

`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-04 ghi **nghi vấn phía SOAR (chưa xác minh từ lab)**: lần gửi 1 **luôn** timeout 10 s
rồi lần 2 trả 200 nhanh → **có thể** SOAR đã nhận lần 1 và xử lý > 10 s, rồi nhận **trùng** lần 2 → xử lý một
alert **hai lần**.

- **Trạng thái**: đây là **NGHI VẤN chưa kiểm chứng**, **không** phải lỗ hổng đã xác nhận; đã nêu với **nhóm
  SOAR** để kiểm phía họ.
- **Đã giảm thiểu**: mỗi alert mang **`X-SOC-Alert-Id`** cố định (giữ nguyên qua các lần retry) để SOAR **khử
  trùng** theo id.
- **Còn thiếu**: lab chưa đo được phía SOAR có nhận trùng hay không; cần SOAR xác nhận cơ chế dedup theo
  `X-SOC-Alert-Id`. (Nếu timeout-10 s-rồi-retry là gốc nghẽn R-AR3 thì xử lý được cả hai cùng lúc.)
- **Cập nhật**: theo `docs/security/SECURITY.md` §7 của repo SOAR (Quang) công khai, có cơ chế chống trùng lặp trong
  cửa sổ ±300 s bằng HMAC v2 (`X-SOC-Signature-V2`) + idempotent dedup theo fingerprint/alert id — nếu đúng như tài
  liệu mô tả thì rủi ro R-AR5 đã được giảm thiểu phía SOAR. Vẫn giữ mức **"chưa tự kiểm chứng trực tiếp"** vì lab
  hạ tầng chưa tự test lại kịch bản trùng lặp này.

---

## 5. Rủi ro vận hành khác đã gặp thật (bài học quy trình, không phải lỗ hổng kỹ thuật)

### 5.1 R-OPS1 — Lệch giờ fw01 sau khi host ngủ

`specs/.../tasks.md` T108 + `docs/06-van-hanh/huong-dan-van-hanh.md` + `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-02: sau khi host Modern
Standby (ngủ), fw01 lệch giờ vì NTP WAN-sim chỉ `.LOCL.` nên fw01 **không tự sửa** drift. **Lần nghiêm trọng nhất —
02/12: fw01 lệch −20,57 giờ** (host tắt cứng cả 4 VM; phải resync tay từ giờ host thật). **Lần sớm hơn — 25/11**
(lúc dựng T027, ~40 phút Modern Standby): **−2400,6 s**, resync tay → −0,006 s
(`evidence/P3-fw01/20261125-1458/timesync.txt`). Ảnh hưởng **A5**: timestamp/log sai, tương quan sự kiện lệch.

- **Đã giảm thiểu**: từ **2026-12-05** `lab-up.ps1` **tự chỉnh giờ fw01** sau khi VM lên (bỏ qua nếu lệch < 5 s);
  quy trình resync tay ghi trong runbook; wazuh01/web01/kali01 lấy giờ host khi boot.
- **Còn thiếu**: giải pháp chrony/NTP đồng bộ hoàn chỉnh mọi VM (T037/T102/T108) **DEFERRED**; **dc01 nhanh ~+5 s**
  chưa xử lý (V-02 deferred).

### 5.2 R-OPS2 — Chẩn đoán sai `log_format` rồi phải đính chính (bài học: không kiểm kỹ trước khi áp fix)

`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-03 → **đính chính 2026-12-04**: một "BUG/FIX" cho rằng 651/652 không bắn vì
`log_format=syslog` lệch với AR log JSON, đã thêm xử lý vào `configure.sh` (section 1c, mã section `0300351` — không phải commit). Hôm sau xác định
chẩn đoán **SAI**: 651/652 **vẫn bắn đúng** với `syslog` (có trong `alerts/…/ossec-alerts-03.json`), nguồn alert
là **agent 001/web01** chứ không phải localfile manager; nguyên nhân "không chạy" thật ra là **`configure.sh`
trên VM chưa đồng bộ với repo**. → **revert** (commit 08d06dc), trả wazuh01 về `syslog`, `wazuh-analysisd -t` OK.

- **Bản chất**: đây là **bài học quy trình**, không phải lỗ hổng kỹ thuật — đã áp một thay đổi dựa trên chẩn đoán
  chưa kiểm chứng đủ (và trên một máy có cấu hình lệch bản repo), gây rối trong lúc điều tra và góp phần vào các
  lần restart manager ở R-AR3.
- **Đã giảm thiểu**: đã revert và chẩn đoán lại **dựa trên bằng chứng** (`wazuh-logtest`, đối chiếu alert thật);
  giữ nguyên văn bản chẩn đoán sai trong `decisions.md` để lưu quá trình.
- **Còn thiếu / khuyến nghị**: đảm bảo `configure.sh` trên VM **luôn khớp SHA repo** trước khi kết luận; kiểm bằng
  `wazuh-logtest`/`-t` **trước** khi áp và **trước** khi restart; tránh restart manager khi hàng đợi còn tồn (R-AR3).

---

## 6. Tổng hợp rủi ro → biện pháp (đã áp / còn thiếu)

| ID | Rủi ro | Tài sản | Đã giảm thiểu | Còn thiếu |
|---|---|---|---|---|
| R-AR1 | RBAC không khoá theo tên lệnh AR | A6, A2 | Scope 2 agent, white, `allow_run_as=false`, chỉ khai báo script cần trong `ar.conf`, AR đều sinh alert | Không ép được mức lệnh; giám sát 657/651/652/100151/100152 |
| R-AR2 | Four-Eyes ở phía SOAR, hạ tầng không enforce | A2 | Timeout 900 s giới hạn tác động; scope 2 agent; AR để lại alert | SOAR phải tự dựng duyệt + giữ creds; hạ tầng không kiểm chứng được (giả định ngoài) |
| R-AR3 | Nghẽn integratord + mất alert khi restart | A1, A3 | Khuyến nghị `tail integrations.log` trước restart | **Chưa vá code**: backpressure/giữ bền hàng đợi; gốc timeout-10 s |
| R-AR4 | Chặn nhầm cả dải → tự cô lập | A2 | Chặn `/32` mỗi lần; auto-unblock 900 s | Hạ tầng không đối chiếu allowlist; danh sách "không chặn" là của SOAR (không có trong repo) |
| R-AR5 | Trùng lặp alert (timeout+retry) — **NGHI VẤN** | A1 | `X-SOC-Alert-Id` cố định cho dedup | Lab chưa xác minh; cần SOAR xác nhận dedup |
| R-OPS1 | Lệch giờ fw01 sau host sleep | A5 | `lab-up.ps1` tự resync (từ 2026-12-05, bỏ qua < 5 s) | chrony/NTP đầy đủ (DEFERRED); dc01 +5 s chưa xử lý |
| R-OPS2 | Chẩn đoán sai log_format rồi đính chính | A1 | Đã revert, chẩn đoán lại theo bằng chứng | Kiểm `configure.sh` khớp SHA + `wazuh-logtest` trước khi áp/restart |
| R-DC-1 | User `soc_bd*` sót trong Domain Admins sau S8 | A2 | Đã dọn 4 user 2026-12-01 (gỡ nhóm + disable) | Không có AR tự dọn; phải chạy bước dọn thủ công sau mỗi S8 (`docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md` §0.3) |
| R-NET-1 | ACL tailnet chưa tự áp + tự kiểm | A4 | Default-deny hai lớp (ACL + `ufw`), có khối `tests` | Tự động áp/kiểm (T078) **DEFERRED** |
| R-WAF-1 | WAF CRS mặc định, chưa kiểm fail-closed/detect-only | A1 | CRS 3.3.2 bật `block`, mỗi loại tấn công một rule | T056/T058/T059 **DEFERRED** |
| R-WAF-2 | False positive rule 100103 (XSS) khi chạy thuần S1 (SQLi) — 34/37 alert sai, 100103 ∈ `SOAR_EDR_RULE_IDS` nên có thể kích hoạt AR sai | A1, A2 | **Đã vá 2026-12-06**: đổi `<match>` từ chuỗi tự do `XSS` sang mã luật CRS `id "941` (chỉ khớp khi CRS bắn rule 941xxx); hồi quy thật: S1 100103 37→3 (đúng số XSS thật), S2 không đổi 20/20 — `evidence/raw/s1-s2-crossfire-root-cause-20261206.txt` | 100101 đã kiểm riêng và xác nhận đủ chặt, không cần sửa |
| R-WAF-3 | False positive rule 100304 (thêm thành viên nhóm đặc quyền) do regex không anchor — khớp nhầm "Hyper-V Administrators", "Backup Administrators" | A2 | **Đã vá 2026-12-07**: anchor `^...$` từng tên nhóm; hồi quy thật 4 case PASS — `evidence/raw/s8-privgroup-audit-20261207.txt`. Không ảnh hưởng AR (100304 ∉ `SOAR_EDR_RULE_IDS`) | Cải tiến tương lai: neo theo `targetSid` well-known thay vì tên nhóm, bền hơn khi đổi tên |
| R-TEST-1 | S6 chưa phủ hết ma trận zone-pair (chỉ quan sát 100202/100203, chưa thử 100204–100206) | A4 | **Đã đóng 2026-12-07**: kiểm thử bằng traffic thật qua đúng zone nguồn (web01, dc01); cả 3 rule PASS, dedup đúng — `evidence/raw/s6-zonepairs-20261207.txt` | — |
| R-TEST-2 | S7/S8 smoke test chỉ ghi trong tài liệu, thiếu log thô để đối chiếu | A1 | **Đã đóng 2026-12-07**: bổ sung `evidence/raw/s8-privgroup-audit-20261207.txt`, `evidence/raw/final-regression-20261207.txt` | — |
| R-INT-1 | Luồng cảnh báo S8 → SOAR qua webhook thật chưa được kiểm chứng (chỉ xác nhận ở tầng rule Wazuh) | A1, A3 | Rule 100304/100305 xác nhận bắn đúng ở tầng Wazuh | Chưa kiểm chứng webhook thật nhận được alert S8 — cần phối hợp phía SOAR |

> **Bằng chứng kiểm thử** các rủi ro A1/A2 (mức phát hiện/AR đã đạt tới đâu): xem `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md` — đặc biệt
> AR mới ở **mức API**, **chưa** có diễn tập Four-Eyes nào, và alert AR của diễn tập D **đã mất** (R-AR3).
