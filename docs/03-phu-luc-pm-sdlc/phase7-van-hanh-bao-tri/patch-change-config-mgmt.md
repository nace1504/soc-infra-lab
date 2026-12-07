# Patch / Change / Config Management Procedure

**Vai trò tài liệu**: Configuration Manager. Tổng hợp quy trình quản lý thay đổi **đã áp dụng thực tế** — hợp
nhất góc nhìn patch management với Change Request (`docs/03-phu-luc-pm-sdlc/phase4-trien-khai/change-request-form.md`) và version pinning
(`docs/01-ky-thuat/versions.md`) đã có, tránh trùng lặp.

## 1. Patch management

| Thành phần | Chính sách patch | Lý do |
|---|---|---|
| Hệ điều hành VM (Ubuntu/Windows/OPNsense/Kali) | **Không tự động cập nhật** — cài 1 lần, pin phiên bản | Lab cô lập, không có đường ra Internet ở vùng nhạy cảm; thay đổi phiên bản giữa chừng phá vỡ khả năng tái lập (reproducibility) |
| Tailscale (wazuh01) | `apt-mark hold`, nâng cấp thủ công có kiểm soát trong "cửa sổ provisioning" | Cần ổn định kênh tích hợp SOAR |
| Rule Wazuh tùy chỉnh | Thay đổi qua git commit, test bằng `wazuh-logtest` trước khi áp dụng | Đảm bảo không phá vỡ rule đang hoạt động |

**Nguyên tắc**: mọi "patch" trong lab này là **thay đổi có chủ đích qua Change Request**, không phải patch tự
động theo lịch — xem `docs/03-phu-luc-pm-sdlc/phase4-trien-khai/change-request-form.md` cho mẫu và ví dụ thật.

## 2. Config management

- **Nguồn sự thật cấu hình**: repo git (`configs/`, `scripts/`) — không sửa trực tiếp trên VM mà không phản
  ánh lại vào repo (bài học từ BUG-04: `configure.sh` trên VM không đồng bộ với repo từng gây hiểu nhầm).
- **Backup trước khi sửa**: `cp -a` file cấu hình quan trọng (ví dụ `ossec.conf`) kèm timestamp trước mọi thay
  đổi thủ công trên VM.
- **Kiểm chứng trước khi áp dụng**: `wazuh-analysisd -t` (cú pháp rule), `lab-netcheck` (mạng) trước khi coi
  thay đổi là hoàn tất.
- **Idempotency**: `configure.sh` và các script cấu hình được thiết kế chạy lại nhiều lần an toàn (ví dụ
  `lab-up.ps1` bước bật/tắt NIC theo profile, idempotent).

## 3. Quy trình thay đổi 3 bước (tổng hợp từ thực tế dự án)

1. **Đề xuất/ghi nhận** — qua Change Request (`docs/03-phu-luc-pm-sdlc/phase4-trien-khai/change-request-form.md`) hoặc trực tiếp vào
   `docs/01-ky-thuat/decisions.md` nếu là quyết định tại chỗ trong lúc vận hành (dự án nhỏ, không chờ phê duyệt hình thức).
2. **Áp dụng + backup trước đó** — theo mục 2 ở trên.
3. **Xác minh + ghi lại kết quả** — bằng chứng cụ thể (log, evidence file), không chỉ "đã làm xong". Nếu sau
   này phát hiện sai (như BUG-04), ghi đính chính, không xoá lịch sử.

## 4. Không áp dụng

Không có công cụ config management tự động hoá (Ansible/Puppet/Chef) — toàn bộ là script PowerShell/Bash tự
viết theo task cụ thể. Phù hợp quy mô 5 VM cố định, không khuyến nghị cho hạ tầng lớn hơn.
