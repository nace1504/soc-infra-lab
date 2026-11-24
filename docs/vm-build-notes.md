# Ghi chú dựng VM (áp dụng ngay lúc tạo mỗi VM)

Các phát hiện trong lúc dựng VM mà mọi VM sau phải áp dụng từ đầu. Mỗi mục: phát hiện ở đâu, áp cho VM nào,
cách làm, cách kiểm.

## 1. Đồng hồ RTC của guest phải là UTC — `rtc.diffFromUTC = "0"`

- **Phát hiện**: T003 (`wazuh01`), 2026-11-24. Bằng chứng: `evidence/T003/20261124-0907/netplan-check.txt`
  (trước), `evidence/T003/20261124-0907/after-rtc-reboot.txt` (sau).
- **Triệu chứng**: `date -u` trong guest lệch **+7 giờ** so với UTC của host (đúng bằng múi giờ host UTC+7);
  `timedatectl` báo `RTC in local TZ: no`, `System clock synchronized: no`. VMware Workstation cấp RTC cho guest
  theo giờ địa phương của host, còn guest Linux đọc RTC như UTC. Lab không có NTP ra ngoài (NTP nội bộ ở
  `fw01`, chưa có), nên guest không tự sửa được → sai dấu thời gian log, FAIL V-02 (lệch ≤ 2 s).
- **Cách làm** (VM phải tắt; script kiểm không có VM khác đang chạy, sao lưu `.vmx`, idempotent):

  ```powershell
  .\scripts\host\vmx-set-rtc-utc.ps1 -Vm <vm> -Start
  ```

- **Áp cho**:

  | VM | Áp? | Ghi chú |
  |---|---|---|
  | `wazuh01` | ✅ đã áp (T003) | lệch sau khi sửa: 0 s |
  | `web01` (Ubuntu) | ✅ ngay sau khi tạo VM, **trước** khi cài OS | |
  | `kali01` (Kali) | ✅ ngay sau khi tạo VM | Linux coi RTC là UTC |
  | `fw01` (OPNsense 26.7 = FreeBSD 15.1) | ✅ **áp trước khi cài** (chốt 2026-11-24) | FreeBSD coi RTC là UTC (không có `/etc/wall_cmos_clock`); kiểm `date -u` sau khi cài (runbook T022) |
  | `dc01` (Windows) | ❌ không áp | Windows mặc định coi RTC là giờ địa phương → giữ mặc định của VMware; kiểm `w32tm /stripchart` / giờ UTC sau khi cài |

- **Kiểm** (ghi vào evidence của task tạo VM): so epoch `date -u +%s` trong guest với host, lệch ≤ 2 s;
  `grep rtc.diffFromUTC <vm>.vmx` = `"0"`.
- **Hệ quả phụ**: file tạo khi đồng hồ còn lệch có mtime ở tương lai cho tới khi giờ thật vượt qua; vô hại,
  nhưng nên áp sửa **trước khi cài OS** để tránh hẳn.
