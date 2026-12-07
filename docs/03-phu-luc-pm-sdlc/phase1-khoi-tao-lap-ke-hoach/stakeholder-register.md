# Stakeholder Register

> Hồi cứu 07/12/2026.

| Bên liên quan | Vai trò | Lợi ích/Mối quan tâm | Mức ảnh hưởng | Kênh liên lạc |
|---|---|---|---|---|
| Doãn Hữu Nguyên (Hữu) | Người thực hiện hạ tầng | Hoàn thành đồ án đúng hạn, hệ thống chạy ổn định để demo/bảo vệ | Cao | Trực tiếp (chủ repo) |
| Quang | Người thực hiện SOAR/AI | Cần alert thật, đúng định dạng, đúng thời điểm từ phía hạ tầng để phát triển/đánh giá SOAR | Cao | Trao đổi qua interface công bố (`docs/01-ky-thuat/interface/`), đối chiếu log 2 phía |
| Giảng viên hướng dẫn (GVHD) | Người hướng dẫn, phê duyệt định hướng | Chất lượng kỹ thuật, tính trung thực trong báo cáo (đánh giá đúng giới hạn, không phóng đại) | Cao | [CẦN BỔ SUNG: kênh liên lạc — email/buổi gặp định kỳ] |
| Hội đồng bảo vệ | Đánh giá đồ án | Xem kiến trúc, chạy/quan sát kịch bản tấn công, kiểm tra alert và bằng chứng | Cao (quyết định điểm) | Buổi bảo vệ (xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md` §Phê duyệt) |
| Người vận hành lab tương lai (nếu bàn giao) | Kế thừa, vận hành tiếp | Tài liệu đủ để dựng lại/khôi phục lab | Thấp (hiện tại) | `docs/01-ky-thuat/design/RUNBOOK.md`, `docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/handover.md` |

## Ghi chú về xung đột lợi ích

- Giữa Hữu và Quang: không có xung đột trực tiếp, nhưng có **phụ thuộc hai chiều** — hạ tầng cần SOAR
  online để kiểm chứng webhook đầu-cuối; SOAR cần hạ tầng sinh alert đúng để phát triển. Lỗi một bên
  (vd. rule 100103 sai của hạ tầng) chỉ lộ ra khi bên kia đối chiếu dữ liệu nhận được — cơ chế này đã
  được dùng chủ động trong phiên 06–07/12/2026.
- Giảng viên hướng dẫn chưa được ghi tên cụ thể trong tài liệu repo tại thời điểm viết; cần bổ sung thủ
  công trước khi nộp báo cáo chính thức.

---
*Phase 1/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/scope-budget.md`.*
