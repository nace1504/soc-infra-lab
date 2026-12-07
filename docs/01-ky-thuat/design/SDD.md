# Security Design Document (SDD) — soc-infra-lab
2026-12-06 · Phiên bản 1.0 — phụ lục đồ án tốt nghiệp

> Tài liệu này tái cấu trúc [`docs/01-ky-thuat/threat-model.md`](../threat-model.md) theo định dạng SDD chuẩn doanh nghiệp
> (STRIDE + risk register). Nội dung phân tích (§2–§7) **giữ nguyên** từ threat-model; chỉ bổ sung phần mở đầu
> chuẩn SDD (§1), bảng map rule → MITRE ATT&CK (§8) và mục kiểm soát bù (§9).
>
> Phân tích ở mức **thiết kế/đồ án**. Chi tiết kỹ thuật: [`docs/01-ky-thuat/architecture.md`](../architecture.md),
> [`docs/01-ky-thuat/scenarios/S*.md`](../scenarios/), [`docs/01-ky-thuat/test-plan.md`](../test-plan.md),
> [`docs/01-ky-thuat/decisions.md`](../decisions.md),
> [`specs/001-soc-infra-lab/contracts/active-response-api.md`](../../specs/001-soc-infra-lab/contracts/active-response-api.md)
> (v1.1.0). Rủi ro nêu ở đây **chỉ** lấy từ bằng chứng trong repo; mục nào thiếu nguồn ghi **TODO**, không suy đoán.

---

## 1. Giới thiệu

### 1.1 Mục đích tài liệu

Tài liệu này mô tả phân tích an ninh ở mức thiết kế cho hạ tầng SOC lab (`soc-infra-lab`): dựng hạ tầng SOC
(firewall, SIEM, AD, máy tấn công) để **phát hiện 7 kịch bản** tấn công và cung cấp **kênh + API** cho nhóm
SOAR/AI. SDD trình bày tài sản cần bảo vệ, phân tích mối đe doạ theo mô hình STRIDE cho từng thành phần, mô hình
tin cậy quanh Active Response / Four-Eyes, các rủi ro vận hành đã gặp thật, và bảng tổng hợp rủi ro → biện pháp.

### 1.2 Phạm vi áp dụng

- **Đây là lab/đồ án**, không phải hệ thống sản xuất. DVWA trên web01 là **bia tấn công cố ý dễ bị khai thác** —
  không phải tài sản cần làm "an toàn".
- **Hai nhóm, hai phạm vi trách nhiệm**:
  - **Nhóm hạ tầng (repo này)**: fw01, wazuh01, web01, dc01, kali01, kênh Tailscale, rule Wazuh, **API Active
    Response**, webhook push, pull Indexer.
  - **Nhóm SOAR/AI (ngoài repo)**: nhận alert (webhook/pull), triage, **quyết định & gọi** Active Response, và
    **luồng phê duyệt con người (Four-Eyes)**. Dựng máy riêng `tag:soar`, tự giữ endpoint webhook.
- SDD này **chỉ** bao phủ phạm vi của nhóm hạ tầng. Các kiểm soát nằm hoàn toàn phía SOAR (ví dụ Four-Eyes, danh
  sách "không bao giờ chặn") được mô tả như **ranh giới tin cậy + giả định bên ngoài**, không phải tính năng của
  repo này.

### 1.3 Người đọc mục tiêu

- **Hội đồng bảo vệ đồ án**: hiểu đúng phạm vi thật, các ranh giới tin cậy và rủi ro còn tồn đọng.
- **Kỹ sư vận hành hạ tầng SOC (nhóm hạ tầng)**: nắm biện pháp đã áp và các việc còn thiếu.
- **Nhóm SOAR/AI (bên tích hợp)**: nắm các giả định/trách nhiệm được đẩy sang phía SOAR (TB-2, TB-5, Four-Eyes,
  allowlist chặn IP).

---

