# Project Closure Report

**Vai trò tài liệu**: Project Manager. Báo cáo kết thúc phần hạ tầng (`soc-infra-lab`) của đồ án tốt nghiệp,
tại thời điểm hoàn tất bộ tài liệu hoá toàn diện (2026-12-07). "Kết thúc" ở đây là kết thúc giai đoạn xây dựng
và tài liệu hoá — không nhất thiết là ngừng sử dụng lab hoàn toàn (xem `docs/03-phu-luc-pm-sdlc/phase8-ket-thuc/decommission-plan.md`).

## 1. Tóm tắt dự án

- **Mục tiêu** (`docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md`): xây dựng hạ tầng SOC mô phỏng (4 vùng mạng, WAF, AD, SIEM) tích
  hợp với SOAR của nhóm khác, chứng minh năng lực phát hiện 7 kịch bản tấn công.
- **Thời gian**: 24/11/2026 (khởi tạo repo) → 07/12/2026 (hoàn tất tài liệu hoá) — theo `docs/01-ky-thuat/weekly-report.md`.
- **Kết quả đạt được**: 7/7 kịch bản phát hiện đúng, webhook SOAR hoạt động 6/7, bộ tài liệu đầy đủ 8-phase.

## 2. Đối chiếu mục tiêu ban đầu vs kết quả thật

| Mục tiêu ban đầu | Kết quả |
|---|---|
| 8 kịch bản tấn công (bao gồm S3) | 7 kịch bản — S3 bị loại khỏi phạm vi sau khi đo RAM thực tế (13,7GB, không phải 16GB giả định) |
| RAM 16GB giả định, chạy đồng thời nhiều VM | RAM thực tế 13,7GB → chạy 1 profile/lúc |
| Active Response tự động hoàn chỉnh + Four-Eyes | Chỉ đạt mức API, chưa có kịch bản nào hoàn thành end-to-end qua SOAR có duyệt người |

Đây là các thay đổi phạm vi **đã được ghi nhận minh bạch ngay khi xảy ra** (`spec.md` đánh dấu "Thay đổi"/"DEFERRED"),
không phải phát hiện muộn khi đóng dự án.

## 3. Bàn giao

Xem `docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/handover-document.md` — không lặp lại ở đây.

## 4. Đánh giá tổng thể

Phần hạ tầng đạt mục tiêu lõi của đồ án (chứng minh năng lực kỹ thuật, tài liệu hoá minh bạch cả thành công lẫn
giới hạn). Điểm mạnh nổi bật nhất không phải là "không có bug" mà là **quy trình ghi nhận và tự sửa sai minh
bạch** (ví dụ BUG-04 — chẩn đoán sai được chính nhóm phát hiện và đính chính công khai 1 ngày sau, thay vì che
giấu hoặc chỉ giữ kết luận cuối).

## 5. Việc chưa hoàn thành, chuyển sang giai đoạn tiếp theo (nếu có)

Xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` và `docs/03-phu-luc-pm-sdlc/phase8-ket-thuc/lessons-learned.md` mục khuyến nghị.
