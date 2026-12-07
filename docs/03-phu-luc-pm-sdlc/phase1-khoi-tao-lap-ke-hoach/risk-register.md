# Risk Register (Sổ rủi ro)

> Hồi cứu 07/12/2026. Nguồn: `docs/01-ky-thuat/risks-limitations.md` §5, `docs/01-ky-thuat/threat-model.md` (ID R-xxx gốc), và
> 2 lỗi rule phát hiện/vá trong phiên làm việc 06–07/12/2026. Mức **Khả năng/Tác động** đánh giá định
> tính (Thấp/Trung bình/Cao) theo góc nhìn hồi cứu — không phải đánh giá trước khi xảy ra.

| ID | Mô tả | Khả năng | Tác động | Trạng thái & biện pháp | Chủ sở hữu |
|---|---|---|---|---|---|
| R-AR1 | RBAC Wazuh không khoá được theo tên lệnh Active Response (AR) | Trung bình | Cao (AR có thể chạy lệnh ngoài dự kiến) | **Mở** — khuyến nghị giám sát rule 657/651/652/100151/100152 để phát hiện lệnh AR bất thường | Hữu |
| R-AR2 | Four-Eyes approval do phía SOAR enforce; hạ tầng không tự kiểm chứng được một lệnh AR đã qua duyệt | Thấp | Trung bình | **Mở, ngoài phạm vi repo này** — thuộc trách nhiệm repo SOAR (Quang) | Quang (SOAR) |
| R-AR3 | Hàng đợi `soar_ingest_queue`/`integratord` nghẽn khi có bão cảnh báo; có thể mất alert khi restart manager | Trung bình | Cao (cấp độ ứng phó 8 chưa đạt) | **Mở** — nguyên nhân gốc đã xác định (§3.3 báo cáo), chưa vá code; chế độ phản hồi bất đồng bộ (03/12) giảm một phần | Hữu/Quang |
| R-AR4 | Active Response chặn nhầm cả dải IP → tự cô lập tài sản | Thấp | Cao | **Mở** — danh sách "không chặn" (allowlist) thuộc phía SOAR, không có trong repo hạ tầng | Quang (SOAR) |
| R-AR5 | Nghi vấn trùng lặp alert do timeout (10s) + retry | Thấp | Trung bình | **Giảm thiểu, chưa tự kiểm chứng trực tiếp** — theo tài liệu công khai phía SOAR có idempotent dedup HMAC v2; lab hạ tầng chưa tự đo | Hữu |
| R-OPS1 | Lệch giờ `fw01` sau khi host ngủ (Modern Standby); từng lệch tới −20,57 giờ | Cao (đã xảy ra nhiều lần) | Trung bình (log sai thời điểm) | **Giảm thiểu một phần** — chỉ resync tự động khi chạy `lab-up`; chưa có NTP đầy đủ mọi VM | Hữu |
| R-OPS2 | Bài học quy trình: từng áp fix log_format dựa trên chẩn đoán sai, phải đính chính | Đã xảy ra | Thấp (mất thời gian) | **Đóng** — bài học đã ghi nhận, không lặp lại | Hữu |
| R-DC-1 | User test `soc_bd*` có thể sót trong nhóm Domain Admins nếu quên bước dọn thủ công sau kịch bản S8 | Trung bình | Trung bình (an toàn môi trường lab) | **Mở** — cần checklist dọn dẹp sau mỗi lần chạy S8 | Hữu |
| R-NET-1 | ACL tailnet quản lý thủ công, chưa tự áp + tự kiểm/drift | Trung bình | Trung bình | **Mở** — DEFERRED (T006, T078–T080) | Hữu |
| R-WAF-1 | WAF dùng CRS 3.3.2 mặc định, chưa tinh chỉnh, chưa kiểm fail-closed/detect-only | Trung bình | Trung bình | **Mở** — DEFERRED (T056/T058/T059) | Hữu |
| R-WAF-2 | False positive rule 100103 (XSS) khi chạy thuần kịch bản SQLi (S1) — 34/37 alert sai, có thể kích hoạt AR sai (100103 ∈ SOAR_EDR_RULE_IDS) | Đã xảy ra | Cao (trước vá) | **✅ Đã đóng** (vá 06/12/2026) — đổi match theo mã luật CRS (`id "941`); hồi quy: S1 100103 37→3 (đúng số XSS thật), S2 không đổi (20/20) | Hữu |
| R-WAF-3 | False positive rule 100304 (thêm thành viên nhóm đặc quyền) do regex không anchor — khớp nhầm "Hyper-V Administrators", "Backup Administrators" | Đã xảy ra | Trung bình (nhiễu SIEM, không ảnh hưởng AR vì 100304 ∉ SOAR_EDR_RULE_IDS) | **✅ Đã đóng** (vá 07/12/2026) — anchor `^...$` từng tên nhóm; hồi quy 4 case PASS | Hữu |
| R-TEST-1 | S6 chưa phủ hết ma trận zone-pair (chỉ quan sát 100202/100203, chưa thử 100204–100206) | Đã xảy ra (trước 07/12) | Trung bình | **✅ Đã đóng** (07/12/2026) — kiểm thử bằng traffic thật qua đúng zone nguồn (web01, dc01); cả 3 rule PASS | Hữu |
| R-TEST-2 | S7/S8 smoke test chỉ ghi trong tài liệu, thiếu log thô để đối chiếu | Đã xảy ra (trước 07/12) | Thấp | **✅ Đã đóng** (07/12/2026) — bổ sung `evidence/raw/s8-privgroup-audit-20261207.txt`, `evidence/raw/final-regression-20261207.txt` | Hữu |
| R-INT-1 | Luồng cảnh báo S8 → SOAR qua webhook thật chưa được kiểm chứng (chỉ xác nhận ở tầng rule Wazuh) | Chưa xảy ra sự cố, nhưng chưa kiểm | Trung bình | **Mở** | Hữu/Quang |

## Ghi chú

- Toàn bộ rủi ro thuộc tầng kỹ thuật chi tiết (nguyên nhân, bằng chứng đầy đủ) được mô tả tại
  `docs/01-ky-thuat/threat-model.md` (cùng ID) và `docs/01-ky-thuat/risks-limitations.md` §5.
- Rủi ro ở mức dự án (tiến độ, tài nguyên, phạm vi) được mô tả tại `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md` §5 và
  `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/feasibility-study.md`.
- 4 rủi ro đã đóng trong phiên 06–07/12/2026 (R-WAF-2, R-WAF-3, R-TEST-1, R-TEST-2) đều có bằng chứng
  hồi quy bằng traffic thật trong `evidence/raw/`.

---
*Phase 1/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/raci-matrix.md`.*