## 2. Phạm vi & giả định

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
  - **TB-5 — Phê duyệt Four-Eyes**: **nằm hoàn toàn ở phía SOAR** (xem §5). Hạ tầng **giả định** SOAR đã phê
    duyệt trước khi gọi TB-2; hạ tầng **không** tự kiểm chứng được.
- **Giả định tin cậy**: (a) thiết bị `tag:soar` và người vận hành nó là **đáng tin** trong phạm vi quyền đã cấp;
  (b) bí mật (`SOAR_RESPONSE_API_PASSWORD`, `SOAR_WEBHOOK_SECRET`, khoá SSH) được giao qua kênh riêng, **không**
  nằm trong repo; (c) host VMware và mạng VMnet nội bộ không bị kẻ địch ngoài kiểm soát.

## 3. Tài sản cần bảo vệ

| # | Tài sản | Vì sao quan trọng |
|---|---|---|
| A1 | **Tính toàn vẹn & đầy đủ của cảnh báo** (alert tới SIEM và tới webhook SOAR) | Mất/không gửi alert = SOC "mù"; đã có sự cố mất alert thật (§5, R-AR3) |
| A2 | **Độ chính xác của Active Response** (chặn đúng IP, đúng agent, tự gỡ đúng hạn) | Chặn sai → tự cô lập chính mình/kali (§5, R-AR4) |
| A3 | **Không tự gây DoS hạ tầng của mình** (hàng đợi integratord, syslog, SIEM) | Flood alert làm nghẽn pipeline (§5, R-AR3) |
| A4 | **Bí mật & danh tính** (mật khẩu API, khoá HMAC webhook, IP/tên tailnet) | Lộ → giả mạo webhook hoặc gọi API AR trái phép |
| A5 | **Độ chính xác thời gian (timestamp)** trên mọi nguồn log | Lệch giờ → sai tương quan, sai thứ tự sự kiện (§6, R-OPS1) |
| A6 | **Phạm vi quyền của tài khoản liên nhóm** (`soar_response`, `soar`) tối thiểu đúng nhu cầu | Quyền thừa → tác động ngoài ý muốn (§5, R-AR1) |

## 4. Phân tích STRIDE theo thành phần

> STRIDE = Spoofing / Tampering / Repudiation / Information disclosure / Denial of service / Elevation of
> privilege. Cột "Biện pháp / trạng thái" tóm tắt; tổng hợp đầy đủ ở §7.

### 4.1 fw01 — OPNsense 26.7 (router/firewall)

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S | Giả nguồn qua WAN-sim (RFC1918 10.10.10.0/24) | Zoning P01–P15 theo vùng; `filterlog` ghi vùng + UUID rule |
| T | Sửa `config.xml` / cấu hình | SSH **chỉ khoá** nghe SOC; GUI chỉ SOC; **console có mật khẩu** (T022/T027); hash backup trong `evidence/` |
| R | Chối bỏ hành vi chặn | `filterlog` → syslog TCP 514 → wazuh01 (decoder `pf`) |
| I | Lộ GUI/SSH ra vùng khác | GUI/SSH chỉ nghe SOC; redirect HTTP tắt; IPv6 tắt |
| D | Quét cổng (S5) sinh nhiều `filterlog` | Rule **100201** có ngưỡng (≥15/60 s) + chỉ nguồn WAN-sim để tránh báo giả |
| E | Console vào thẳng shell root | **Đã sửa**: password-protect console menu (T022) |
| ⚠️ | **Lệch giờ sau host sleep** (02/12: −20,57 h; lần sớm hơn 25/11: −2400,6 s/40 phút) → sai timestamp log | §6 R-OPS1 |

