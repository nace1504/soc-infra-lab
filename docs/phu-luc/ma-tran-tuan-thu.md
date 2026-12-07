# Phụ lục A — Ma trận Tuân thủ & Compliance Mapping

> Tài liệu này gộp nội dung từ 2 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/phu-luc/ma-tran-tuan-thu.md -->

# Ma trận đối chiếu — SOC infra lab

> Hai bảng: **(1)** đối chiếu yêu cầu/nghiệm thu nội bộ (FR-xx, V-xx) với trạng thái thật; **(2)** đối chiếu
> kịch bản với khung MITRE ATT&CK for Enterprise. Trạng thái lấy từ
> [`docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`](test-plan.md), [`docs/01-ky-thuat/scenarios/S*.md`](scenarios/),
> [`docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md`](risks-limitations.md) (tham chiếu, không chép lại). FR/V **chỉ** lấy từ
> `specs/001-soc-infra-lab/spec.md` và `quickstart.md` — không tự thêm, không đổi tiêu chí.

**Chú giải trạng thái**: ✅ **Đạt** (có bằng chứng) · 🟡 **Đạt một phần** · ❌ **Chưa đạt** ·
⬜ **Không áp dụng — đã cắt phạm vi** (chế độ nhanh 2026-11-26; xem `risks-limitations.md` §1).

---

## BẢNG 1 — Đối chiếu nội bộ

### 1A. Functional Requirements (FR-xx, `spec.md`)

