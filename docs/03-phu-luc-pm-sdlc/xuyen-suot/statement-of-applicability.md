# Statement of Applicability (SoA) — ISO/IEC 27001:2022 Annex A

**Vai trò tài liệu**: Compliance Officer. SoA ở mức **tinh thần/tham khảo học thuật** — lab không theo đuổi
chứng nhận ISO 27001 thật (không có ISMS chính thức, không có đánh giá bên thứ ba). Nguồn chi tiết:
`docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/security-requirements.md` (bảng ánh xạ đầy đủ các kiểm soát đã áp dụng), không lặp lại ở đây
— tài liệu này tổng hợp theo đúng cấu trúc SoA chuẩn (control → áp dụng? → lý do → trạng thái).

## 1. Cách đọc

ISO 27001:2022 Annex A có 93 kiểm soát chia 4 nhóm (Organizational, People, Physical, Technological). Với quy
mô lab 2 người, phần lớn kiểm soát **tổ chức/con người/vật lý** không áp dụng theo nghĩa doanh nghiệp thật — SoA
này đánh dấu rõ "Không áp dụng (N/A)" thay vì giả vờ đáp ứng.

## 2. Tổng hợp theo nhóm

| Nhóm Annex A | Số control | Áp dụng cho lab? | Ghi chú |
|---|---|---|---|
| A.5 Organizational controls (37 control) | Phần lớn **N/A** | Không có HR, nhà cung cấp, hợp đồng thật | Ngoại lệ áp dụng: A.5.1 (chính sách — `docs/03-phu-luc-pm-sdlc/xuyen-suot/security-policy.md`), A.5.7 (tinh thần, qua risk register), A.5.15 (access control — user `soar_read`) |
| A.6 People controls (8 control) | **N/A** | Dự án 2 người, không có onboarding/offboarding nhân sự chính thức | — |
| A.7 Physical controls (14 control) | **N/A phần lớn** | Máy host cá nhân, không có data center | Ngoại lệ: an toàn vật lý máy host thuộc trách nhiệm cá nhân, không tài liệu hoá riêng |
| A.8 Technological controls (34 control) | **Áp dụng nhiều nhất** | Đây là trọng tâm thật của lab | Xem bảng chi tiết `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/security-requirements.md` — A.8.20/22 (network), A.8.15/16 (logging/monitoring), A.8.2 (privileged access), A.8.5 (authentication), A.8.12 (data leakage — tinh thần), A.8.32 (change management, đạt một phần) |

## 3. Kiểm soát kỹ thuật (A.8) — trạng thái tóm tắt (chi tiết đầy đủ ở security-requirements.md)

- ✅ Đạt: phân vùng mạng, rule phát hiện 7/7 kịch bản, quyền tối thiểu SOAR, đổi mật khẩu mặc định, rà soát
  bí mật trước push.
- 🟡 Đạt một phần: logging tập trung (một số nguồn DEFERRED), change management (ghi qua commit/ADR, chưa có
  quy trình CR hình thức hoá đầy đủ — nay đã bổ sung `docs/03-phu-luc-pm-sdlc/phase4-trien-khai/change-request-form.md`).
- ❌ Chưa đạt/DEFERRED: fail-closed WAF kiểm hệ thống (R-WAF-1), Active Response + Four-Eyes hoàn chỉnh.

## 4. Kết luận

SoA này xác nhận lab áp dụng **có chọn lọc** các kiểm soát kỹ thuật phù hợp quy mô, **không** tuyên bố tuân thủ
ISO 27001 đầy đủ hay đang theo đuổi chứng nhận. Mục đích là minh hoạ năng lực ánh xạ compliance cho đồ án học
thuật, không phải tài liệu pháp lý.
