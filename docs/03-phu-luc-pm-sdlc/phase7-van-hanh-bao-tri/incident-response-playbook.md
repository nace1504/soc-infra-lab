# Incident Response Plan & Playbook

**Vai trò tài liệu**: Incident Response Lead. **Phạm vi**: 2 loại sự cố — (A) sự cố **mô phỏng** mà hệ thống
được thiết kế để phát hiện (S1–S8, không phải incident thật cần ứng phó) và (B) sự cố **vận hành ngoài kịch
bản** đã thực sự xảy ra trong quá trình xây dựng lab. Tài liệu này tập trung vào (B) vì (A) đã có đầy đủ ở
`docs/01-ky-thuat/scenarios/` (đó là test case, không phải incident response thật).

## 1. Phân loại sự cố (observed, thực tế đã xảy ra)

| Loại | Ví dụ đã xảy ra | Mức độ |
|---|---|---|
| Sự cố hạ tầng ngoài kịch bản | Host ngủ → VM tắt cứng → lệch giờ fw01 (02/12) | Trung bình |
| Lộ bí mật khi debug | 18 ký tự cuối mật khẩu AD bị in ra lúc debug `.env` (30/11) | Cao |
| Mất dữ liệu alert do thao tác vận hành | Restart wazuh-manager lúc hàng đợi integratord tồn đọng (03/12, BUG-05) | Cao |
| Chẩn đoán sai dẫn tới thay đổi cấu hình không cần thiết | "log_format sai" (03/12, bị bác bỏ 04/12) | Trung bình (tự phát hiện và sửa) |

## 2. Playbook theo loại

### 2.1 Lệch giờ hệ thống sau sự cố nguồn điện/sleep
1. Phát hiện: alert có `rule.timestamp` lệch bất thường so với giờ thực.
2. Xác minh host đúng giờ thật (so với header `Date` của một nguồn tin cậy bên ngoài, sai số ≤1s).
3. Chỉnh đồng hồ fw01 qua SSH (`date -u -f %s <epoch>` canh đầu giây).
4. Xác nhận lệch host−fw01 trong khoảng chấp nhận (−0,7; −0,1)s.
5. Không sửa `lab-up.ps1`/`lab-netcheck`, không đổi power setting host (quyết định đã chốt — xem `docs/01-ky-thuat/decisions.md`).
6. Tham chiếu đầy đủ: `docs/01-ky-thuat/runbooks/morning.md`.

### 2.2 Lộ bí mật khi debug
1. Phát hiện ngay khi output debug hiển thị bí mật trên màn hình/log.
2. Đổi ngay bí mật bị lộ (ví dụ mật khẩu AD) — xác minh mật khẩu mới hoạt động, mật khẩu cũ bị từ chối.
3. Rà soát xem bí mật có bị ghi vào log file/lịch sử lệnh không — xoá nếu có.
4. Trước khi đẩy lên GitHub: luôn chạy gitleaks (T103) trên toàn lịch sử git.

### 2.3 Nghi ngờ mất alert do hàng đợi webhook tồn đọng
1. Kiểm `tail /var/ossec/logs/integrations.log` — so `alert.id` (epoch) đang xử lý với giờ hiện tại.
2. Nếu chênh lệch lớn (hàng đợi tồn đọng): **không restart `wazuh-manager`** cho tới khi hàng đợi xử lý xong.
3. Nếu bắt buộc phải restart: chấp nhận rủi ro mất alert đã biết (BUG-05), ghi nhận alert nào có khả năng mất
   dựa trên khoảng thời gian restart.
4. Xem `docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/rollback-plan.md` §3 cho quy tắc an toàn chi tiết.

### 2.4 Nghi ngờ chẩn đoán sai (bài học từ BUG-04)
1. Trước khi sửa cấu hình dựa trên một giả thuyết, **kiểm chứng bằng bằng chứng thật trên hệ thống** (ví dụ:
   đọc trực tiếp alert trong `alerts/*.json`, không chỉ suy luận từ tài liệu Wazuh).
2. Nếu phát hiện chẩn đoán trước đó sai sau khi đã áp dụng fix: ghi "ĐÍNH CHÍNH" rõ ràng vào `docs/01-ky-thuat/decisions.md`,
   **không xoá** dòng chẩn đoán sai gốc — giữ lại để lưu quá trình suy luận.
3. Revert thay đổi cấu hình đã áp dụng dựa trên chẩn đoán sai.

## 3. Liên hệ khi có sự cố liên quan tới tích hợp SOAR

Xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/stakeholder-register.md` — đầu mối Quang (SOAR), kênh liên hệ nội bộ nhóm (không qua kênh chính
thức do dự án 2 người).
