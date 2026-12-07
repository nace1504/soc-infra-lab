# Chỉ mục bộ tài liệu dự án (8-phase CNTT/ATTT)

Bộ tài liệu dưới đây được xây dựng lại ngày 07/12/2026 dựa trên thực tế đã triển khai, theo khung chuẩn 8-phase
CNTT/ATTT. Mỗi phase nằm trong một thư mục riêng (`docs/phaseN-...`) để không lẫn với tài liệu kỹ thuật gốc đã
có từ trước (`docs/01-ky-thuat/architecture.md`, `docs/01-ky-thuat/decisions.md`, `docs/01-ky-thuat/design/HLD.md`, `docs/01-ky-thuat/scenarios/`, `docs/01-ky-thuat/runbooks/`...).

| Phase | Thư mục | Nội dung |
|---|---|---|
| 1 — Khởi tạo/Lập kế hoạch | [`docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/`](phase1-khoi-tao-lap-ke-hoach/) | Project Charter, Business Case, Feasibility Study, Project Plan/WBS, Risk Register, RACI, Stakeholder Register, Scope & Budget |
| 2 — Phân tích yêu cầu | [`docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/`](phase2-phan-tich-yeu-cau/) | BRD, SRS, FR&NFR, Use Cases, RTM, Security Requirements (ISO 27001/NIST CSF/TCVN 11930/NĐ 13) |
| 3 — Thiết kế | [`docs/03-phu-luc-pm-sdlc/phase3-thiet-ke/`](phase3-thiet-ke/) + `docs/01-ky-thuat/design/` (HLD/LLD/SDD/RUNBOOK gốc) | Security Architecture, DFD, Database Design (N/A), UI/UX (N/A), Bill of Materials, Network/IP Plan/Zoning |
| 4 — Triển khai/Xây dựng | [`docs/03-phu-luc-pm-sdlc/phase4-trien-khai/`](phase4-trien-khai/) + `docs/01-ky-thuat/implementation.md`, `docs/01-ky-thuat/versions.md`, `docs/01-ky-thuat/interface/` (gốc) | Hardening Checklist, Coding Standard & Git Workflow, Change Request Form |
| 5 — Kiểm thử | [`docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/`](phase5-kiem-thu/) + `docs/01-ky-thuat/test-plan.md`, `docs/01-ky-thuat/scenarios/` (gốc) | Test Report, Defect Log, Security Test, Performance/Load Test, UAT Plan & Report |
| 6 — Nghiệm thu/Go-live | [`docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/`](phase6-nghiem-thu-golive/) | Go-live Checklist/Cutover, Rollback Plan, Acceptance Certificate, Training/Admin Guide, Handover Document |
| 7 — Vận hành/Bảo trì | [`docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/`](phase7-van-hanh-bao-tri/) + `docs/01-ky-thuat/design/RUNBOOK.md` (gốc) | Incident Response Playbook, Backup & Recovery/DR-BCP, Monitoring & Alerting, Patch/Change/Config Mgmt, SLA/OLA, Log Retention Policy, Audit & Vuln Mgmt |
| 8 — Kết thúc | [`docs/03-phu-luc-pm-sdlc/phase8-ket-thuc/`](phase8-ket-thuc/) | Project Closure Report, Lessons Learned, Decommission Plan, Data Disposal Certificate |
| Xuyên suốt | [`docs/03-phu-luc-pm-sdlc/xuyen-suot/`](xuyen-suot/) + `docs/01-ky-thuat/weekly-report.md` (gốc) | Security Policy, Asset Inventory, Risk Treatment Plan, Statement of Applicability (ISO 27001), Version Control & Document Control Log |

## Tài liệu kỹ thuật gốc (không thuộc đợt xây dựng lại này, vẫn là nguồn sự thật kỹ thuật)

`architecture.md`, `decisions.md`, `threat-model.md`, `risks-limitations.md`, `compliance-matrix.md`,
`test-plan.md`, `weekly-report.md`, `implementation.md`, `versions.md`, `glossary.md`, `CHANGES-vs-design.md`,
`vm-build-notes.md`, cùng `design/HLD.md`, `design/LLD.md`, `design/SDD.md`, `design/RUNBOOK.md`,
`network/policy-matrix.md`, `network/vmnet-config.md`, `interface/`, `scenarios/`, `runbooks/`, `spikes/`,
`snapshots/`. Các tài liệu phase ở trên **tham chiếu** tới các file này thay vì lặp lại nội dung.

Nguồn yêu cầu/thiết kế gốc (Spec-Kit): `specs/001-soc-infra-lab/{spec.md,plan.md,data-model.md,research.md,quickstart.md,tasks.md}`.