| FR | Yêu cầu (rút gọn) | Trạng thái | Căn cứ / ghi chú |
|---|---|---|---|
| FR-001 | 4 vùng mạng tách biệt, mọi lưu lượng qua firewall | ✅ Đạt | architecture §2/§3 (WAN/DMZ/Internal/SOC) |
| FR-002 | Firewall default-deny giữa các vùng | ✅ Đạt | fw01 P01–P15, `policy-matrix` |
| FR-003 | Ma trận chính sách tối thiểu (WAN→DMZ web…) | ✅ Đạt | policy-matrix P01–P15 |
| FR-004 | Log mọi kết nối bị chặn + đánh dấu luồng cho phép | ✅ Đạt | `filterlog`→syslog→100200–100206 |
| FR-005 | Không ra Internet thật khi chạy kịch bản (trừ kênh wazuh) | ✅ Đạt | ufw cgroup, `ip_forward=0` |
| FR-006 | DMZ có web DVWA, chỉ truy cập qua WAF | ✅ Đạt | web01 Nginx:80→Apache mod_security2+DVWA |
| FR-007 | WAF phát hiện SQLi, XSS, **command injection, path traversal** | 🟡 Đạt một phần | Chỉ SQLi (S1) + XSS (S2); cmdi/path traversal **cắt theo S3** (risks §1) |
| FR-008 | WAF chuyển chế độ chặn ↔ chỉ phát hiện | ⬜ Không áp dụng | CRS mặc định, không detect-only (V-04/T056 cắt) |
| FR-009 | WAF log mỗi request bị gắn cờ (giờ, IP, URL, loại, hành động) | ✅ Đạt | ModSecurity log → 100101/100103/100110 |
| FR-010 | Web gửi access log + error log về Wazuh | ✅ Đạt | agent 001 (nginx access syslog + apache error) |
| FR-011 | WAF ngừng → truy cập web bị gián đoạn, không đi thẳng DVWA | 🟡 Đạt một phần | ModSecurity nằm trong Apache (chỉ localhost) → không có đường vòng; **chưa kiểm fail-closed** (V-08/T059 cắt) |
| FR-012 | Internal có DC Windows, miền mô phỏng | ✅ Đạt | dc01 `corp.internal` |
| FR-013 | DC gửi Wazuh: login OK/fail, **khoá tài khoản**, đổi user/nhóm | 🟡 Đạt một phần | 4624/4625/4720/4728/4732 có; **bỏ 4740 (khoá)** (risks §1) |
| FR-014 | Wazuh ở SOC, nhận log từ fw/WAF/web/DC | ✅ Đạt | architecture §4.1 |
| FR-015 | Dashboard xem alert theo nguồn/kịch bản/IP/thời gian | 🟡 Đạt một phần | Dùng dashboard Wazuh **mặc định** (lọc được); chưa dựng "SOC Lab" riêng (V-13/T060 cắt) |
| FR-016 | Có rule/alert cho mọi kịch bản; phân biệt đơn lẻ vs lặp lại | ✅ Đạt | 7/7 KB có rule; vd 100119(lv3)↔100120(lv10), 100200↔100201 (S3 cắt) |
| FR-017 | Mọi máy đồng bộ thời gian từ cùng một nguồn lab | 🟡 Đạt một phần | fw01 ntpd (LOCAL) phục vụ DMZ/INT/SOC; chrony/NTP đầy đủ cắt (T037/T102/T108); drift sau host sleep → R-OPS1 |
| FR-018 | Log khi Wazuh tạm ngừng ≤ 10 phút không mất | ❌ Chưa đạt | V-07 chưa kiểm (T011/T102 cắt); liên quan rủi ro toàn vẹn R-AR3 |
| FR-019 | Máy attacker ở WAN (S1–6) chuyển sang Internal (S7–8), đủ công cụ | ✅ Đạt | kali01 dual-homed (profile `web`/`ad`) |
| FR-020 | Mỗi kịch bản có tài liệu (mục tiêu, bước, kết quả, rule) | ✅ Đạt | `docs/01-ky-thuat/scenarios/S*.md` |
| FR-021 | Kịch bản AD (7,8) chạy được mà không mở WAN→Internal | ✅ Đạt | profile `ad`, kali `eth2` Internal |
| FR-022 | Cung cấp cả webhook push lẫn pull | ✅ Đạt | webhook push (SOAR thật) + pull Indexer |
| FR-022a | Webhook và pull cùng nội dung cốt lõi | 🟡 Đạt một phần | Cùng alert theo thiết kế; V-32 (push=pull, SOAR thật) cắt (T088) |
| FR-022b | Endpoint webhook chết → alert vẫn pull được | 🟡 Đạt một phần | Indexer luôn lưu alert; V-36 (100405) cắt |
| FR-023 | Tài khoản SOAR quyền tối thiểu (chỉ đọc, không sửa) | ✅ Đạt | user `soar` role `soar_read` (đọc 200/ghi 403, T093) |
| FR-024 | Tài liệu interface (endpoint, auth, format) | ✅ Đạt | `docs/phu-luc/interface-tich-hop-soar.md` + contracts |
| FR-025 | SOAR chỉ nối lab qua kênh tích hợp | ✅ Đạt | Tailscale là đường duy nhất |
| FR-025a | Wazuh là VM duy nhất ra Internet qua NIC NAT riêng | ✅ Đạt | ufw cgroup `tailscaled`, `ip_forward=0` |
| FR-025b | Kênh chỉ 3 luồng (ACL tailnet default-deny + ufw) | 🟡 Đạt một phần | ufw + ACL đúng 3 luồng; tự áp/tự kiểm ACL cắt (V-29/T078); ACL quản lý tay → R-NET-1 |
| FR-025c | WAN/DMZ/Internal không có đường tới kênh | 🟡 Đạt một phần | P15 floating chặn; kiểm V-35/V-38 với kênh thật cắt |
| FR-025d | Log mọi truy cập API/Indexer qua kênh (user, IP, kết quả) | 🟡 Đạt một phần | Pull Indexer chạy; rule audit 100403/100404/100406/100409 cắt (T082/083) |
| FR-025e | NIC NAT wazuh kết nối ở mọi profile + được kiểm | ✅ Đạt | `startConnected=TRUE` + `egress-check` + lab-netcheck |
| FR-025f | Alert phân biệt SOAR hợp lệ / sai nguồn / sửa cấu hình | 🟡 Đạt một phần | FIM 100411 có; V-39/V-50 (100407) cắt |
| FR-025g | Biện pháp bù hiệu lực + kiểm trước khi NAT kết nối | ✅ Đạt | `egress-check` PASS trước, lab-netcheck |
| FR-026 | Mỗi VM có snapshot baseline + tài liệu khôi phục | 🟡 Đạt một phần | Snapshot `20-demo-ready`/`30-soar-connected` + runbooks; kiểm khôi phục V-40 cắt (T098) |
| FR-027 | Mọi cấu hình/script/ma trận/IP-port lưu trong repo | ✅ Đạt | `configs/`, `scripts/`, `docs/01-ky-thuat/network/` |
| FR-028 | Đổi mật khẩu mặc định mọi sản phẩm | ✅ Đạt | kali user (T025), Wazuh/.env, console fw01 |
| FR-029 | Tổng RAM VM đồng thời ≤ giới hạn host | ✅ Đạt | lab-up kiểm ngân sách RAM theo profile |
| FR-029a | Định nghĩa run profile | ✅ Đạt | `web`/`ad`/`integration` (lab-up `ValidateSet`) |
| FR-029b | Wazuh + firewall có trong mọi profile | ✅ Đạt | lab-up (fw01+wazuh01 nền) |

