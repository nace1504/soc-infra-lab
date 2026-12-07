# Lessons Learned

**Vai trò tài liệu**: Project Manager / Retrospective Facilitator. Rút ra từ các sự kiện thật đã xảy ra trong
dự án (`docs/01-ky-thuat/decisions.md`, `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/defect-log.md`), không phải bài học lý thuyết chung chung.

## 1. Điều làm tốt (giữ lại cho dự án sau)

- **Ghi quyết định ngay khi xảy ra, kể cả quyết định sai** (BUG-04): chẩn đoán "log_format sai" bị đính chính
  công khai 1 ngày sau, giữ nguyên văn bản gốc kèm đính chính — giúp không lặp lại sai lầm chẩn đoán tương tự.
- **Luôn đo bằng chứng thật trước khi kết luận**: bài học rút ra trực tiếp từ BUG-04 — chẩn đoán ban đầu dựa
  trên suy luận từ tài liệu Wazuh, không kiểm tra alert thật trên hệ thống; lần sau nên luôn `wazuh-logtest`
  với dòng log nguyên văn trước khi kết luận nguyên nhân.
- **Phát hiện sớm ràng buộc tài nguyên thật** (RAM 13,7GB thay vì 16GB giả định) ngay ở giai đoạn đầu (26/11,
  2 ngày sau khi khởi tạo) và điều chỉnh phạm vi ngay, thay vì phát hiện muộn gây trễ tiến độ.
- **Quy ước rule ID/risk ID/task ID nhất quán** giúp truy vết xuyên suốt tài liệu dễ dàng khi xây dựng lại bộ
  tài liệu hồi cứu này.

## 2. Điều cần cải thiện (nếu làm lại hoặc dự án tiếp theo)

- **Thiếu cơ chế kiểm tra hàng đợi integratord trước khi restart** đã gây mất 4 alert AR thật trong diễn tập D
  (BUG-05) — nên có script kiểm tự động thay vì quy tắc thủ công "nhớ kiểm trước khi restart".
- **Không có file evidence raw cho S7/S8** (khác S1/S2/S4/S5/S6) — làm giảm khả năng đối chiếu độc lập khi viết
  báo cáo; nên thống nhất chuẩn lưu evidence ngay từ đầu cho mọi kịch bản, không chỉ một số.
- **Four-Eyes (duyệt người trước AR) chưa từng được thiết kế/diễn tập** dù được nêu trong ADR-63 — khoảng cách
  giữa "ghi trong quyết định kiến trúc" và "thực sự triển khai" nên được theo dõi bằng task riêng, không chỉ
  ghi trong ADR rồi để đó.
- **Giao tiếp liên nhóm (hạ tầng ↔ SOAR) qua `docs/01-ky-thuat/interface/README.md` là điểm tốt**, nhưng thiếu phiên bản
  hoá rõ ràng cho các lần đổi API (port 8443→443, path `/wazuh`→`/api/webhook/wazuh`) ở mức dễ nhận ra hơn (nên
  đánh version API rõ ràng, ví dụ `/api/v1/webhook/wazuh`, thay vì đổi path ngầm).

## 3. Rủi ro đã nhận diện sớm nhưng chưa xử lý xong

R-INT-1 (webhook→AR thật qua SOAR chưa xác minh), R-WAF-1 (fail-closed chưa kiểm đầy đủ) — cả hai được nêu
trong threat-model.md từ sớm nhưng vẫn mở tới cuối dự án; bài học: risk register cần review định kỳ gắn với
deadline cụ thể, không chỉ liệt kê một lần rồi không theo dõi tiến độ đóng.

## 4. Khuyến nghị cho giai đoạn bảo vệ đồ án

Trình bày thẳng thắn các giới hạn (AR chưa hoàn chỉnh, Four-Eyes chưa có) thay vì né tránh — bộ tài liệu này đã
được viết theo tinh thần đó và nên giữ nguyên cách tiếp cận khi thuyết trình trước hội đồng.
