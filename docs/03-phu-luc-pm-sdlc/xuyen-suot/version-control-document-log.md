# Version Control & Document Control Log

**Vai trò tài liệu**: Document Controller. Kiểm soát phiên bản cho **chính bộ tài liệu này**, không phải cho
mã nguồn (xem `docs/03-phu-luc-pm-sdlc/phase4-trien-khai/coding-standard-git-workflow.md` cho git workflow mã nguồn).

## 1. Cơ chế kiểm soát phiên bản tài liệu

- **Công cụ**: git — mọi tài liệu là file Markdown trong `docs/`, mỗi thay đổi là 1 commit có message mô tả rõ
  (quy ước `docs(<scope>): <mô tả>` — xem `docs/03-phu-luc-pm-sdlc/phase4-trien-khai/coding-standard-git-workflow.md` §1).
- **Không có số phiên bản riêng (v1.0, v1.1) cho từng file** — lịch sử git (`git log -- <file>`) đóng vai trò
  version history đầy đủ, chính xác hơn số phiên bản gắn tay (tránh tình trạng quên cập nhật số phiên bản).
- **Ngoại lệ**: `docs/01-ky-thuat/design/RUNBOOK.md` có ghi "Phiên bản 1.0" thủ công ở đầu file — không nhất quán với các
  file khác, ghi nhận như điểm chưa chuẩn hoá (không sửa lùi để tránh làm sai lệch lịch sử).

## 2. Đợt xây dựng lại bộ tài liệu toàn diện (2026-12-07)

Đợt này tạo mới/cập nhật đồng loạt theo khung 8-phase CNTT/ATTT chuẩn (~61 mục catalog), bao phủ toàn bộ vòng
đời dự án từ Project Charter tới Decommission Plan. Danh sách đầy đủ các file: xem cấu trúc thư mục bên dưới
(mục 3) — không liệt kê lại tên từng file ở đây vì đã có trong cấu trúc thư mục, tránh trùng lặp bảo trì 2 nơi.

## 3. Cấu trúc thư mục tài liệu (sau đợt xây dựng lại)

```
docs/
├── pm/                  # Phase 1 — Khởi tạo/Lập kế hoạch
├── requirements/        # Phase 2 — Phân tích yêu cầu
├── design/              # Phase 3 — Thiết kế (+ HLD/LLD/SDD/RUNBOOK gốc)
├── network/             # Phase 3 — bổ sung (IP Plan/Zoning)
├── testing/             # Phase 5 — Kiểm thử (báo cáo, defect, UAT...)
├── golive/              # Phase 6 — Nghiệm thu/Go-live
├── operations/          # Phase 7 — Vận hành/Bảo trì
├── closure/             # Phase 8 — Kết thúc
├── governance/          # Tài liệu xuyên suốt (chính sách, SoA, log này)
├── scenarios/           # S1-S8 chi tiết kịch bản (đã có từ trước)
├── runbooks/            # Runbook theo task T0xx (đã có từ trước)
└── *.md                 # File gốc ở cấp docs/ (architecture, decisions, versions, ...)
```

## 4. Quy tắc đặt tên file mới

`kebab-case.md`, tiếng Anh cho tên file (nhất quán với file gốc đã có: `architecture.md`, `decisions.md`), nội
dung bên trong bằng tiếng Việt (theo ngôn ngữ giao tiếp chính của dự án).

## 5. Trách nhiệm duy trì

Người thực hiện phần hạ tầng (Hữu) chịu trách nhiệm duy trì toàn bộ `docs/` — không có quy trình review tài
liệu độc lập (dự án 2 người, phần SOAR ở repo riêng). Nếu tiếp tục duy trì lab, khuyến nghị review định kỳ
(gắn với mục 4, `docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/periodic-audit-vuln-mgmt.md`) để tránh tài liệu lệch khỏi thực tế theo thời
gian — bài học trực tiếp từ việc phải "xây dựng lại" toàn bộ bộ tài liệu này vì tài liệu cũ không theo kịp thực
tế triển khai.