### 1B. Acceptance criteria (V-xx, `quickstart.md`)

> Lưu ý: nhiều V-xx bị đánh **DEFERRED** chính thức trong `quickstart.md` (chế độ nhanh 26/11) → xếp
> ⬜ Không áp dụng. Tiêu chí gốc giữ nguyên, **không** đổi.

| V | Kiểm chứng (rút gọn) | Trạng thái | Căn cứ / ghi chú |
|---|---|---|---|
| V-01 | Nguồn log web (L1–L4) | ⬜ Không áp dụng | T040 cắt |
| V-02 | Đồng bộ giờ ≤ 2 s | ⬜ Không áp dụng | T102 cắt; dc01 +5 s, fw01 drift (R-OPS1) |
| V-03 | S1 SQLi (WAF block) | ✅ Đạt | smoke mock 3/3 + SOAR thật 202 (test-plan S1) |
| V-04 | S1 WAF detect-only (100102) | ⬜ Không áp dụng | T056 cắt |
| V-05 | S2 XSS + S4 brute force | ✅ Đạt | S2/S4 smoke mock 3/3 (test-plan) |
| V-06 | Tỉ lệ chặn WAF ≥ 90% | ⬜ Không áp dụng | T058 cắt |
| V-07 | Wazuh tạm dừng không mất log | ⬜ Không áp dụng | T102 cắt (liên quan FR-018, R-AR3) |
| V-08 | Fail-closed WAF | ⬜ Không áp dụng | T059 cắt |
| V-09 | S5 quét cổng (100201) | ✅ Đạt | smoke mock 3/3 + SOAR 202 (test-plan S5) |
| V-10 | S6 vùng cấm (100202/100203) | 🟡 Đạt một phần | 100202/100203 đạt; **100204–100206 chưa test** (test-plan S6) |
| V-11 | Luồng hợp lệ web01 | ⬜ Không áp dụng | T065–T066 cắt |
| V-12 | Không ra mạng thật (kênh on) | ⬜ Không áp dụng | T065–T066 cắt |
| V-13 | Dashboard "SOC Lab" | ⬜ Không áp dụng | T060 cắt (dùng dashboard mặc định) |
| V-14 | Biện pháp bù khi kênh on | ⬜ Không áp dụng | T065–T066 cắt |
| V-20 | Nguồn log AD (L1,L5,L6) | ⬜ Không áp dụng | T040 cắt; L6 Sysmon bỏ |
| V-21 | Đăng nhập AD bình thường (4624) | ⬜ Không áp dụng | cắt (chỉ smoke S7/S8) |
| V-22 | S7 brute force AD | ✅ Đạt¹ | smoke 3/3 (ghi docs) + SOAR 202; **tiêu chí đổi**: 100301 thay 100302/100303 (khoá bỏ) |
| V-23 | S8 nhóm đặc quyền (100305/100304) | 🟡 Đạt một phần | smoke 3/3 **chỉ ghi docs**, thiếu log thô; chưa tới SOAR thật (test-plan S8) |
| V-24 | Cô lập Internal | ⬜ Không áp dụng | T076 cắt |
| V-25 | Alert AD tới SOAR khi đang chạy | ⬜ Không áp dụng | với SOAR thật T092 cắt |
| V-29 | ACL tests 100% PASS | ⬜ Không áp dụng | T078 cắt (ACL tay) → R-NET-1 |
| V-30 | C1 pull Indexer | 🟡 Đạt một phần | đọc Indexer 200 (T093); API/rule 100406 cắt |
| V-31 | C1 push webhook (100101, HMAC) | 🟡 Đạt một phần | push tới SOAR thật 202 có (evidence 28/11); rule audit 100401 cắt |
| V-32 | Push = pull (trùng khớp) | ⬜ Không áp dụng | với SOAR thật T088 cắt |
| V-33 | Quyền tối thiểu (ghi 403) | 🟡 Đạt một phần | Indexer ghi 403 có (T093); phần API `soar_ro` không áp dụng (không tạo `soar_ro`) |
| V-34 | C2 ngoài allowlist (403) | ⬜ Không áp dụng | T091 cắt |
| V-35 | C3 vùng khác tới kênh | ⬜ Không áp dụng | cắt |
| V-36 | Webhook lỗi → pull vẫn được | ⬜ Không áp dụng | cắt |
| V-37 | C4 egress wazuh01 bị chặn | ⬜ Không áp dụng | T066 cắt (có egress-check nhưng không chạy như V-37) |
| V-38 | C4 không định tuyến | ⬜ Không áp dụng | cắt |
| V-39 | Sửa cấu hình egress (FIM 100411) | ⬜ Không áp dụng | cắt |
| V-50 | Tài khoản SOAR từ nguồn lạ (100407) | ⬜ Không áp dụng | T091/T036 cắt |
| V-51 | Cửa sổ provisioning ngắt kênh | ⬜ Không áp dụng | T099 cắt |
| V-52 | Thời gian tích hợp ≤ 30 phút | ⬜ Không áp dụng | T094 cắt |
| V-53 | Không bật lab khi cửa sổ mở | ⬜ Không áp dụng | T099 cắt (lab-up có từ chối khi NIC khác nối — chưa kiểm như V-53) |
| V-54 | Đóng cửa sổ, bật lại | ⬜ Không áp dụng | T099 cắt |
| V-55 | Kiểm tra bắt lỗi (netcheck/egress FAIL) | ⬜ Không áp dụng | T099 cắt |
| V-40 | Khôi phục baseline ≤ 30 phút | ⬜ Không áp dụng | T098 cắt (snapshot `20-demo-ready`) |
| V-41 | Thời gian khởi động profile ≤ 10 phút | ⬜ Không áp dụng | T100 cắt |
| V-42 | Không bí mật trong repo (gitleaks 0) | ✅ Đạt | gitleaks quét lịch sử + rewrite dọn 3 giá trị tailnet (commit 05/12); SC-010 |
| V-43 | Tái lập bởi người khác | ⬜ Không áp dụng | T103 cắt (có runbook nhưng chưa kiểm bởi người khác) |

