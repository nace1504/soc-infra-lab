# Backup & Recovery / DR-BCP

**Vai trò tài liệu**: Infra Operations. **Nguồn**: `docs/01-ky-thuat/design/RUNBOOK.md` §1/§4, `docs/01-ky-thuat/runbooks/morning.md`,
`docs/01-ky-thuat/decisions.md` (lịch sử snapshot thật). Cơ chế backup/recovery của lab **chỉ dựa vào VMware Snapshot**,
không có backup dữ liệu ứng dụng riêng (không có dữ liệu ứng dụng cần backup — xem `docs/03-phu-luc-pm-sdlc/phase3-thiet-ke/database-design.md`).

## 1. Chiến lược backup hiện tại

| Đối tượng | Cơ chế | Tần suất | Giữ lại |
|---|---|---|---|
| Trạng thái VM (toàn bộ) | VMware Snapshot, tắt máy, không giữ RAM | Sau mỗi cột mốc cấu hình quan trọng (thủ công, không lịch cố định) | Snapshot mới nhất đã xác minh tốt; snapshot cũ bị xoá khi không còn cần (ví dụ `05-egress-hardened` thay cho `03-tailscale-joined`) |
| Cấu hình script/rule | Git (repo) | Mỗi commit | Toàn bộ lịch sử git |
| `ossec.conf` (wazuh01) trước khi sửa | `cp -a` thủ công kèm timestamp (`RUNBOOK.md` dòng 137) | Mỗi lần sửa cấu hình Wazuh | Theo thủ công, không có chính sách xoay vòng tự động |
| Bí mật (`.env*`) | **Không backup trong repo** (chủ đích — `.gitignore`) | — | Nằm ngoài phạm vi backup có kiểm soát của tài liệu này |

## 2. Snapshot hiện có (ví dụ từ lịch sử thật, không phải danh sách đầy đủ/luôn đúng)

- `20-demo-ready` — snapshot chuẩn cho demo, cả 5 VM, tắt, không RAM (2026-11-26).
- `05-egress-hardened` (wazuh01) — sau khi hoàn tất egress hardening, thay cho `03-tailscale-joined` đã xoá.

## 3. Quy trình khôi phục (recovery)

1. Xác định snapshot gần nhất đã biết tốt (ưu tiên `20-demo-ready` cho nhu cầu demo, hoặc snapshot gần nhất
   trước sự cố cho nhu cầu điều tra).
2. Khôi phục snapshot cho (các) VM bị ảnh hưởng.
3. Bật lại lab theo đúng profile (`lab-up.ps1 -ProfileName <tên>`).
4. Chạy `lab-netcheck` xác nhận trạng thái mạng đúng trước khi tiếp tục công việc.

## 4. DR/BCP — đánh giá thực tế (không phóng đại)

**Lab này không có kế hoạch DR/BCP theo nghĩa doanh nghiệp thật** (không có yêu cầu RTO/RPO, không có site dự
phòng, không có dữ liệu khách hàng cần bảo vệ liên tục). Rủi ro "mất tất cả" thực tế duy nhất: ổ cứng host vật
lý hỏng — **không có backup ngoài máy host** cho snapshot VM (chỉ git repo được backup tự nhiên qua GitHub).
Khuyến nghị nếu tiếp tục duy trì lab lâu dài: định kỳ export `.vmx`/snapshot quan trọng ra ổ đĩa ngoài hoặc
cloud storage cá nhân — hiện **chưa làm** (ghi nhận là giới hạn, không phải đã có và quên nêu).

## 5. Sự kiện liên quan đã xảy ra (minh hoạ tầm quan trọng của snapshot)

Sự cố host ngủ 2026-12-02 khiến cả 4 VM bị tắt cứng (`cleanShutdown=FALSE`) — không có dữ liệu bị mất vì VM
khởi động lại bình thường (không phải trường hợp cần phục hồi từ snapshot), nhưng minh hoạ rủi ro thật: nếu VM
hỏng ổ đĩa ảo lúc tắt cứng, snapshot gần nhất là tuyến phòng thủ duy nhất.
