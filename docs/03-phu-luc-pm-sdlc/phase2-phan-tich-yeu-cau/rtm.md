# Requirements Traceability Matrix (RTM)

> Hồi cứu 07/12/2026. Mức chi tiết FR-xx ↔ trạng thái đã có đầy đủ tại `docs/01-ky-thuat/compliance-matrix.md`
> BẢNG 1A/1B (70+ dòng, không chép lại). Tài liệu này cho **góc nhìn ở mức User Story**, dễ tra cứu từ
> nhu cầu nghiệp vụ (BRD) xuống thiết kế, rule, và bằng chứng kiểm thử.

| User Story | FR liên quan | Thiết kế (HLD/LLD) | Rule Wazuh | Kịch bản kiểm thử | Bằng chứng | Trạng thái |
|---|---|---|---|---|---|---|
| US1 — Web DMZ | FR-001–FR-011 | `docs/01-ky-thuat/design/HLD.md` §DMZ | 100101, 100103, 100110, 100119, 100120 | S1, S2, S4 | `docs/01-ky-thuat/test-plan.md` S1/S2/S4; `evidence/raw/s1-s2-crossfire-root-cause-20261206.txt` | ✅ |
| US2 — Phân vùng & firewall | FR-001–FR-005 | `docs/01-ky-thuat/design/HLD.md` §Firewall, `docs/01-ky-thuat/network/policy-matrix.md` | 100200, 100201, 100202–100206 | S5, S6 | `docs/01-ky-thuat/test-plan.md` S5/S6; `evidence/raw/s6-zonepairs-20261207.txt` | ✅ |
| US3 — AD | FR-012–FR-013 | `docs/01-ky-thuat/design/HLD.md` §Internal/AD | 100301, 100304, 100305 | S7, S8 | `docs/01-ky-thuat/test-plan.md` S7/S8; `evidence/raw/s8-privgroup-audit-20261207.txt` | ✅ |
| US4 — Interface SOAR/AI | FR-022–FR-025g | `docs/01-ky-thuat/interface/README.md`, `specs/001-soc-infra-lab/contracts/` | — (webhook/pull, không phải rule phát hiện) | Smoke 3/3 mọi kịch bản tới SOAR thật | `docs/01-ky-thuat/decisions.md` (28/11–01/12), `evidence/raw/final-regression-20261207.txt` | 🟡 (lõi đạt; đo định lượng DEFERRED; S8→SOAR webhook chưa kiểm chứng — R-INT-1) |
| US5 — Tái lập/khôi phục | FR-026, FR-029–FR-029b | `docs/01-ky-thuat/design/RUNBOOK.md`, `docs/01-ky-thuat/runbooks/` | — | — | Snapshot `20-demo-ready` | 🟡 (chưa đo thời gian khôi phục) |

## Liên kết ngược (test → requirement)

Mỗi kịch bản S1–S8 trong `docs/01-ky-thuat/scenarios/` đã ghi rõ FR/rule liên quan ở đầu file — RTM này chỉ tổng
hợp lại, không phải nguồn dữ liệu gốc.

## Khoảng trống truy vết còn lại

- US4, US5: chưa có bằng chứng định lượng đầy đủ (chỉ smoke test định tính) — xem
  `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` (R-INT-1 và các mục DEFERRED).

---
*Phase 2/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/security-requirements.md`.*