> ¹ V-22: smoke 3/3 của S7 chỉ ghi trong `docs/`, không có file `evidence/raw/` thô (xem test-plan S7).
>
> **TODO**: không có mục FR/V nào trong spec/quickstart bị thiếu dữ liệu để đối chiếu — mọi FR-001…FR-029b và
> V-01…V-55 đều có trong spec gốc và đã xếp trạng thái ở trên.

---

## BẢNG 2 — Đối chiếu MITRE ATT&CK

> Khung tham chiếu: **MITRE ATT&CK for Enterprise** (không ghi số phiên bản vì không chắc chắn). Technique ID
> dùng mã chuẩn; mapping nào chưa chắc đánh dấu **"cần kiểm lại"**. Rule Wazuh lấy từ `docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md`
> §4.2; cột AR theo `docs/01-ky-thuat/scenarios/` + ADR-63.

| Kịch bản | Mô tả kỹ thuật | Technique ID + tên | Tactic | Rule Wazuh | Active Response |
|---|---|---|---|---|---|
| **S1** | SQL injection vào DVWA qua WAF | **T1190** Exploit Public-Facing Application | Initial Access (TA0001) | 100101, 100110 | Có (firewall-drop web01; ADR-63) |
| **S2** | XSS phản xạ + lưu trữ vào DVWA | **T1190** Exploit Public-Facing Application | Initial Access (TA0001) | 100103, 100110 | Có (firewall-drop web01; ADR-63) |
| **S4** | Brute force form đăng nhập `/login.php` (hydra) | **T1110.001** Brute Force: Password Guessing | Credential Access (TA0006) | 100119, 100120 | Có (firewall-drop web01) |
| **S5** | Quét cổng web01/fw01 (nmap) | **T1046** Network Service Discovery | Discovery (TA0007) | 100200, 100201 | Không |
| **S6** | Thử kết nối dịch vụ ở vùng bị cấm (445/3389/88…) | **T1046** Network Service Discovery *(cần kiểm lại)* | Discovery (TA0007) | 100200, 100202–100206 | Không |
| **S7** | Password spray / brute force SMB vào DC (netexec) | **T1110.003** Brute Force: Password Spraying | Credential Access (TA0006) | 100301 | Có (netsh dc01) |
| **S8** | Tạo user AD mới (`net rpc user add`) | **T1136.002** Create Account: Domain Account | Persistence (TA0003) | 100305 | Không |
| **S8** | Thêm user vào nhóm **Domain Admins** | **T1098** Account Manipulation | Privilege Escalation (TA0004) / Persistence | 100304 (lv12) | Không |

