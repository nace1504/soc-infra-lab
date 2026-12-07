# SRS (Software/System Requirement Specification)

> Hồi cứu 07/12/2026. Đây là tài liệu **tổ chức lại** theo khung SRS chuẩn; nội dung MUST-statement đầy
> đủ của từng yêu cầu **không chép lại** ở đây — nguồn chính thức duy nhất là
> `specs/001-soc-infra-lab/spec.md` §Requirements (39 FR, từ FR-001 đến FR-029g).

## 1. Giới thiệu

- **Mục đích**: đặc tả yêu cầu hệ thống cho hạ tầng SOC mô phỏng doanh nghiệp.
- **Phạm vi**: xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md` §4.
- **Định nghĩa/thuật ngữ**: `docs/01-ky-thuat/glossary.md`.

## 2. Mô tả tổng quan hệ thống

Hệ thống gồm 4 vùng mạng (WAN/attacker, DMZ, Internal, SOC/Mgmt), 5 VM (fw01, web01, dc01, wazuh01,
kali01), vận hành theo run-profile (`web` hoặc `ad`) do giới hạn RAM host. Kiến trúc chi tiết:
`docs/01-ky-thuat/architecture.md`, `docs/01-ky-thuat/design/HLD.md`.

## 3. Yêu cầu cụ thể (specific requirements)

Nhóm theo chủ đề, mỗi nhóm trỏ về đúng mã FR trong spec.md (không diễn giải lại nội dung MUST để tránh
hai nguồn sự thật):

| Nhóm | Mã FR | Chủ đề |
|---|---|---|
| Phân vùng mạng & firewall | FR-001 – FR-005 | 4 vùng, default-deny, ma trận chính sách, logging, không ra mạng thật |
| DMZ: WAF + DVWA | FR-006 – FR-011 | WAF bắt buộc trước DVWA, log request, fail-closed |
| Internal: Active Directory | FR-012 – FR-013 | Domain controller, log sự kiện xác thực |
| SOC/Mgmt: Wazuh | FR-014 – FR-018 | Vị trí, dashboard, rule/alert, đồng bộ giờ, không mất log |
| Attacker & kịch bản | FR-019 – FR-021 | Vị trí máy attacker, tài liệu kịch bản, kịch bản AD không cần mở WAN→Internal |
| Interface SOAR/AI | FR-022 – FR-025g | Push+pull, quyền tối thiểu, tài liệu interface, kênh tích hợp Tailscale (7 yêu cầu con FR-025a–g) |
| Vận hành, tái lập, bảo mật | FR-026 – FR-029b | Snapshot, lưu cấu hình trong repo, đổi mật khẩu mặc định, ngân sách RAM, run profile |

Trạng thái đạt/chưa đạt của từng FR: `docs/01-ky-thuat/compliance-matrix.md` BẢNG 1A (đã có, không lặp lại).

## 4. Yêu cầu phi chức năng (Non-functional Requirements)

Spec gốc không tách riêng mục NFR; các yêu cầu phi chức năng được rút ra và tổng hợp tại
`docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/fr-nfr.md` (tài liệu kế tiếp trong Phase 2).

## 5. Yêu cầu giao diện ngoài (external interface requirements)

- Giao diện cho nhóm SOAR/AI: `docs/01-ky-thuat/interface/README.md`, `specs/001-soc-infra-lab/contracts/`.
- Giao diện quản trị: Wazuh dashboard (mặc định, chưa tuỳ biến — FR-015).
- Giao diện vận hành: `docs/01-ky-thuat/design/RUNBOOK.md`, `docs/01-ky-thuat/runbooks/`.

## 6. Ràng buộc thiết kế

RAM host 13,7 GB khả dụng → run-profile; không ra mạng thật (constitution nguyên tắc I); chỉ Tailscale
trên `wazuh01` ra Internet. Chi tiết: `.specify/memory/constitution.md`.

---
*Phase 2/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/fr-nfr.md`.*
