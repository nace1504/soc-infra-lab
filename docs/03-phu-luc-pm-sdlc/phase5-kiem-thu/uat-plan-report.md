# UAT (User Acceptance Test) Plan & Report

**Vai trò tài liệu**: Business Analyst / Test Lead. **Bối cảnh**: lab không có "khách hàng" theo nghĩa thương
mại — "người dùng chấp nhận" ở đây là **GVHD (hội đồng chấm đồ án) + nhóm SOAR (Quang)**, người tiêu thụ kết
quả đầu ra của hạ tầng này. Tiêu chí nghiệm thu gốc đã được định nghĩa chi tiết (mã **V-xx**) tại
`specs/001-soc-infra-lab/quickstart.md` — tài liệu này **không chép lại** toàn bộ bảng V-xx, chỉ tổng hợp
trạng thái chấp nhận ở mức có thể trình bày cho người đánh giá không đọc sâu spec.

## 1. Phạm vi UAT đã thực hiện (ánh xạ V-xx → S-xx thật)

Theo ghi chú "Thay đổi" trong `quickstart.md`, phạm vi thật đã thu hẹp và đổi tên so với kế hoạch V-xx gốc:
V-03/V-05 → S1/S2/S4; V-09/V-10 → S5/S6; V-22/V-23 → S7/S8 (S3 bị loại khỏi phạm vi hoàn toàn).

| Nhóm tiêu chí | Trạng thái | Bằng chứng |
|---|---|---|
| Phát hiện tấn công cơ bản (V-03, V-05, V-09, V-10, V-22, V-23 tương đương S1/S2/S4/S5/S6/S7/S8) | ✅ **Chấp nhận** — 7/7 kịch bản có bằng chứng rule bắn đúng | `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/test-report.md` §1 |
| Webhook alert tới SOAR qua kênh tailnet (V-25, V-31, V-32) | ✅ **Chấp nhận phần lớn** — 6/7 kịch bản xác nhận HTTP 2xx thật (S8 thiếu bằng chứng) | `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/test-report.md` §2 |
| Cô lập mạng / không rò rỉ ra ngoài lab (V-12, V-24, V-34, V-35, V-37, V-38) | ✅ **Chấp nhận** — `egress-check.sh` PASS, `lab-netcheck` PASS | `docs/01-ky-thuat/network/`, `docs/01-ky-thuat/decisions.md` |
| Fail-closed WAF (V-08), tỉ lệ chặn ≥90% (V-06) | ❌ **DEFERRED** — không nằm trong phạm vi đã triển khai (T056/T058/T059) | `docs/01-ky-thuat/threat-model.md` R-WAF-1 |
| Wazuh tạm dừng rồi phục hồi alert (V-07) | ❌ **DEFERRED** (T102) | `quickstart.md` |
| Active Response end-to-end qua SOAR thật, có duyệt người (Four-Eyes) | ❌ **Chưa chấp nhận được** — 0/3 kịch bản có AR hoàn thành trọn vẹn qua SOAR | `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/test-report.md` §2 |
| ACL tests tự động hoá (V-29) | ❌ **DEFERRED** (T078) | `quickstart.md` |

## 2. Quyết định chấp nhận (sign-off)

- **Phần hạ tầng (repo này) được nhóm tự đánh giá đạt mục tiêu lõi**: 7/7 kịch bản phát hiện, cô lập mạng đúng
  thiết kế, webhook hoạt động với SOAR cho 6/7 kịch bản.
- **Chưa chấp nhận được** (ghi công khai, không che giấu): tầng Active Response tự động hoá đầy đủ (bao gồm
  Four-Eyes) — đây là giới hạn đã biết trước khi nộp, không phải phát hiện muộn.
- **GVHD**: chưa có biên bản nghiệm thu chính thức bằng văn bản trong repo tại thời điểm viết tài liệu này —
  xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/stakeholder-register.md` (kênh liên hệ GVHD `[CẦN BỔ SUNG]`). Đề xuất: dùng chính tài liệu này
  + `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/test-report.md` làm cơ sở trình bày khi bảo vệ đồ án.

## 3. Không áp dụng

Không có UAT theo nghĩa "người dùng cuối nghiệp vụ dùng thử sản phẩm" vì hệ thống không phục vụ người dùng
cuối thương mại — "chấp nhận" ở đây đồng nghĩa với đạt tiêu chí kỹ thuật V-xx đã định nghĩa trước.