**Ghi chú mapping:**

- **S2**: ngoài T1190 (tấn công chính ứng dụng web), XSS lưu trữ nhằm vào *người dùng trình duyệt* có thể liên
  quan **T1189** Drive-by Compromise — **cần kiểm lại** tuỳ góc nhìn (tấn công server hay client). Chọn T1190
  làm chính vì đích kiểm thử là WAF/ứng dụng web01.
- **S6**: đây là **kiểm phân vùng firewall** (segmentation) hơn là một kỹ thuật tấn công đơn lẻ; ánh xạ gần đúng
  **T1046** (dò dịch vụ qua các cổng). Nếu xét riêng việc chạm SMB(445)/RDP(3389) giữa các vùng, có thể liên
  quan **T1021** Remote Services (Lateral Movement) — **cần kiểm lại**.
- **S4 vs S7**: cả hai là T1110 (Brute Force). S4 dùng nhiều mật khẩu cho mỗi user (nghiêng **.001 Password
  Guessing**); S7 `netexec --continue-on-success` với danh sách user × mật khẩu (nghiêng **.003 Password
  Spraying**). Phân loại sub-technique theo đặc điểm bộ từ điển — **cần kiểm lại** nếu muốn chính xác tuyệt đối.
- **S8**: tách 2 dòng vì gồm 2 hành vi riêng (tạo tài khoản domain = T1136.002; thêm vào nhóm đặc quyền =
  T1098), khớp đúng 2 rule 100305/100304.


---

<!-- Nguồn gốc: docs/phu-luc/ma-tran-tuan-thu.md -->

# Security Requirements: yêu cầu ATTT và compliance mapping

> Hồi cứu 07/12/2026. Mapping dưới đây đối chiếu kiểm soát **đã triển khai thật** trong lab với 4 khung
> tham chiếu được yêu cầu (ISO 27001, NIST CSF, TCVN 11930, Nghị định 13/2023). Đây là **mapping minh
> hoạ ở mức ý tưởng cho đồ án**, không phải kết quả đánh giá tuân thủ chính thức/kiểm toán.

## 1. Yêu cầu ATTT cốt lõi của lab

Rút từ `.specify/memory/constitution.md` và `specs/001-soc-infra-lab/spec.md`:

- Cô lập hoàn toàn lab khỏi mạng thật (ngoại trừ kênh tích hợp có kiểm soát).
- Phân vùng mạng theo least-privilege, default-deny.
- Mọi thành phần phải có log về Wazuh (trừ ngoại lệ attacker — constitution nguyên tắc III).
- Tài khoản quyền tối thiểu cho bên thứ 3 (SOAR/AI).
- Không bí mật nào trong lịch sử repo (gitleaks).

## 2. Mapping — ISO/IEC 27001:2022 (Annex A, chọn lọc)

