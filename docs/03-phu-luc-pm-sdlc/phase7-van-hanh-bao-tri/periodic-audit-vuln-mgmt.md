# Periodic Audit & Vulnerability Management Report

**Vai trò tài liệu**: Security Auditor. **Nguồn**: `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/security-test.md`, `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`,
`docs/01-ky-thuat/threat-model.md`. Lab không có chu kỳ audit chính thức định sẵn (không phải yêu cầu đồ án) — tài liệu
này tổng hợp các lần "audit" không chính thức đã thực sự xảy ra trong dự án và đề xuất chu kỳ cho tương lai.

## 1. Audit không chính thức đã xảy ra (hồi cứu)

| Ngày | Loại audit | Phát hiện | Xử lý |
|---|---|---|---|
| 2026-11-28 | Rà soát bí mật trước khi public repo (gitleaks, T103) | IP/tên tailnet thật sót trong commit cũ | Thay placeholder ở bản hiện tại; lịch sử git cũ vẫn còn (chấp nhận, vì chỉ là tailnet nội bộ, không phải thông tin production thật) |
| 2026-12-05–07 | Kiểm thử bảo mật S2/S8 (phát hiện FP) | Rule 100103/100304 có false positive do lỗi logic match | Vá, hồi quy xác nhận |
| 2026-12-04 | Tự rà soát lại chẩn đoán trước đó (BUG-04) | Chẩn đoán "log_format sai" không khớp bằng chứng thật | Đính chính, revert |
| 2026-12-06 | Rà soát thủ công tài liệu LLD.md khi viết case study | IP tailnet thật của SOAR (`100.91.253.107`) sót trong trích dẫn verbatim evidence, chưa thay placeholder | Thay bằng `<SOAR_TAILNET_IP>` (commit `3db4102`) — phát hiện qua đọc lại tài liệu, không phải qua gitleaks (bổ sung bài học: gitleaks quét bí mật dạng pattern đã biết, không bắt được IP lộ trong văn xuôi tự do) |

## 2. Quản lý lỗ hổng (vulnerability management) — phạm vi áp dụng

- **DVWA**: lỗ hổng là chủ đích (mục tiêu tấn công), không nằm trong phạm vi "cần vá".
- **OPNsense/Wazuh/Windows/Kali**: không chạy scanner lỗ hổng tự động (Nessus/OpenVAS) — dựa vào việc pin
  phiên bản đã biết rõ nguồn gốc (ISO chính thức, SHA-256 xác minh — `docs/01-ky-thuat/versions.md`) thay vì tự quét.
- **Script tự viết (PowerShell/Bash)**: không qua SAST — xem `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/security-test.md` §2 cho lý giải.

## 3. Rủi ro bảo mật còn mở (tại thời điểm audit — tham chiếu, không lặp lại chi tiết)

Theo `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`: R-WAF-1 (CRS mặc định, chưa kiểm fail-closed đầy đủ), R-AR1–R-AR5 (Active
Response/Four-Eyes), R-NET-1 (ACL drift — chưa có test tự động hoá), R-INT-1 (webhook SOAR→AR chưa xác minh
end-to-end).

## 4. Đề xuất chu kỳ audit cho giai đoạn tới (nếu lab tiếp tục)

| Hạng mục | Chu kỳ đề xuất |
|---|---|
| Rà soát bí mật (gitleaks) | Trước mỗi lần push công khai |
| Rà soát false positive rule (như 100103/100304) | Sau mỗi đợt chạy demo/kiểm thử lớn |
| Rà soát ACL/policy-matrix so với cấu hình thật | Hàng tháng nếu duy trì dài hạn (hiện chưa làm — R-NET-1) |
| Gia hạn/kiểm license Windows Evaluation | Trước 2027-05-24 (R-DC-1) |

## 5. Kết luận

Không có audit độc lập bên thứ ba (phù hợp quy mô đồ án). Các lần tự-audit nội bộ đã cho thấy quy trình kỷ
luật (phát hiện → vá → hồi quy có đo lường) nhưng chưa có chu kỳ cố định — khuyến nghị thiết lập lịch rõ ràng
nếu hệ thống được duy trì sau khi đồ án kết thúc.
