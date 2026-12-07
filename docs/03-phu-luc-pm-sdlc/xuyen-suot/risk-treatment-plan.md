# Risk Treatment Plan

**Vai trò tài liệu**: Risk Manager. Bổ sung góc nhìn "xử lý rủi ro theo chiến lược" (tránh/giảm thiểu/chuyển
giao/chấp nhận) cho `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` đã có — không lặp lại bảng rủi ro đầy đủ, chỉ phân loại chiến
lược xử lý.

## 1. Chiến lược xử lý theo từng rủi ro còn mở

| Risk ID | Mô tả ngắn | Chiến lược | Lý do chọn |
|---|---|---|---|
| R-WAF-1 | CRS mặc định, chưa kiểm fail-closed | **Chấp nhận** (DEFERRED) | Chi phí kiểm T056/T058/T059 vượt thời gian còn lại của đồ án; rủi ro thấp vì lab không có traffic thật |
| R-AR1–R-AR5 | Active Response/Four-Eyes chưa hoàn chỉnh | **Giảm thiểu một phần** (dừng ở mức API) + **Chấp nhận** phần còn lại | Four-Eyes cần phối hợp sâu với SOAR (ngoài phạm vi 1 người); ghi nhận công khai thay vì che giấu |
| R-NET-1 | ACL drift (chưa test tự động) | **Chấp nhận** | Quy mô 5 VM, ACL ít thay đổi — rủi ro thấp, chi phí tự động hoá không tương xứng |
| R-DC-1 | Windows Eval hết hạn 180 ngày | **Giảm thiểu** — lên lịch gia hạn/cài lại trước 2027-05-24 | Có hạn rõ ràng, dễ lên kế hoạch trước |
| R-INT-1 | Webhook→AR chưa xác minh end-to-end | **Chuyển giao một phần** sang nhóm SOAR xác minh phía họ + **Giảm thiểu** bằng kiểm tra TLS/SAN đã làm | Phụ thuộc cả 2 phía, không thể giải quyết đơn phương từ repo hạ tầng |
| R-OPS1/R-OPS2 (BUG-05 — mất alert khi restart) | **Giảm thiểu** bằng quy tắc vận hành (kiểm hàng đợi trước restart) | Chưa sửa code (cần thay đổi kiến trúc integratord — ngoài phạm vi repo, là thành phần Wazuh lõi) |

## 2. Rủi ro đã đóng hoàn toàn (đã xử lý bằng "loại bỏ")

- R-WAF-2 (100103 FP), R-WAF-3 (100304 FP) — **Loại bỏ** bằng vá rule, xác nhận hồi quy.
- R-TEST-1 (S6 zone-pair gap), R-TEST-2 (S7/S8 thiếu raw log) — **Loại bỏ**/đóng theo bằng chứng bổ sung.

## 3. Nguyên tắc ưu tiên xử lý

Thứ tự ưu tiên dựa trên: (1) rủi ro có hạn rõ ràng (R-DC-1) xử lý trước, (2) rủi ro ảnh hưởng tới tính toàn vẹn
dữ liệu (R-OPS1/2, mất alert) ưu tiên cao dù chưa sửa được ngay, (3) rủi ro chi phí xử lý cao/lợi ích thấp so
với quy mô đồ án (R-WAF-1, R-NET-1) chấp nhận có ghi chú rõ ràng thay vì đầu tư quá mức.

## 4. Theo dõi tiến độ

Risk Treatment Plan cần review định kỳ gắn deadline cụ thể (bài học từ Lessons Learned — rủi ro R-INT-1/R-WAF-1
được nêu sớm nhưng không có mốc theo dõi rõ ràng dẫn đến vẫn mở tới cuối dự án). Khuyến nghị: nếu duy trì lab
tiếp, gắn mỗi rủi ro còn mở với 1 ngày review cụ thể trong `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`.
