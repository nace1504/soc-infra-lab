# Kết luận & Hướng phát triển

> Tài liệu này gộp nội dung từ 3 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/07-ket-luan/ket-luan-huong-phat-trien.md -->

# Lessons Learned

**Vai trò tài liệu**: Project Manager / Retrospective Facilitator. Rút ra từ các sự kiện thật đã xảy ra trong
dự án (`docs/phu-luc/nhat-ky-quyet-dinh.md`, `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`), không phải bài học lý thuyết chung chung.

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
- **Giao tiếp liên nhóm (hạ tầng ↔ SOAR) qua `docs/phu-luc/interface-tich-hop-soar.md` là điểm tốt**, nhưng thiếu phiên bản
  hoá rõ ràng cho các lần đổi API (port 8443→443, path `/wazuh`→`/api/webhook/wazuh`) ở mức dễ nhận ra hơn (nên
  đánh version API rõ ràng, ví dụ `/api/v1/webhook/wazuh`, thay vì đổi path ngầm).

## 3. Rủi ro đã nhận diện sớm nhưng chưa xử lý xong

R-INT-1 (webhook→AR thật qua SOAR chưa xác minh), R-WAF-1 (fail-closed chưa kiểm đầy đủ) — cả hai được nêu
trong threat-model.md từ sớm nhưng vẫn mở tới cuối dự án; bài học: risk register cần review định kỳ gắn với
deadline cụ thể, không chỉ liệt kê một lần rồi không theo dõi tiến độ đóng.

## 4. Khuyến nghị cho giai đoạn bảo vệ đồ án

Trình bày thẳng thắn các giới hạn (AR chưa hoàn chỉnh, Four-Eyes chưa có) thay vì né tránh — bộ tài liệu này đã
được viết theo tinh thần đó và nên giữ nguyên cách tiếp cận khi thuyết trình trước hội đồng.


---

<!-- Nguồn gốc: docs/07-ket-luan/ket-luan-huong-phat-trien.md -->

# Project Closure Report

**Vai trò tài liệu**: Project Manager. Báo cáo kết thúc phần hạ tầng (`soc-infra-lab`) của đồ án tốt nghiệp,
tại thời điểm hoàn tất bộ tài liệu hoá toàn diện (2026-12-07). "Kết thúc" ở đây là kết thúc giai đoạn xây dựng
và tài liệu hoá — không nhất thiết là ngừng sử dụng lab hoàn toàn (xem `docs/07-ket-luan/ket-luan-huong-phat-trien.md`).

## 1. Tóm tắt dự án

- **Mục tiêu** (`docs/01-tong-quan/gioi-thieu-muc-tieu-pham-vi.md`): xây dựng hạ tầng SOC mô phỏng (4 vùng mạng, WAF, AD, SIEM) tích
  hợp với SOAR của nhóm khác, chứng minh năng lực phát hiện 7 kịch bản tấn công.
- **Thời gian**: 24/11/2026 (khởi tạo repo) → 07/12/2026 (hoàn tất tài liệu hoá) — theo `docs/phu-luc/phien-ban-va-tien-do.md`.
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

Xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` và `docs/07-ket-luan/ket-luan-huong-phat-trien.md` mục khuyến nghị.


---

<!-- Nguồn gốc: docs/07-ket-luan/ket-luan-huong-phat-trien.md -->

# Decommission Plan

**Vai trò tài liệu**: Infra Operations. Kế hoạch gỡ bỏ lab **khi không còn cần dùng** (ví dụ sau khi bảo vệ đồ
án xong và không có kế hoạch duy trì tiếp). Tại thời điểm viết tài liệu này, lab **chưa bị decommission** — đây
là kế hoạch chuẩn bị trước, không phải đã thực hiện.

## 1. Điều kiện kích hoạt decommission

- Đã hoàn tất bảo vệ đồ án và không có kế hoạch dùng lab cho mục đích khác (nghiên cứu tiếp, demo cho nhà
  tuyển dụng, v.v.).
- Cần giải phóng tài nguyên host (RAM/disk) cho việc khác.

## 2. Trình tự decommission đề xuất

1. **Xuất lưu trữ cuối cùng** (nếu muốn giữ làm hồ sơ):
   - Export cấu hình VMnet (`Export…` trong Virtual Network Editor) — đã có sẵn quy trình ở `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`.
   - Chụp snapshot cuối cùng mỗi VM (tắt, không RAM) — theo thói quen đã làm suốt dự án.
   - Đảm bảo repo git đã push đầy đủ lên GitHub (bao gồm bộ tài liệu này).
2. **Vô hiệu hoá kênh ra ngoài trước khi xoá**:
   - Rút khỏi mạng Tailscale (gỡ thiết bị `wazuh01` khỏi tailnet qua admin console) — tránh để lại thiết bị
     "ma" trong ACL của nhóm SOAR.
   - Xác nhận không còn traffic egress nào từ các VM trước khi xoá (chạy `egress-check.sh` lần cuối).
3. **Xoá dữ liệu nhạy cảm trước khi xoá VM** (xem `docs/03-phu-luc-pm-sdlc/phase8-ket-thuc/data-disposal-certificate.md` cho chi tiết và
   xác nhận):
   - Mật khẩu AD, API key SOAR (`SOAR_API_PASSWORD`), CA key riêng (nếu lưu trên VM).
4. **Xoá VM**: xoá file `.vmx`/đĩa ảo trên host sau khi đã xác nhận bước 1–3 hoàn tất.
5. **Giải phóng VMnet**: gỡ cấu hình VMnet2–5 trong Virtual Network Editor nếu không còn VM nào dùng.

## 3. Tài sản KHÔNG xoá (giữ lại vĩnh viễn)

- Repo git (`soc-infra-lab`) — là sản phẩm bàn giao chính của đồ án, không xoá.
- Evidence (`evidence/`) trong git — bằng chứng kiểm thử, giữ cho mục đích học thuật/tham khảo.
- Bộ tài liệu (`docs/`) — toàn bộ tài liệu hoá, giữ nguyên.

## 4. Trạng thái hiện tại

**Chưa thực hiện decommission** — lab vẫn đang hoạt động và có thể cần dùng tiếp cho buổi bảo vệ đồ án. Tài
liệu này chỉ chuẩn bị sẵn quy trình cho khi cần.
