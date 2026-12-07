# Functional và Non-functional Requirements

> Hồi cứu 07/12/2026. FR đầy đủ: `specs/001-soc-infra-lab/spec.md` (39 mục, FR-001–FR-029g — xem
> `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/srs.md` §3 cho bảng nhóm). Tài liệu này tập trung **rút ra và tổng hợp NFR**, vốn
> không được tách riêng trong spec gốc.

## Non-functional Requirements (rút ra từ spec + assumptions + thực tế vận hành)

| Loại NFR | Yêu cầu | Nguồn | Trạng thái thực tế |
|---|---|---|---|
| **Hiệu năng (Performance)** | Alert xuất hiện trên dashboard trong ≤ 60s từ hành vi tấn công (SC-002) | spec.md SC-002 | DEFERRED — chưa đo định lượng ≥95% |
| **Hiệu năng** | Webhook tới SOAR/AI trong ≤ 60s (SC-011) | spec.md SC-011 | 🟡 Smoke 3/3 tới mock; chưa đo ≥95% với SOAR thật |
| **Tài nguyên (Resource)** | Tổng RAM các VM chạy đồng thời ≤ ngân sách host (FR-029) | spec.md FR-029 | ✅ Đạt — run-profile giới hạn 13,7 GB thực tế |
| **Thời gian khởi động** | Mỗi profile sẵn sàng demo trong < 10 phút, không treo vì thiếu RAM (SC-012) | spec.md SC-012 | DEFERRED — chưa đo |
| **Khả năng phục hồi (Recoverability)** | Khôi phục toàn bộ lab về baseline trong < 30 phút (SC-008) | spec.md SC-008 | DEFERRED — có snapshot, chưa đo thời gian |
| **Độ tin cậy (Reliability)** | Log phát sinh khi Wazuh tạm dừng ≤ 10 phút không bị mất (FR-018) | spec.md FR-018 | ❌ Chưa đạt — liên quan R-AR3 |
| **Bảo mật (Security)** | Default-deny giữa mọi vùng mạng; chỉ 3 luồng được allowlist qua kênh tích hợp (FR-002, FR-025b) | spec.md | ✅ Đạt (ACL quản lý tay, chưa tự kiểm — R-NET-1) |
| **Bảo mật** | Tài khoản SOAR/AI quyền tối thiểu, không sửa được dữ liệu (FR-023) | spec.md FR-023 | ✅ Đạt — role `soar_read`, ghi → 403 |
| **Bảo mật** | Không lưu lượng nào từ lab ra mạng thật ngoài kênh tích hợp (FR-005, SC-009) | spec.md, constitution | ✅ Đạt — `egress-check` PASS |
| **Toàn vẹn dữ liệu (Integrity)** | Không có bí mật nào trong lịch sử repo (SC-010) | spec.md SC-010 | ✅ Đạt — gitleaks quét sạch, đã rewrite lịch sử dọn 3 giá trị tailnet |
| **Khả năng bảo trì (Maintainability)** | Mọi cấu hình/script/ma trận lưu trong repo, có version control (FR-027) | spec.md FR-027 | ✅ Đạt |
| **Khả năng chuyển giao (Portability/Reproducibility)** | Người khác dựng lại được lab chỉ bằng tài liệu trong repo (US5, V-43) | spec.md | 🟡 Có runbook đầy đủ; **chưa kiểm bởi người thứ ba** |
| **Khả năng quan sát (Observability)** | Dashboard xem alert theo nguồn/kịch bản/IP/thời gian (FR-015) | spec.md FR-015 | 🟡 Dùng dashboard Wazuh mặc định, chưa dựng dashboard riêng |

## Ghi chú

- Phần lớn NFR về đo lường định lượng (hiệu năng, thời gian khôi phục) bị **DEFERRED** có chủ đích do
  ràng buộc thời gian đồ án — xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` và `docs/01-ky-thuat/risks-limitations.md` §1.
- NFR bảo mật là nhóm được ưu tiên và đạt tốt nhất trong các nhóm NFR, phù hợp với trọng tâm đồ án
  An Toàn Thông Tin.

---
*Phase 2/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/use-cases.md`.*
