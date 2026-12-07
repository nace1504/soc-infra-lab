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
| Ghi nhận rủi ro, giới hạn, quyết định (ADR, risk register) | A.5.7 Threat intelligence (tinh thần), A.5.1 Policies for information security | ✅ Đạt (`docs/01-ky-thuat/decisions.md`, `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`) |
| Quản lý thay đổi cấu hình (rule, firewall) có ghi lại | A.8.32 Change management | 🟡 Đạt một phần (ghi trong commit/ADR, chưa có quy trình CR hình thức — xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/change-request-template.md`, Phase 4) |

## 3. Mapping — NIST Cybersecurity Framework (CSF) 2.0

| Hàm (Function) | Hoạt động trong lab | Trạng thái |
|---|---|---|
| **Govern (GV)** | Constitution (`.specify/memory/constitution.md`), Project Charter, Risk Register | ✅ Có tài liệu quản trị rõ ràng ở mức đồ án |
| **Identify (ID)** | Threat model (`docs/01-ky-thuat/threat-model.md`), Asset inventory (Phase xuyên suốt) | ✅ Đạt |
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
`corp.internal` không gắn với tổ chức/cá nhân thật (xem `docs/01-ky-thuat/risks-limitations.md` §2). Vì vậy:

- Không có nghĩa vụ thông báo xử lý dữ liệu cá nhân, không cần đánh giá tác động (DPIA).
- Điểm liên quan duy nhất: tài liệu/ảnh chụp bằng chứng (`evidence/`) phải che các giá trị nhạy cảm
  thật (IP tailnet thật, token, khoá) trước khi công khai — đã thực hiện (xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/business-case.md`
  và lịch sử rewrite dọn tailnet 05/12/2026, `docs/01-ky-thuat/compliance-matrix.md` V-42).

## 6. Threat Model & Risk Assessment

Đã có đầy đủ và cập nhật tại `docs/01-ky-thuat/threat-model.md` (không viết lại ở đây để tránh hai nguồn sự thật) —
bao gồm toàn bộ ID R-xxx, cập nhật trạng thái tới 07/12/2026 trong `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`.

---
*Phase 2/8 hoàn tất (7/7 tài liệu). Tiếp theo: Phase 3 — `docs/01-ky-thuat/design/`.*