### 4.2 wazuh01 — Wazuh 4.14.11 all-in-one + Tailscale (`tag:wazuh`) — thành phần trọng yếu

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S | Giả tài khoản API | 3 tài khoản tách bạch: `wazuh` (admin), `soar_response` (AR), `soar` (đọc Indexer); RBAC `rbac_mode=white` |
| T | **Mất alert khi integratord nghẽn + restart manager** | §5 R-AR3 (rủi ro thật, chưa vá code) |
| T | SOAR sửa rule/decoder/manager | **Phủ định bằng RBAC**: `soar_response` gọi rules/logtest/manager/cluster → **403**; tạo/xoá/đổi agent → 403 |
| R | Chối bỏ gửi webhook | `integrations.log` ghi mã HTTP + ms mỗi lần gửi; `alerts.json` lưu alert gốc |
| I | Lộ bí mật HMAC / mật khẩu | Bí mật trong `.env` (gitignored), **không** ghi vào `integrations.log`; Indexer `soar` chỉ đọc (ghi → 403) |
| D | **Flood alert** (đo thật: 616 alert level≥10 trong 30 phút → hàng đợi ~2 giờ) | §5 R-AR3 |
| E | SOAR leo quyền | `allow_run_as=false`; scope chỉ `agent:id:001,002`; **nhưng** không khoá được theo tên lệnh → §5 R-AR1 |

### 4.3 web01 — Ubuntu + Nginx→Apache mod_security2 + CRS 3.3.2 + DVWA (agent 001)

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S/T/I | DVWA **cố ý dễ bị khai thác** (SQLi/XSS/brute force) | Không phải lỗ hổng cần vá — là bia tấn công; cô lập ở **DMZ** |
| T | Từ web01 đánh sâu vào Internal/SOC | fw01 chặn DMZ→Internal/SOC (rule 100204/100205) |
| D | WAF phát hiện nhiều → flood alert (vd S2 XSS) | Góp phần vào R-AR3 (nguồn chính của đợt 616 alert) |
| E/AR | `firewall-drop` (agent 001) chặn sai IP | iptables `-s <IP>/32` mỗi lần một IP; tự gỡ 900 s; rủi ro chặn sai → §5 R-AR4 |
| — | WAF chạy CRS **mặc định**, **không** kiểm fail-closed, **không** detect-only | Phạm vi đã cắt (DEFERRED T056/T058/T059) |

