# Business Case / Đề xuất dự án — Hạ tầng SOC mô phỏng doanh nghiệp

> Tài liệu hồi cứu (as-built), viết ngày 07/12/2026. Trong bối cảnh đồ án tốt nghiệp, "business case"
> được hiểu là lý do học thuật/kỹ thuật để đầu tư công sức xây lab, không phải phân tích tài chính
> doanh nghiệp.

## 1. Vấn đề cần giải quyết

Đồ án SOC của nhóm (2 người) cần một môi trường để:

1. Chứng minh năng lực xây dựng hạ tầng SOC (phân vùng mạng, thu log, sinh alert) theo đúng chuẩn
   kỹ thuật (zero trust theo vùng, least privilege, logging đầy đủ).
2. Cung cấp dữ liệu alert thật (không phải dataset tĩnh) cho hợp phần SOAR/AI của đồ án đánh giá khả
   năng phân loại, truy xuất ngữ nghĩa và ứng phó.

Không có hệ thống thật nào trong trường hoặc công ty cho phép tấn công thử nghiệm tự do; do đó cần
dựng lab riêng, cô lập hoàn toàn khỏi mạng thật.

## 2. Phương án đã cân nhắc

| Phương án | Ưu điểm | Nhược điểm | Quyết định |
|---|---|---|---|
| Thuê cloud lab (ví dụ TryHackMe/range thương mại) | Nhanh, có sẵn kịch bản | Không tuỳ biến được kiến trúc, chi phí, không chứng minh được năng lực tự xây hạ tầng | Không chọn |
| Dataset log tĩnh (public SOC dataset) | Không cần hạ tầng | Không có traffic thật, không kiểm chứng được rule tự viết, nhóm SOAR/AI không có dữ liệu tươi để test real-time | Không chọn |
| **Tự dựng lab trên VMware Workstation (đã chọn)** | Toàn quyền kiểm soát kiến trúc, log thật, chi phí bằng 0 (phần mềm miễn phí/evaluation), chứng minh năng lực hạ tầng | Giới hạn bởi tài nguyên host (RAM), phải tự vận hành/khôi phục lab | **Đã chọn** — phù hợp với mục tiêu đồ án và tài nguyên sẵn có (máy cá nhân) |

## 3. Lợi ích kỳ vọng

- Có một hệ thống SOC đầu-cuối thật (không mô phỏng bằng dữ liệu giả) để đánh giá cả hai hợp phần đồ án.
- Rule Wazuh tự viết được kiểm chứng bằng tấn công thật, không chỉ bằng tài liệu lý thuyết.
- Phát hiện được các lớp lỗi thiết kế rule chỉ xuất hiện khi có traffic thật đi qua nhiều tầng
  (ví dụ cross-fire giữa 100103 và 980130 — chỉ lộ ra khi đối chiếu log SOAR nhận được, không thấy qua
  smoke test đơn giản).

## 4. Chi phí thực tế

| Hạng mục | Chi phí |
|---|---|
| Phần mềm (VMware Workstation, Wazuh, OPNsense, DVWA, Windows Server evaluation) | 0 (giấy phép sẵn có/miễn phí/dùng thử — xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/bill-of-materials.md`) |
| Phần cứng | Máy cá nhân sẵn có (16 GB RAM danh nghĩa, 13,7 GB khả dụng thực tế) |
| Thời gian | Toàn bộ thời gian đồ án (24/11/2026 → hạn nộp), theo tiến độ trong `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-plan.md` |
| Dịch vụ ngoài | Gói Tailscale miễn phí (kênh tích hợp SOAR/AI) |

## 5. Rủi ro nếu không làm / không chọn phương án này

- Nếu dùng dataset tĩnh: hợp phần SOAR/AI không có cách nào kiểm chứng end-to-end với hệ thống phát
  hiện thật, làm giảm giá trị đồ án.
- Nếu không giới hạn phạm vi theo tài nguyên host thực tế (xem mục RAM 13,7 GB trong Project Charter):
  rủi ro treo máy, không demo được đúng hạn — đã xử lý bằng quyết định "1 profile/lúc" (26/11/2026).

## 6. Kết luận

Phương án tự dựng lab trên VMware được chấp thuận ngầm định bởi việc toàn bộ hạ tầng đã được triển khai
và chạy thành công 7/7 kịch bản tính đến 07/12/2026 (xem `docs/01-ky-thuat/test-plan.md`, `evidence/raw/`).

---
*Phase 1/8 — xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md` cho mục tiêu/phạm vi chi tiết.*
