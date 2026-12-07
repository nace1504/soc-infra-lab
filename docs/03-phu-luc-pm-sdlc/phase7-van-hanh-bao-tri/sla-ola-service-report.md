# SLA / OLA & Service Report

**Vai trò tài liệu**: Service Manager. **Bối cảnh**: lab học thuật không có cam kết SLA/OLA chính thức với
khách hàng trả phí. Tài liệu này định nghĩa mức dịch vụ **nội bộ** (giữa phần hạ tầng và nhóm SOAR) ở mức tham
khảo, và báo cáo dịch vụ thực tế đo được.

## 1. OLA nội bộ (Operational Level Agreement) giữa hạ tầng ↔ SOAR

| Cam kết | Giá trị mục tiêu (không chính thức) | Thực tế đo được |
|---|---|---|
| Độ trễ alert → webhook SOAR (điều kiện hàng đợi rỗng) | Mong muốn <60s (theo tiêu chí V-25/V-31 gốc) | 4–29s cho các lần đo đơn lẻ ✅ |
| Độ trễ khi hàng đợi tồn đọng | Không cam kết | Tới ~60 phút khi 616 alert dồn trong 30 phút (`docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/performance-load-test.md`) |
| Tỷ lệ alert tới SOAR thành công | Không cam kết số % chính thức | 6/7 kịch bản có bằng chứng (S8 thiếu) |
| Uptime kênh Tailscale | Không cam kết | Gián đoạn 1 lần do host sleep (02/12), đã có runbook xử lý |

## 2. Không có SLA khách hàng bên ngoài

Hệ thống không phục vụ khách hàng/người dùng cuối thương mại trả phí — không có SLA uptime/response time cam
kết với bên thứ ba. Mục catalog "SLA/OLA" giữ trong bộ tài liệu Phase 7 cho đầy đủ khung chuẩn, áp dụng ở mức
thoả thuận ngầm giữa 2 thành viên dự án.

## 3. Báo cáo dịch vụ định kỳ (tổng hợp từ `docs/01-ky-thuat/weekly-report.md`)

Báo cáo tuần (`docs/01-ky-thuat/weekly-report.md`) đã đóng vai trò "service report" thực tế trong suốt dự án — ghi commit
history theo tuần. Tài liệu này không lặp lại, chỉ xác nhận nó thoả mãn mục catalog "Status Report" (xem
`docs/03-phu-luc-pm-sdlc/xuyen-suot/version-control-log.md` cho vai trò chính thức hoá).

## 4. Đánh giá

Mức dịch vụ thực tế đạt kỳ vọng ở điều kiện bình thường (độ trễ thấp khi hàng đợi rỗng) nhưng **suy giảm mạnh
dưới tải** (điểm nghẽn integratord tuần tự) — đây là giới hạn kiến trúc đã biết, không phải vi phạm SLA vì
không có SLA chính thức được cam kết trước.
