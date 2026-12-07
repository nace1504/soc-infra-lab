# Project Plan, WBS, Gantt (hồi cứu)

> Viết 07/12/2026 dựa trên WBS thật trong `specs/001-soc-infra-lab/tasks.md` (Phase 0–9) và lịch sử
> commit thật trong `docs/01-ky-thuat/weekly-report.md`. Đây là kế hoạch **tái dựng sau khi đã thực hiện**, không
> phải kế hoạch dự báo trước — ngày tháng là ngày thực tế đã xảy ra.

## 1. WBS (Work Breakdown Structure)

Cấu trúc công việc gốc theo User Story (P1/P2/P3) trong `specs/001-soc-infra-lab/tasks.md`:

| Phase | Nội dung | Ưu tiên | Trạng thái |
|---|---|---|---|
| Phase 0 | Spike: SP1–SP6 (cgroup egress, DNS, VMware NAT, Tailscale ACL, `vmrun`, agent OPNsense dự phòng) | — | ✅ Xong (SP5 không đạt, có phương án thay thế) |
| Phase 1 | Egress của `wazuh01` (chặn `lab-up.ps1`) | — | ✅ Xong |
| Phase 2 | Setup khung repo và các VM còn lại | — | ✅ Xong |
| Phase 3 | Foundational: `fw01`, `wazuh01` all-in-one, thu log nền | — | ✅ Xong |
| Phase 4 | US1 — Phát hiện tấn công web vào DMZ 🎯 MVP | P1 | ✅ Xong (S1, S2) |
| Phase 5 | US2 — Phân vùng mạng và giám sát firewall | P1 | ✅ Xong (S5, S6, bổ sung 100204–206 ngày 07/12) |
| Phase 6 | US3 — Giám sát xác thực Active Directory | P2 | ✅ Xong (S7, S8) |
| Phase 7 | US4 — Interface cho nhóm SOAR/AI (ACL, webhook, mock receiver, kiểm chứng đầu-cuối) | P2 | ✅ Xong (tích hợp SOAR thật 28/11–01/12) |
| Phase 8 | US5 — Tái lập và khôi phục lab | P3 | ⏳ DEFERRED một phần (đo thời gian khôi phục <30 phút chưa làm) |
| Phase 9 | Polish & Cross-Cutting | — | ⏳ Một phần (xem Risk Register cho mục còn mở) |

Chi tiết từng task (T0xx) trong mỗi phase: `specs/001-soc-infra-lab/tasks.md`.

## 2. Gantt thực tế (theo tuần báo cáo, 2 ngày/giai đoạn)

```mermaid
gantt
    dateFormat  YYYY-MM-DD
    title Tiến độ thực tế soc-infra-lab (24/11–07/12/2026)
    section Spike & nền tảng
    Phase 0-3 (spike, egress, setup, foundational) :done, p0, 2026-11-24, 2d
    section MVP web
    Phase 4 US1 (S1 SQLi, S2 XSS)                 :done, p4, 2026-11-25, 2d
    section Mạng & AD
    Phase 5 US2 (S5, S6) / Phase 6 US3 (S7, S8)    :done, p56, 2026-11-26, 2d
    section Tích hợp SOAR
    Phase 7 US4 (webhook, HMAC, mock → SOAR thật)  :done, p7, 2026-11-28, 4d
    section Vá lỗi & hồi quy
    Phát hiện + vá 100103 (S1 cross-fire)          :done, fix1, 2026-12-06, 1d
    Audit + vá 100304 (S8) + hồi quy 7/7           :done, fix2, 2026-12-07, 1d
    Bổ sung kiểm thử 100204-206                    :done, fix3, 2026-12-07, 1d
    section Tài liệu
    Viết lại bộ tài liệu 8 phase (file này)        :active, docset, 2026-12-07, 1d
```

Bảng số liệu theo tuần (nguồn: `docs/01-ky-thuat/weekly-report.md`):

| Giai đoạn | Khoảng ngày | Số commit | Nội dung chính |
|---|---|---|---|
| Tuần 1 | 24–25/11 | 37 | Spike, dựng VM, firewall, egress wazuh01 |
| Tuần 2 | 26–27/11 | 54 | OPNsense policy đầy đủ, Wazuh cài đặt, WAF/DVWA, rule đầu tiên, snapshot demo-ready |
| Tuần 3 | 28–29/11 | 9 | Tích hợp SOAR thật, phát hiện cross-fire S1 |
| Tuần 4 | 30/11–01/12 | 8 | Chữ ký HMAC v2, retry, AD scenarios |
| Tuần 5 | 02–03/12 | 1 | (thấp điểm, chuyển sang viết báo cáo) |
| Tuần 6 | 04–05/12 | 9 | Dọn dẹp repo, sanitize, chuẩn bị nộp |
| *(ngoài bảng gốc)* | 06–07/12 | ~15 | Vá 100103, audit+vá 100304, hồi quy 7/7, bổ sung 100204–206, viết lại bộ tài liệu |

## 3. Độ lệch so với kế hoạch gốc

- Kế hoạch gốc giả định đủ RAM chạy nhiều VM song song; thực tế phải chia profile `web`/`ad`, làm chậm
  tiến độ kiểm thử xen kẽ web/AD.
- Phase 8 (US5 — tái lập lab) không hoàn thành đúng tiêu chí đo lường (SC-008: khôi phục <30 phút) do
  ưu tiên thời gian cho US1–US4 (các kịch bản tấn công chính) trước hạn nộp.
  Xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` cho các mục DEFERRED còn mở.

---
*Phase 1/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`.*