| Kiểm soát lab đã làm | Annex A liên quan | Trạng thái |
|---|---|---|
| Phân vùng mạng 4 vùng, default-deny | A.8.20 Network security, A.8.22 Segregation of networks | ✅ Đạt |
| Log tập trung về Wazuh, dashboard giám sát | A.8.15 Logging, A.8.16 Monitoring activities | 🟡 Đạt một phần (một số nguồn log DEFERRED — FR-017/018) |
| Rule/alert cho hành vi tấn công | A.8.16 Monitoring activities | ✅ Đạt (7/7 kịch bản) |
| Tài khoản SOAR quyền tối thiểu, chỉ đọc | A.8.2 Privileged access rights, A.5.15 Access control | ✅ Đạt |
| Đổi mật khẩu mặc định mọi sản phẩm | A.8.5 Secure authentication | ✅ Đạt |
| Không bí mật trong lịch sử repo | A.8.12 Data leakage prevention (tinh thần) | ✅ Đạt (gitleaks) |
| Ghi nhận rủi ro, giới hạn, quyết định (ADR, risk register) | A.5.7 Threat intelligence (tinh thần), A.5.1 Policies for information security | ✅ Đạt (`docs/phu-luc/nhat-ky-quyet-dinh.md`, `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`) |
| Quản lý thay đổi cấu hình (rule, firewall) có ghi lại | A.8.32 Change management | 🟡 Đạt một phần (ghi trong commit/ADR, chưa có quy trình CR hình thức — xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/change-request-template.md`, Phase 4) |

## 3. Mapping — NIST Cybersecurity Framework (CSF) 2.0

| Hàm (Function) | Hoạt động trong lab | Trạng thái |
|---|---|---|
| **Govern (GV)** | Constitution (`.specify/memory/constitution.md`), Project Charter, Risk Register | ✅ Có tài liệu quản trị rõ ràng ở mức đồ án |
| **Identify (ID)** | Threat model (`docs/phu-luc/mo-hinh-moi-de-doa.md`), Asset inventory (Phase xuyên suốt) | ✅ Đạt |
| **Protect (PR)** | Firewall phân vùng, WAF, least-privilege account, encryption (TLS kênh tích hợp) | ✅ Đạt phần lớn |
| **Detect (DE)** | Wazuh rule/alert cho 7 kịch bản | ✅ Đạt (sau khi vá 4 lỗi rule 06–07/12/2026) |
| **Respond (RS)** | Active Response (firewall-drop, netsh) phía SOAR, Four-Eyes/Break-Glass | 🟡 Đạt một phần — hạ tầng cung cấp API, cơ chế duyệt ở phía SOAR (R-AR1, R-AR2) |
| **Recover (RC)** | Snapshot VM, runbook khôi phục | 🟡 Đạt một phần — chưa đo thời gian khôi phục (SC-008 DEFERRED) |

## 4. Mapping — TCVN 11930:2018 (Yêu cầu cơ bản về ATTT cho hệ thống thông tin theo cấp độ)

> Lab không được phân loại cấp độ chính thức (không phải hệ thống thông tin thật thuộc đối tượng áp
> dụng của tiêu chuẩn); mapping dưới đây đối chiếu **tinh thần** các nhóm yêu cầu cơ bản.

| Nhóm yêu cầu TCVN 11930 | Minh hoạ trong lab | Trạng thái |
|---|---|---|
| Bảo đảm an toàn mạng | Phân vùng 4 vùng, firewall default-deny | ✅ Đạt |
| Bảo đảm an toàn máy chủ/máy trạm | Hardening cơ bản (SSH key-only, đổi mật khẩu mặc định) | 🟡 Đạt một phần — chưa có checklist CIS Benchmark đầy đủ (xem `docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/hardening-checklist.md`, Phase 4) |
| Bảo đảm an toàn ứng dụng | WAF trước DVWA (CRS mặc định, chưa tinh chỉnh) | 🟡 Đạt một phần |
| Bảo đảm an toàn dữ liệu | Không dữ liệu thật trong lab (dữ liệu test) | ✅ Không áp dụng rủi ro thật |
| Quản lý người dùng, xác thực, phân quyền | AD domain, tài khoản SOAR quyền tối thiểu | ✅ Đạt |
| Giám sát, ghi log | Wazuh dashboard, rule alert | 🟡 Đạt một phần |

## 5. Mapping — Nghị định 13/2023/NĐ-CP (Bảo vệ dữ liệu cá nhân)

**Phần lớn không áp dụng**: lab không xử lý dữ liệu cá nhân thật. Toàn bộ dữ liệu AD (3 user mẫu +
`it_admin`) là dữ liệu test do nhóm tự tạo, mật khẩu test trong `tests/kali01/scenarios.sh`, domain
`corp.internal` không gắn với tổ chức/cá nhân thật (xem `docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md` §2). Vì vậy:

- Không có nghĩa vụ thông báo xử lý dữ liệu cá nhân, không cần đánh giá tác động (DPIA).
- Điểm liên quan duy nhất: tài liệu/ảnh chụp bằng chứng (`evidence/`) phải che các giá trị nhạy cảm
  thật (IP tailnet thật, token, khoá) trước khi công khai — đã thực hiện (xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/business-case.md`
  và lịch sử rewrite dọn tailnet 05/12/2026, `docs/phu-luc/ma-tran-tuan-thu.md` V-42).

## 6. Threat Model & Risk Assessment

Đã có đầy đủ và cập nhật tại `docs/phu-luc/mo-hinh-moi-de-doa.md` (không viết lại ở đây để tránh hai nguồn sự thật) —
bao gồm toàn bộ ID R-xxx, cập nhật trạng thái tới 07/12/2026 trong `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`.

---
*Phase 2/8 hoàn tất (7/7 tài liệu). Tiếp theo: Phase 3 — `docs/01-ky-thuat/design/`.*
