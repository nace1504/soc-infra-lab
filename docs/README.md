# Chỉ mục tài liệu — soc-infra-lab

Thư mục `docs/` chia làm 3 nhóm rõ ràng, không còn để lẫn tài liệu kỹ thuật gốc với tài liệu PM/SDLC:

## 1. [`01-ky-thuat/`](01-ky-thuat/) — Nguồn sự thật kỹ thuật

Tài liệu kỹ thuật gốc, viết xuyên suốt quá trình xây dựng, **cập nhật liên tục** khi hệ thống thay đổi:

| File/thư mục | Nội dung |
|---|---|
| `architecture.md` | Kiến trúc tổng thể, bảng rule Wazuh |
| `decisions.md` | ADR — log quyết định kỹ thuật theo ngày |
| `threat-model.md` | STRIDE + bảng tổng hợp rủi ro (R-xxx) |
| `risks-limitations.md` | Rủi ro/giới hạn đã biết, lý do cắt phạm vi |
| `compliance-matrix.md` | Ma trận FR/Risk ↔ MITRE ATT&CK |
| `versions.md` | Phiên bản phần mềm đã pin |
| `implementation.md` | Chi tiết triển khai từng VM (how-to) |
| `test-plan.md` | Kế hoạch kiểm thử 7 kịch bản |
| `glossary.md`, `vm-build-notes.md`, `CHANGES-vs-design.md`, `weekly-report.md` | Phụ trợ |
| `design/` | HLD, LLD, SDD, RUNBOOK (vận hành) |
| `network/` | Policy matrix (ACL↔rule), cấu hình VMnet |
| `interface/` | Hợp đồng API/webhook với nhóm SOAR |
| `scenarios/` | S1–S8 — chi tiết từng kịch bản tấn công |
| `runbooks/` | Runbook theo task T0xx |
| `snapshots/` | Trạng thái chốt từng VM |
| `spikes/` | 5 spike khả thi kỹ thuật (SP1–SP5) |

## 2. [`02-soc-operations/`](02-soc-operations/) — Tài liệu vận hành SOC chuyên biệt

Không theo khung PM/SDLC chung — dựa trên MITRE 11 Strategies + SOC-CMM (xem `00-FRAMEWORK.md`). Đây là lớp
tài liệu **lấp khoảng trống thật** mà khung PM/SDLC không có: use case/detection catalog, triage matrix,
playbook phản ứng theo loại alert, detection engineering lifecycle, SOC maturity assessment.

| File | Nội dung |
|---|---|
| `00-FRAMEWORK.md` | Đề xuất khung (MITRE 11 Strategies + SOC-CMM) |
| `detection-use-case-catalog.md` | 15 rule → ATT&CK, logic, trạng thái tune FP |
| `alert-triage-escalation-matrix.md` | Mỗi rule ID → việc cần làm, khi nào escalate |
| `detection-engineering-lifecycle.md` | Quy trình 7 bước tune rule (khái quát từ 100103/100304) |
| `incident-response-playbook-per-alert.md` | 6 playbook phản ứng theo loại alert (khác playbook sự cố vận hành) |
| `soc-maturity-assessment.md` | Tự chấm điểm SOC-CMM 5 domain (trung bình 2.4/5) |

## 3. [`03-phu-luc-pm-sdlc/`](03-phu-luc-pm-sdlc/) — Phụ lục PM/SDLC 8-phase

Bộ tài liệu hồi cứu theo khung PM/SDLC chuẩn CNTT/ATTT (~61 mục catalog), viết dựa trên thực tế đã triển khai.
Giữ làm **phụ lục báo cáo đồ án**, không phải nguồn sự thật kỹ thuật (nguồn sự thật luôn là nhóm 1).

| Thư mục | Phase |
|---|---|
| `phase1-khoi-tao-lap-ke-hoach/` | 1 — Khởi tạo/Lập kế hoạch |
| `phase2-phan-tich-yeu-cau/` | 2 — Phân tích yêu cầu |
| `phase3-thiet-ke/` | 3 — Thiết kế (bổ sung, HLD/LLD/SDD gốc nằm ở nhóm 1) |
| `phase4-trien-khai/` | 4 — Triển khai/Xây dựng |
| `phase5-kiem-thu/` | 5 — Kiểm thử |
| `phase6-nghiem-thu-golive/` | 6 — Nghiệm thu/Go-live |
| `phase7-van-hanh-bao-tri/` | 7 — Vận hành/Bảo trì |
| `phase8-ket-thuc/` | 8 — Kết thúc |
| `xuyen-suot/` | Tài liệu xuyên suốt (chính sách, SoA, version control log) |

## Nguồn yêu cầu/thiết kế gốc (Spec-Kit, ngoài `docs/`)

`specs/001-soc-infra-lab/{spec.md,plan.md,data-model.md,research.md,quickstart.md,tasks.md}` — nguồn sự thật
cho yêu cầu (User Stories, FR, Success Criteria), tất cả tài liệu trong 3 nhóm trên tham chiếu tới đây thay vì
lặp lại nội dung.
