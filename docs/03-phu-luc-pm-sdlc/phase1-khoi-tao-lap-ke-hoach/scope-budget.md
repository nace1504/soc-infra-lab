# Phạm vi và ngân sách (Scope Statement, Budget/Cost Estimate)

> Hồi cứu 07/12/2026.

## 1. Scope Statement

### Sản phẩm bàn giao (deliverables) — đã hoàn thành

1. Lab mạng 4 vùng trên VMware Workstation (firewall OPNsense phân vùng, DMZ/Internal/SOC/WAN-sim).
2. Máy chủ web (DVWA) có WAF (Apache `mod_security2` + CRS 3.3.2) trong DMZ.
3. Active Directory (Windows Server 2022 evaluation) trong Internal.
4. Hệ thống Wazuh all-in-one (thu log, rule tuỳ biến, dashboard) trong SOC/Mgmt.
5. 7 kịch bản tấn công kiểm thử (S1, S2, S4–S8) với bằng chứng log thật trong `evidence/raw/`.
6. Kênh tích hợp Tailscale (push webhook + pull Indexer read-only) cho nhóm SOAR/AI.
7. Tài liệu interface công bố (`docs/01-ky-thuat/interface/`).
8. Bộ tài liệu dự án đầy đủ 8 phase (tài liệu này thuộc bộ đó).

### Ngoài phạm vi (xem chi tiết `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md` §4)

- SOAR, AI agent, máy/endpoint của nhóm SOAR (repo khác).
- Kịch bản S3 (command injection) — loại bỏ 26/11/2026.
- Đo lường định lượng đầy đủ các tiêu chí SC-002…SC-013 (phần lớn DEFERRED, chỉ smoke test định tính).
- Kết nối lab ra mạng thật ngoài kênh tích hợp có kiểm soát.

### Tiêu chí chấp nhận (acceptance criteria) — tóm tắt

Hệ thống được coi là đạt khi: cả 7 kịch bản trong phạm vi sinh alert đúng, không rule nào bắn lẫn kịch
bản khác (hồi quy xác nhận 07/12/2026), và kênh tích hợp gửi được alert tới SOAR thật qua webhook có chữ
ký hợp lệ. Chi tiết: `docs/01-ky-thuat/test-plan.md`.

## 2. Ngân sách / Ước tính chi phí

| Hạng mục | Loại chi phí | Ước tính | Ghi chú |
|---|---|---|---|
| VMware Workstation | Phần mềm | 0 | Giấy phép sẵn có |
| Windows Server 2022 | Phần mềm | 0 | Bản evaluation (180 ngày), đủ cho thời gian đồ án; cần rearm trước 24/05/2027 nếu kéo dài |
| OPNsense, Wazuh, DVWA, Kali Linux | Phần mềm | 0 | Mã nguồn mở/miễn phí |
| Tailscale | Dịch vụ | 0 | Gói Personal Free (1/6 seat, 0/50 tagged resource dùng — xem `docs/01-ky-thuat/spikes/SP4-tailnet.md`) |
| Máy host (CPU/RAM/ổ cứng) | Phần cứng | 0 (chi phí chìm) | Máy cá nhân sẵn có, 13,7 GB RAM khả dụng thực tế |
| Nhân lực | Thời gian | ~12 ngày có commit thật (24/11–05/12/2026), 118 commit + ~15 commit bổ sung 06–07/12 | Một người làm phần hạ tầng; xem `docs/01-ky-thuat/weekly-report.md` |
| **Tổng chi phí bằng tiền** | | **0 VNĐ** | Toàn bộ công cụ miễn phí/evaluation/sẵn có |

### Ràng buộc ngân sách thời gian

Ràng buộc thực sự của dự án là **thời gian**, không phải tiền: thời hạn đồ án là lý do trực tiếp của mọi
quyết định cắt giảm phạm vi (xem `docs/01-ky-thuat/decisions.md` 2026-11-26, `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`).

---
*Phase 1/8 hoàn tất. Tiếp theo: Phase 2 — `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/`.*
