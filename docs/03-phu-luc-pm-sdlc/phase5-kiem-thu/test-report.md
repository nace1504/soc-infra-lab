# Test Report (tổng hợp kết quả kiểm thử 7 kịch bản)

**Vai trò tài liệu**: Test Lead. **Nguồn**: `docs/01-ky-thuat/test-plan.md`, `docs/01-ky-thuat/scenarios/S{1,2,4,5,6,7,8}.md` §5
("Trạng thái kiểm thử thực tế"), `docs/01-ky-thuat/interface/CHANGELOG.md`. Đây là tài liệu **kết quả**, bổ sung cho
`test-plan.md` (kế hoạch) — không lặp lại bước test, chỉ tổng hợp pass/fail và bằng chứng.

## 1. Bảng tổng hợp theo kịch bản

| Kịch bản | Phát hiện (mock 3/3) | Phát hiện (SOAR thật, HTTP 2xx) | Active Response | Four-Eyes (duyệt người) |
|---|---|---|---|---|
| S1 (SQLi) | ✅ 2026-11-25, 3/3 (48 alert/lần) | ✅ 2026-11-28, HTTP 202, trễ ~4–10s | ⚠️ chỉ mức API, chưa diễn tập qua SOAR | ❌ TODO — không tìm thấy bằng chứng |
| S2 (XSS) | ✅ 2026-11-25, 3/3 (32 alert/lần) | ✅ 2026-11-28, HTTP 202 | ⚠️ chỉ mức API | ❌ TODO |
| S4 (brute force) | ✅ 2026-11-25, 3/3 (1 alert/lần) | ⚠️ diễn tập D 03/12: AR kích hoạt thật (651/652) nhưng **4 alert AR bị MẤT**, không tới SOAR (hàng đợi integratord tồn đọng + restart manager) | ⚠️ mức API OK, diễn tập thật thất bại khâu giao hàng | ❌ TODO (có đính chính: entry 04/12 KHÔNG phải bằng chứng Four-Eyes) |
| S5 (port scan) | ✅ 2026-11-25, 3/3 (1 alert/lần) | ✅ 2026-11-28, HTTP 202, trễ 29s | N/A (không có AR) | N/A |
| S6 (zoning violation) | ✅ 2026-11-25, 3/3 (24 alert/lần) | ✅ 2026-11-30, 24 alert → HTTP 202 (profile `web`) | N/A | N/A |
| S7 (SMB brute force) | ✅ ghi nhận 3/3 (không có file raw đối chiếu) | ✅ 2026-12-01, HTTP 202 (1 lần bị 401 HMAC sai định dạng, đã sửa, giao bù) | ⚠️ chỉ mức API (IP test, không phải IP tấn công thật qua SOAR) | ❌ TODO |
| S8 (privilege escalation AD) | ✅ ghi nhận 3/3 (không có file raw) | ❌ TODO — không tìm thấy bằng chứng gửi SOAR thật | N/A (không có AR) | N/A |

**Chú giải**: ✅ = có bằng chứng đầy đủ; ⚠️ = có bằng chứng một phần hoặc phát hiện vấn đề; ❌ = không có bằng
chứng (TODO thật, không suy diễn).

## 2. Tỷ lệ đạt theo tiêu chí

- **Phát hiện cơ bản (rule bắn đúng)**: 7/7 kịch bản ✅ — đây là tiêu chí lõi của đồ án phần hạ tầng.
- **Webhook tới SOAR thật thành công**: 6/7 (S8 thiếu bằng chứng).
- **Active Response diễn tập thật thành công end-to-end qua SOAR**: 0/3 kịch bản có AR (S1, S4, S7) — toàn bộ
  mới dừng ở mức API hoặc gặp sự cố giao hàng (S4 diễn tập D mất alert).
- **Four-Eyes (duyệt người trước khi AR hành động)**: 0/4 kịch bản liên quan có bằng chứng — đây là khoảng
  trống nhất quán, không phải lỗi riêng lẻ của 1 kịch bản (xem rủi ro R-AR1–R-AR5, `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`).

## 3. Lỗi phát hiện qua test → đã vá (tham chiếu `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/defect-log.md`)

- Rule 100103 (S2): FP do match tự do — vá 06/12/2026.
- Rule 100304 (S8): FP do regex không anchor — vá 07/12/2026.
- Webhook S7: lỗi định dạng HMAC V2 (401) — vá, giao bù.
- "Bug" log_format cho 651/652 (03/12): **chẩn đoán sai**, tự đính chính 04/12, đã revert — ghi nhận như bài
  học quy trình, không phải lỗi hệ thống thật.

## 4. Kết luận

Hệ thống đạt mục tiêu lõi (phát hiện 7/7 kịch bản, webhook tới SOAR phần lớn thành công). Khoảng trống rõ ràng
nhất là tầng **Active Response end-to-end + Four-Eyes** — chưa kịch bản nào có AR được diễn tập trọn vẹn từ
tấn công thật → SOAR nhận → SOAR ra lệnh → AR thực thi, có người duyệt. Đây là giới hạn đã biết, ghi nhận công
khai trong `docs/01-ky-thuat/risks-limitations.md`, không che giấu trong báo cáo.
