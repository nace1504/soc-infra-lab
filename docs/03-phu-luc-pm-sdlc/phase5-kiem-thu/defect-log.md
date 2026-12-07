# Defect / Bug Log

**Vai trò tài liệu**: QA Lead. **Nguồn**: `docs/01-ky-thuat/design/LLD.md` §4.3–4.4 (chi tiết kỹ thuật), `docs/01-ky-thuat/decisions.md`
(ADR theo ngày), `docs/01-ky-thuat/interface/CHANGELOG.md`. Log này tổng hợp theo định dạng bug-tracker (ID, mức độ, trạng
thái) để tiện tra cứu; chi tiết kỹ thuật đầy đủ nằm ở các file nguồn, không chép lại.

| Bug ID | Phát hiện | Thành phần | Mô tả ngắn | Mức độ | Nguyên nhân gốc | Fix | Trạng thái |
|---|---|---|---|---|---|---|---|
| BUG-01 | 2026-12-05/06 (kiểm thử S2) | Rule 100103 | `<match>XSS</match>` khớp tự do → 25 false positive trên log không phải XSS thật | Trung bình (gây nhiễu alert, không phải bỏ sót) | Match string tự do trên `full_log`, không neo theo rule CRS cụ thể | Đổi `<match>id "941</match>` (neo theo nhóm rule CRS 941xxx XSS). FP 25→9→3 | ✅ Đã đóng 2026-12-06 |
| BUG-02 | 2026-12-07 (kiểm thử S8) | Rule 100304 | Regex nhóm đặc quyền không anchor → khớp nhầm chuỗi con trong ngữ cảnh khác | Trung bình | `Domain Admins\|Enterprise Admins\|Administrators\|Schema Admins` không có `^...$` | Anchor đầy đủ `^Domain Admins$\|^Enterprise Admins$\|^Administrators$\|^Schema Admins$` | ✅ Đã đóng 2026-12-07 |
| BUG-03 | 2026-12-01 (W-05, kiểm thử S7) | Webhook HMAC | Alert S7 100301 (`1796131264.1295105`) bị SOAR từ chối 401 `invalid webhook HMAC v2 signature` | Thấp (1 alert, có giao bù) | Bản đầu gửi chữ ký V2 sai định dạng (không phải hex trần) | Sửa sang hex trần | ✅ Đã đóng (xem `docs/01-ky-thuat/interface/CHANGELOG.md`) |
| BUG-04 (đã bác bỏ) | 2026-12-03 (drill D) | Rule 651/652 | Chẩn đoán ban đầu: "log_format sai (syslog thay vì json) làm mất alert AR" | — (chẩn đoán sai, không phải bug thật) | **Không có nguyên nhân** — bằng chứng alert 651/652 vẫn bắn đúng với `log_format=syslog` | Revert sửa đổi `configure.sh` section 1c (commit 08d06dc) | ⚠️ Đã bác bỏ 2026-12-04 — xem `docs/01-ky-thuat/decisions.md` để tránh lặp lại sai lầm chẩn đoán |
| BUG-05 | 2026-12-03 (drill D) | integratord / wazuh-manager | 4 alert AR (651/652 của diễn tập D) bị mất hoàn toàn — không có dòng nào trong `integrations.log` | **Cao** (mất alert, không có cảnh báo lỗi) | Hàng đợi integratord tồn đọng ~2 giờ (616 alert S2 dồn lại) bị cắt ngang bởi nhiều lần restart wazuh-manager trong lúc chẩn đoán BUG-04 | **Chưa sửa code** — chỉ ghi nhận quy trình: kiểm `integrations.log` trước khi restart manager | ⚠️ Mở — rủi ro vận hành còn tồn (R-OPS1/2, `risk-register.md`) |
| BUG-06 | 2026-12-02 | Đồng hồ fw01 | Host ngủ → VM tắt cứng → đồng hồ fw01 lệch −20,57h sau khi bật lại | Trung bình (ảnh hưởng đối chiếu timestamp alert) | OPNsense chỉ có NTP nguồn nội bộ (`127.127.1.0`), không tự sửa khi lệch lớn | Chỉnh tay qua SSH (`date -u -f %s`), không sửa `lab-up.ps1`/`lab-netcheck`, không đổi power setting host | ✅ Xử lý xong, có runbook `docs/01-ky-thuat/runbooks/morning.md`; **không phải bug code**, là sự cố vận hành ngoài kịch bản |

## Thống kê

- Tổng: 6 mục (5 bug thật + 1 chẩn đoán bị bác bỏ).
- Đã đóng hoàn toàn: 4 (BUG-01, 02, 03, 06).
- Còn mở (rủi ro vận hành chưa sửa code): 1 (BUG-05).
- Bác bỏ (ghi lại để học quy trình, không phải bug thật): 1 (BUG-04).
