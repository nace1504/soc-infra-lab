# Performance / Load Test

**Vai trò tài liệu**: Performance Tester. **Nguồn**: `docs/01-ky-thuat/decisions.md` (entry 2026-12-04, đo thật từ
`integrations.log`), `docs/01-ky-thuat/scenarios/S2.md`, `docs/01-ky-thuat/test-plan.md`. Lab không có kế hoạch load-test chính thức
từ đầu (không nằm trong `spec.md` Success Criteria) — dữ liệu hiệu năng dưới đây là **đo được như tác dụng phụ**
của một đợt tấn công thật (S2 sinh lượng alert lớn), không phải load test có chủ đích thiết kế trước.

## 1. Số liệu đo được (đợt tấn công 03/12/2026, 17:00–17:30Z)

| Chỉ số | Giá trị | Nguồn |
|---|---|---|
| Số alert vượt ngưỡng webhook (level ≥10) trong 30 phút | **616 alert** | `docs/01-ky-thuat/decisions.md` 2026-12-04 |
| Thời gian gửi webhook mỗi alert | ~12,5 s (lần 1 **luôn** timeout ~10s, retry 2s → lần 2 HTTP 200 trong 50–800ms) | như trên |
| Độ trễ tích luỹ hàng đợi | ~60 phút (tại 18:04:59Z mới gửi alert sinh lúc 17:18:33Z) | như trên |
| Thông lượng xử lý thực tế của integratord | Tuần tự (1 alert/lần, không song song) → ~2 giờ để xử lý hết 616 alert | như trên |

## 2. Độ trễ phát hiện→SOAR (các lần đo riêng lẻ, điều kiện hàng đợi rỗng)

| Kịch bản | Trễ tấn công → HTTP 2xx |
|---|---|
| S1 | ~4–10 s |
| S5 | ~29 s |
| S2/S6/S7 | không đo trễ chi tiết riêng, nhưng cùng ngày 28/11 xác nhận HTTP 200 (không còn 500 liên tục) |

## 3. Phát hiện quan trọng từ số liệu

- **integratord là điểm nghẽn thông lượng**: xử lý tuần tự, không có hàng đợi song song/batch — khi lượng
  alert tăng đột biến (616 alert/30 phút, tương đương ~20 alert/phút), độ trễ tích luỹ tăng tuyến tính và có
  thể đạt hàng chục phút đến hàng giờ.
- **Lần gửi đầu tiên luôn timeout ~10s** trước khi retry thành công — nghi vấn xử lý đồng bộ phía SOAR > 10s
  hoặc khử trùng lặp dựa trên `X-SOC-Alert-Id` (chưa xác minh từ phía lab, ghi trong `docs/01-ky-thuat/decisions.md`).
- **Rủi ro mất dữ liệu khi quá tải**: nếu `wazuh-manager` restart trong lúc hàng đợi tồn đọng, alert chưa gửi
  bị mất hoàn toàn, không có cơ chế retry/persist-to-disk (xem BUG-05, `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/defect-log.md`).

## 4. Giới hạn / không áp dụng

- Không có load test có chủ đích (ví dụ dùng `hey`/`locust`/`ab` để sinh traffic kiểm soát số lượng request cố
  định) — số liệu trên đến từ 1 đợt tấn công S2 thật, không lặp lại nhiều lần để lấy trung bình thống kê.
- Không đo hiệu năng Wazuh Indexer (OpenSearch) dưới tải truy vấn dashboard đồng thời — ngoài phạm vi đồ án.
- Không có ngưỡng SLA hiệu năng chính thức được định nghĩa trước trong `spec.md`/NFR — số liệu ở đây mang tính
  mô tả ("đo được gì"), không phải "đạt/không đạt" so với mục tiêu đã cam kết.
