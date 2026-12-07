# BRD (Business Requirement Document)

> Hồi cứu 07/12/2026, viết lại ở mức nghiệp vụ (business) từ 5 User Story kỹ thuật trong
> `specs/001-soc-infra-lab/spec.md` §User Scenarios. Không lặp lại chi tiết acceptance scenario — xem
> `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/use-cases.md` và spec.md cho phần đó.

## 1. Nhu cầu nghiệp vụ

Đồ án cần chứng minh một hệ thống SOC mô phỏng doanh nghiệp hoạt động đầu-cuối: từ hạ tầng mạng phân
vùng, tới các mục tiêu bị tấn công, tới hệ thống giám sát sinh alert, tới một nhóm phản ứng (SOAR/AI)
tiêu thụ alert đó. Hai "khách hàng nghiệp vụ" chính:

1. **Hội đồng/giảng viên đánh giá đồ án** — cần xem được kiến trúc, chạy kịch bản tấn công, và xác nhận
   hệ thống phát hiện đúng.
2. **Nhóm SOAR/AI (đồng đội)** — cần một nguồn alert thật, ổn định, đúng định dạng để phát triển và đánh
   giá phần phân loại/ứng phó của họ.

## 2. Yêu cầu nghiệp vụ theo nhóm (business needs → User Story)

| Nhu cầu nghiệp vụ | User Story tương ứng | Trạng thái |
|---|---|---|
| Chứng minh được chuỗi "tấn công web → WAF chặn/cho qua → alert" hoạt động | US1 — Phát hiện tấn công web vào DMZ (P1, MVP) | ✅ Đạt (S1, S2, S4) |
| Chứng minh mạng được phân vùng đúng least-privilege, mọi vi phạm bị chặn và ghi log | US2 — Phân vùng mạng và giám sát firewall (P1) | ✅ Đạt (S5, S6, đủ cả 5 zone-pair từ 07/12) |
| Mô phỏng được môi trường doanh nghiệp có Active Directory, phát hiện hành vi đáng ngờ trên đó | US3 — Giám sát xác thực AD (P2) | ✅ Đạt (S7, S8) |
| Cho nhóm SOAR/AI một nguồn alert thật, có tài liệu, không cần hỏi thêm | US4 — Interface cho nhóm SOAR/AI (P2) | ✅ Đạt phần lõi (webhook+pull hoạt động với SOAR thật); một số phần đo lường DEFERRED |
| Lab dựng lại được / khôi phục được bởi người khác | US5 — Tái lập và khôi phục lab (P3) | 🟡 Đạt một phần (snapshot + runbook có; đo thời gian khôi phục <30' DEFERRED) |

## 3. Giá trị kỳ vọng vs. giá trị thực đạt được

Giá trị kỳ vọng ban đầu (chứng minh năng lực hạ tầng + cấp dữ liệu cho SOAR) đã đạt được ở mức lõi:
7/7 kịch bản trong phạm vi sinh alert đúng, kênh tích hợp hoạt động với SOAR thật, và quá trình đối
chiếu dữ liệu 2 phía (hạ tầng ↔ SOAR) đã phát hiện và sửa được 4 lỗi thiết kế rule thật — một giá trị
nghiệp vụ phát sinh ngoài dự kiến ban đầu (minh hoạ lợi ích của tích hợp sớm giữa 2 hợp phần).

## 4. Giới hạn nghiệp vụ đã chấp nhận

Xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md` §4 và `docs/01-ky-thuat/risks-limitations.md` — quyết định cắt giảm phạm vi (bỏ S3,
chuyển sang smoke test) được đưa ra có chủ đích vì ràng buộc thời gian/tài nguyên, không phải do năng
lực kỹ thuật.

---
*Phase 2/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/srs.md`.*