### 4.4 dc01 — Windows Server 2022, AD `corp.internal` (agent 002)

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S | Brute force/spray SMB (S7) | Audit 4625 → rule **100301** (≥8/120 s) |
| E/T | Leo đặc quyền: tạo user + thêm **Domain Admins** (S8, dùng creds `it_admin` bị lộ) | Rule **100304** (lv12)/**100305** phát hiện — **chỉ phát hiện, không ngăn** |
| ⚠️ | **User test `soc_bd*` còn sót trong Domain Admins** sau S8 | Phải dọn thủ công (đã dọn 4 user 2026-12-01); không có AR tự dọn → §7 |
| — | **Không** cảnh báo khoá tài khoản (bỏ 4740) | Phạm vi đã cắt → brute force không bị tự khoá |
| E/AR | `netsh` (agent 002) chặn sai IP | 2 rule Windows FW In+Out `/32`; tự gỡ 900 s; rủi ro chặn sai → §5 R-AR4 |
| ⚠️ | Đồng hồ dc01 nhanh ~+5 s | V-02 DEFERRED → sai timestamp nhẹ (§6) |

### 4.5 Kênh Tailscale (TB-1)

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

### 4.6 Kênh webhook / API Active Response (TB-2, TB-4)

| Mối đe doạ | Mô tả | Biện pháp / trạng thái |
|---|---|---|
| S | Giả webhook gửi tới SOAR | HMAC-SHA256 **V1** (`X-SOC-Signature`) + **V2** (`X-SOC-Signature-V2`) + `X-SOC-Webhook-Key`; thiếu → SOAR 401 |
| T | Sửa body trên đường | Ký trên **đúng bytes** body đã gửi; `X-SOC-Timestamp`; HTTPS verify bằng `soar-webhook-ca.pem` (CA `SOC-AIsoar-Lab-CA`, không `-k`) |
| R | Chối bỏ đã gửi/nhận | `integrations.log` ghi từng lần (HTTP, ms, `X-SOC-Alert-Id`) |
| I | Lộ khoá/bí mật | Khoá HMAC không ghi log; TLS ≥ 1.2 |
| D | Lần gửi đầu **500** rồi retry 200 (ghi nhận thật) | retry 2/4/8 s; "KHÔNG còn 500" ở lần đo sau (28/11) |
| ⚠️ | **Trùng lặp alert** do timeout 10 s + retry 2 s | §5 R-AR5 (NGHI VẤN chưa xác minh) |
| — | Điều khiển AR (API `:55000`) | Toàn bộ §5 |

---

## 5. Mô hình tin cậy Active Response / Four-Eyes

### 5.1 Ai có quyền gì (TB-2)

Tài khoản **`soar_response`** trên Wazuh Manager API (`scripts/wazuh01/soar-response-rbac.sh`, idempotent):

- `rbac_mode = white` (mọi thứ không cấp đều bị cấm);
- policy `soar_response_ar_command` = action **`active-response:command`** trên **`agent:id:001`, `agent:id:002`**;
- policy `soar_response_agent_read` = action **`agent:read`** trên 001, 002;
- role `soar_response` = **đúng 2 policy** trên; user chỉ có role này, **`allow_run_as=false`**.

Kiểm **âm tính** đã làm (contract §âm tính / CHANGELOG 2026-11-30): agent ngoài 001/002, tạo/xoá/restart agent,
đổi user, manager/cluster/rules/logtest → **403**; `run_as` → **401**; endpoint liệt kê trả 200 nhưng **đã lọc**
(chỉ 001/002). → phạm vi **agent** đã khoá đúng.

### 5.2 R-AR1 — RBAC Wazuh KHÔNG giới hạn theo tên lệnh (rủi ro thật đã phát hiện)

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

### 5.3 R-AR2 — Four-Eyes là kiểm soát TẦNG SOAR (dependency bên ngoài, không phải kiểm soát của hệ thống này)

Phê duyệt hai người (Four-Eyes / human-in-the-loop) **nằm hoàn toàn ở phía SOAR/AI**. Hạ tầng **chỉ** cung cấp
API chặn/gỡ (TB-2) và **không** triển khai, **không** tự enforce bất kỳ bước phê duyệt nào
(`docs/01-ky-thuat/architecture.md` §5.4 ghi **TODO — không tìm thấy nguồn trong repo**; không có từ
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

### 5.4 R-AR3 — Nghẽn hàng đợi integratord + mất alert khi restart manager (rủi ro toàn vẹn cảnh báo, thật)

Dẫn chứng `docs/01-ky-thuat/decisions.md` 2026-12-04 (đo trên `integrations.log` wazuh01, 03/12):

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

### 5.5 R-AR4 — Cấu hình sai danh sách "không chặn" → tự chặn mình (rủi ro vận hành phía SOAR)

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

### 5.6 R-AR5 — Trùng lặp xử lý alert do timeout + retry (NGHI VẤN, chưa xác minh)

`docs/01-ky-thuat/decisions.md` 2026-12-04 ghi **nghi vấn phía SOAR (chưa xác minh từ lab)**: lần gửi 1 **luôn** timeout 10 s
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

## 6. Rủi ro vận hành khác đã gặp thật (bài học quy trình, không phải lỗ hổng kỹ thuật)

### 6.1 R-OPS1 — Lệch giờ fw01 sau khi host ngủ

`specs/.../tasks.md` T108 + `docs/01-ky-thuat/runbooks/morning.md` + `docs/01-ky-thuat/decisions.md` 2026-12-02: sau khi host Modern
Standby (ngủ), fw01 lệch giờ vì NTP WAN-sim chỉ `.LOCL.` nên fw01 **không tự sửa** drift. **Lần nghiêm trọng nhất —
02/12: fw01 lệch −20,57 giờ** (host tắt cứng cả 4 VM; phải resync tay từ giờ host thật). **Lần sớm hơn — 25/11**
(lúc dựng T027, ~40 phút Modern Standby): **−2400,6 s**, resync tay → −0,006 s
(`evidence/P3-fw01/20261125-1458/timesync.txt`). Ảnh hưởng **A5**: timestamp/log sai, tương quan sự kiện lệch.

- **Đã giảm thiểu**: từ **2026-12-05** `lab-up.ps1` **tự chỉnh giờ fw01** sau khi VM lên (bỏ qua nếu lệch < 5 s);
  quy trình resync tay ghi trong runbook; wazuh01/web01/kali01 lấy giờ host khi boot.
- **Còn thiếu**: giải pháp chrony/NTP đồng bộ hoàn chỉnh mọi VM (T037/T102/T108) **DEFERRED**; **dc01 nhanh ~+5 s**
  chưa xử lý (V-02 deferred).

### 6.2 R-OPS2 — Chẩn đoán sai `log_format` rồi phải đính chính (bài học: không kiểm kỹ trước khi áp fix)

`docs/01-ky-thuat/decisions.md` 2026-12-03 → **đính chính 2026-12-04**: một "BUG/FIX" cho rằng 651/652 không bắn vì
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

## 7. Tổng hợp rủi ro → biện pháp (đã áp / còn thiếu)

| ID | Rủi ro | Tài sản | Đã giảm thiểu | Còn thiếu |
|---|---|---|---|---|
| R-AR1 | RBAC không khoá theo tên lệnh AR | A6, A2 | Scope 2 agent, white, `allow_run_as=false`, chỉ khai báo script cần trong `ar.conf`, AR đều sinh alert | Không ép được mức lệnh; giám sát 657/651/652/100151/100152 |
| R-AR2 | Four-Eyes ở phía SOAR, hạ tầng không enforce | A2 | Timeout 900 s giới hạn tác động; scope 2 agent; AR để lại alert | SOAR phải tự dựng duyệt + giữ creds; hạ tầng không kiểm chứng được (giả định ngoài) |
| R-AR3 | Nghẽn integratord + mất alert khi restart | A1, A3 | Khuyến nghị `tail integrations.log` trước restart | **Chưa vá code**: backpressure/giữ bền hàng đợi; gốc timeout-10 s |
| R-AR4 | Chặn nhầm cả dải → tự cô lập | A2 | Chặn `/32` mỗi lần; auto-unblock 900 s | Hạ tầng không đối chiếu allowlist; danh sách "không chặn" là của SOAR (không có trong repo) |
| R-AR5 | Trùng lặp alert (timeout+retry) — **NGHI VẤN** | A1 | `X-SOC-Alert-Id` cố định cho dedup | Lab chưa xác minh; cần SOAR xác nhận dedup |
| R-OPS1 | Lệch giờ fw01 sau host sleep | A5 | `lab-up.ps1` tự resync (từ 2026-12-05, bỏ qua < 5 s) | chrony/NTP đầy đủ (DEFERRED); dc01 +5 s chưa xử lý |
| R-OPS2 | Chẩn đoán sai log_format rồi đính chính | A1 | Đã revert, chẩn đoán lại theo bằng chứng | Kiểm `configure.sh` khớp SHA + `wazuh-logtest` trước khi áp/restart |
| R-DC-1 | User `soc_bd*` sót trong Domain Admins sau S8 | A2 | Đã dọn 4 user 2026-12-01 (gỡ nhóm + disable) | Không có AR tự dọn; phải chạy bước dọn thủ công sau mỗi S8 (`docs/01-ky-thuat/test-plan.md` §0.3) |
| R-NET-1 | ACL tailnet chưa tự áp + tự kiểm | A4 | Default-deny hai lớp (ACL + `ufw`), có khối `tests` | Tự động áp/kiểm (T078) **DEFERRED** |
| R-WAF-1 | WAF CRS mặc định, chưa kiểm fail-closed/detect-only | A1 | CRS 3.3.2 bật `block`, mỗi loại tấn công một rule | T056/T058/T059 **DEFERRED** |

> **Lưu ý nguồn**: R-DC-1 / R-NET-1 / R-WAF-1 đã có sẵn trong `docs/01-ky-thuat/threat-model.md` §6 và được **đối chiếu khớp**
> với `docs/01-ky-thuat/risks-limitations.md` §5 (cùng ID). Không có mã rủi ro nào bị thiếu cần bổ sung thêm từ
> risks-limitations.md.

> **Bằng chứng kiểm thử** các rủi ro A1/A2 (mức phát hiện/AR đã đạt tới đâu): xem `docs/01-ky-thuat/test-plan.md` — đặc biệt
> AR mới ở **mức API**, **chưa** có diễn tập Four-Eyes nào, và alert AR của diễn tập D **đã mất** (R-AR3).

---

## 8. Bảng map rule → MITRE ATT&CK

> Tổng hợp **mới** cho SDD từ `specs/001-soc-infra-lab/data-model.md` §6, cột **MITRE**. Cột "Mô tả" lấy đúng từ
> §6; ký hiệu "—" trong §6 nghĩa là rule **nền/không gán kỹ thuật** (không phải thiếu dữ liệu). Rule nào §6 không
> ghi MITRE được đánh dấu **TODO**.

| Rule | Mô tả (data-model §6) | MITRE ATT&CK | Kịch bản |
|---|---|---|---|
| 100101 | SQLi — WAF chặn | T1190 | S1 |
| 100103 | XSS — chặn | T1189 / T1190 | S2 |
| 100110 | Nhiều tấn công web từ cùng IP (WAF chặn 403) | T1190 | S1–S2 |
| 100119 | Một POST `/login.php` (gốc của S4) | **TODO: cần xác minh thêm** — §6 bảng thiết kế (có cột MITRE) không liệt kê 100119; 100119 chỉ xuất hiện ở bảng "đang chạy" vốn không có cột MITRE | S4 (gốc) |
| 100120 | Brute force đăng nhập DVWA | T1110.001 | S4 |
| 100150 | — (alert Active Response, nêu ở threat-model §5.2/§7) | **TODO: cần xác minh thêm** — rule 100150 không có trong data-model §6 nên không có cột MITRE để tra | (AR) |
| 100151 | — (alert Active Response, nêu ở threat-model §5.2/§7) | **TODO: cần xác minh thêm** — rule 100151 không có trong data-model §6 nên không có cột MITRE để tra | (AR) |
| 100152 | — (alert Active Response, nêu ở threat-model §5.2/§7) | **TODO: cần xác minh thêm** — rule 100152 không có trong data-model §6 nên không có cột MITRE để tra | (AR) |
| 100200 | OPNsense chặn kết nối (gốc) | — (rule nền; §6 ghi "—", không gán kỹ thuật) | (gốc) |
| 100201 | Quét cổng | T1046 | S5 |
| 100202 | WAN cố truy cập Internal/SOC | T1133 | S6 |
| 100203 | DMZ → Internal bị chặn (nghi bị chiếm) | T1021 | S6 |
| 100204 | DMZ → Internal bị chặn (P05) | **TODO: cần xác minh thêm** — 100204 chỉ nằm ở bảng "đang chạy" của §6 (không có cột MITRE); bảng thiết kế có cột MITRE không liệt kê 100204 | S6 |
| 100205 | DMZ → SOC bị chặn | **TODO: cần xác minh thêm** — 100205 chỉ nằm ở bảng "đang chạy" của §6 (không có cột MITRE); bảng thiết kế có cột MITRE không liệt kê 100205 | S6 |
| 100206 | Internal → SOC bị chặn | **TODO: cần xác minh thêm** — 100206 chỉ nằm ở bảng "đang chạy" của §6 (không có cột MITRE); bảng thiết kế có cột MITRE không liệt kê 100206 | S6 |
| 100301 | Đăng nhập thất bại (4625/4771) | T1110 | S7 |
| 100304 | Thêm thành viên nhóm đặc quyền | T1098 | S8 |
| 100305 | Tạo tài khoản mới (4720) | T1136.002 | S8 |

> **Ghi chú đối chiếu hai bảng §6**: với 100203, bảng thiết kế mô tả "DMZ → Internal bị chặn (nghi bị chiếm)"
> (MITRE T1021) trong khi bảng "đang chạy" mô tả 100203 là "WAN → SOC bị chặn". MITRE ở trên lấy từ **bảng thiết
> kế** vì đó là bảng duy nhất có cột MITRE trong §6.

---

## 9. Kiểm soát bù (compensating controls)

Tóm tắt các kiểm soát bù đã nêu rải rác ở §2–§7, gom lại để tiện tra cứu:

- **Zoning default-deny (fw01)**: phân vùng P01–P15 theo vùng mạng; mặc định chặn, chỉ mở luồng cho phép;
  `filterlog` ghi vùng + UUID rule (§4.1). fw01 chặn DMZ→Internal/SOC (rule 100204/100205) để hạn chế lan ngang
  từ web01 (§4.3).
- **Default-deny trên kênh Tailscale (TB-1)**: hai lớp — **ACL tailnet** theo `tag` **và** `ufw` theo cgroup
  `tailscaled`, kèm `ip_forward=0`, `--netfilter-mode=off`; chỉ **3 luồng** T01/T02/T03 được phép (§4.5). Đây là
  đường **duy nhất** nối lab ra ngoài host.
- **Four-Eyes (TB-5, tầng SOAR)**: phê duyệt hai người được **backend-enforce phía SOAR** (kiểm
  `requested_by != approver_id` trong code + DB CHECK constraint, kèm Break-Glass TTL 15 phút) — là
  **dependency/giả định bên ngoài**, không phải kiểm soát của repo hạ tầng. Hạ tầng bù bằng việc **giảm tác động**:
  timeout 900 s tự gỡ, scope 2 agent, mọi AR đều để lại alert (§5.3).
- **HMAC webhook (TB-4)**: ký HMAC-SHA256 **V1** (`X-SOC-Signature`) + **V2** (`X-SOC-Signature-V2`) +
  `X-SOC-Webhook-Key`; ký trên **đúng bytes** body, kèm `X-SOC-Timestamp`; HTTPS verify bằng CA `SOC-AIsoar-Lab-CA`
  (không `-k`), TLS ≥ 1.2; thiếu chữ ký → SOAR trả 401 (§4.6).
- **Egress hardening (wazuh01)**: outbound không phải Tailscale bị chặn (rule 100410), cấu hình egress/forwarding
  /Tailscale bị sửa sẽ cảnh báo (rule 100411); kết hợp `ufw` cgroup `tailscaled`, `ip_forward=0`,
  `--netfilter-mode=off` (§4.2, §4.5). Bảng kiểm soát egress chi tiết **E01–E06** (`ufw`, default deny outgoing)
  trích nguyên văn từ `specs/001-soc-infra-lab/data-model.md` §4.3:

| # | Interface ra | Điều kiện | Hành động | Log |
|---|---|---|---|---|
| E01 | `${WAZUH_NAT_IFACE}` (NAT) | gói thuộc cgroup `system.slice/tailscaled.service` | accept | không |
| E02 | `${WAZUH_NAT_IFACE}` (NAT) | mọi gói khác | drop | có — `[UFW EGRESS BLOCK]` → rule 100410 |
| E03 | `tailscale0` | TCP `${SOAR_WEBHOOK_PORT}` tới `100.64.0.0/10` | accept | không |
| E04 | `tailscale0` | mọi gói khác (trừ `ESTABLISHED`) | drop | có |
| E05 | `${WAZUH_MGMT_IFACE}` (SOC) | UDP 53/123 tới `10.10.40.254`; `ESTABLISHED` | accept | không |
| E06 | `${WAZUH_MGMT_IFACE}` (SOC) | mọi gói khác | drop | có |
| — | kernel | `net.ipv4.ip_forward=0`, `net.ipv6.conf.all.forwarding=0` | không chuyển tiếp | FIM (100411) nếu bị sửa |

  Hiệu quả: wazuh01 chỉ được ra ngoài đúng hai luồng cần thiết — kênh NAT riêng cho tiến trình `tailscaled` (E01)
  và webhook SOAR trên tailnet (E03) — còn DNS/NTP nội bộ giới hạn ở gateway SOC (E05); mọi luồng khác bị drop và
  ghi log để sinh alert (E02/E04/E06).
