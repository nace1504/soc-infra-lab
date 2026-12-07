# Training / User Manual / Admin Guide

**Vai trò tài liệu**: Technical Writer / Admin. Đối tượng: người vận hành kế tiếp lab này (thành viên nhóm
khác tiếp quản, hoặc chính tác giả sau một thời gian không đụng tới). **Không lặp lại** nội dung đã có đầy đủ ở
`docs/01-ky-thuat/design/RUNBOOK.md` (thao tác hằng ngày) và `docs/01-ky-thuat/runbooks/morning.md` (quy trình buổi sáng) — tài liệu
này là **lớp "bắt đầu từ đâu"** trước khi đọc các runbook chi tiết đó.

## 1. Thứ tự đọc cho người mới tiếp quản

1. `docs/01-ky-thuat/architecture.md` — hiểu tổng quan 5 VM, 4 vùng mạng, luồng log.
2. `docs/03-phu-luc-pm-sdlc/phase3-thiet-ke/ip-plan-zoning.md` — hiểu IP/zoning cụ thể.
3. `docs/01-ky-thuat/design/RUNBOOK.md` — thao tác khởi động/tắt lab, sửa rule, checklist.
4. `docs/01-ky-thuat/runbooks/morning.md` — quy trình kiểm tra đầu buổi (đồng hồ, kênh tailnet).
5. `docs/01-ky-thuat/decisions.md` — đọc để hiểu **tại sao** mọi thứ như hiện tại (tránh lặp lại sai lầm đã sửa, ví dụ
   BUG-04 đã bác bỏ).
6. `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` + `docs/01-ky-thuat/risks-limitations.md` — biết trước giới hạn, không ngạc nhiên.

## 2. Thao tác quản trị thường gặp (trỏ tới nguồn, không lặp lại lệnh)

| Việc cần làm | Xem tại |
|---|---|
| Bật/tắt lab theo profile | `RUNBOOK.md` §1 |
| Thêm/sửa rule Wazuh | `RUNBOOK.md` §2 |
| Xử lý sự cố đã biết (R-AR3, R-OPS1) | `RUNBOOK.md` §3 |
| Checklist trước khi tắt lab | `RUNBOOK.md` §4 |
| Xử lý host sleep làm lệch giờ fw01 | `docs/01-ky-thuat/runbooks/morning.md`, `docs/01-ky-thuat/decisions.md` 2026-12-02 |
| Dựng lại fw01/web01/dc01 từ đầu | `docs/01-ky-thuat/runbooks/T022-fw01.md`, `T023-web01.md`, `T024-dc01.md`, `T027-fw01.md` |
| Thiết lập kênh Tailscale | `docs/01-ky-thuat/runbooks/T004-tailnet.md` |

## 3. Vai trò người dùng (không phải end-user thương mại)

| Vai trò | Công việc | Tài liệu chính |
|---|---|---|
| Quản trị hạ tầng (vai trò tác giả) | Bật/tắt lab, sửa rule, troubleshoot | `RUNBOOK.md` |
| Đội SOAR (Quang) | Tiêu thụ alert qua webhook/pull API | `docs/01-ky-thuat/interface/README.md` |
| GVHD/hội đồng | Xem báo cáo, tài liệu, demo | bộ tài liệu này + `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/test-report.md` |

## 4. Đào tạo bàn giao (training) — hiện trạng

Dự án 2 người, mỗi người tự quản phần của mình (hạ tầng vs SOAR) — không có buổi đào tạo chính thức giữa 2
thành viên vì mỗi bên tự đọc tài liệu của repo kia khi cần đấu nối (`docs/01-ky-thuat/interface/README.md` là điểm tiếp
xúc chính). Nếu có thành viên mới tiếp quản repo này sau khi đồ án kết thúc, nên bắt đầu từ mục 1 ở trên.
