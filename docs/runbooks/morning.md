# Sáng nay — trạng thái chạy qua đêm (dừng 2026-11-25 ~20:35Z vì hết quota)

## Tóm tắt
| Hạng mục | Trạng thái |
|---|---|
| T018 snapshot wazuh01 `05-egress-hardened`, xoá 03 | **XONG** |
| T031–T033 Wazuh 4.14.11 (SAN tailnet, mật khẩu .env, ISM 30d) | **XONG** |
| T034 + T084 (webhook HMAC + retry) + T085 (mock 127.0.0.1:8443 trên wazuh01, vì .env không có SOAR_WEBHOOK_URL thật) | **XONG** |
| T038/T039/T063/T064 fw01 → Wazuh → webhook | **XONG**: S5 3/3, S6 3/3 |
| T046–T050 web01 (Nginx :80 → Apache mod_security2 + CRS 3.3.2 + DVWA, agent web01 Active) | **XONG** (jammy không có module ModSecurity cho Nginx → WAF ở Apache sau Nginx, đúng data-model) |
| T051–T054 rule web 100101/100103/100110/100120, S1/S2/S4 | **S1 ĐẠT 3/3** (48 alert/lần), **S2 ĐẠT 3/3** (32 alert/lần); S4 chưa có kết quả lúc dừng |
| T093 docs/interface/README.md, user API `soar` chỉ đọc | **CHƯA LÀM** |
| AD: T070–T075 (S7, S8) | **CHƯA LÀM** |
| Smoke cuối | **CHƯA LÀM** |

VM đang bật: fw01, wazuh01, web01, kali01. RAM host chỉ còn khoảng 150 MB trống (ứng dụng trên host chiếm khoảng 9 GB), nên đóng bớt ứng dụng trước khi chạy tiếp.

## Việc bạn làm sáng nay (theo thứ tự)
1. Xem kết quả S1/S2/S4. Nếu chưa có, chạy lại, mỗi kịch bản 3 lần:
   ```bash
   S=scripts/... # helper tạm: C:/Users/Admin/AppData/Local/Temp/claude/.../scratchpad/run3.sh (scratchpad có thể đã bị xoá)
   ssh -i ~/.ssh/soc-lab_ed25519 kali@10.10.10.66 "bash scenarios.sh s2"   # rồi s4
   ssh -i ~/.ssh/soc-lab_ed25519 nguyen@10.10.40.10 "tail -5 /var/log/soc-webhook-mock/alerts.jsonl"
   ```
   Kỳ vọng: rule 100103 (S2) và 100120 (S4) xuất hiện với `"sig_ok": true`.
2. Khi có máy SOAR thật: điền `SOAR_WEBHOOK_URL` (http://<IP tailnet 100.x>:<SOAR_WEBHOOK_PORT>/...) và đặt `SOAR_WEBHOOK_MOCK=0` trong `.env`, rồi chạy:
   `.\scripts\host\sync-to-wazuh01.ps1 -RunRoot t034-run.sh -SudoFromEnv WAZUH01_SUDO_PASSWORD`
3. Các phần còn lại cần một phiên Claude mới: T093 (README interface + user `soar` chỉ đọc trên Indexer), AD S7/S8 (profile `ad`: tắt web01, chuyển kali01 sang VMnet4 10.10.30.66), smoke cuối.

## Ghi chú kỹ thuật đã học
- Truyền mật khẩu sudo không cần người: `tests/wazuh01/sudo-run.sh`. PowerShell 5.1 thêm BOM và CRLF khi pipe vào exe; không dùng `sudo -v` rồi `sudo -n` khi không có tty.
- web01 mở cửa sổ NAT: phải giữ route `10.10.40.0/24 via 10.10.20.254`, nếu không SSH của host bị reset.
- Rule Wazuh: `<srcip>!x</srcip>` không phải phủ định, dùng rule riêng cho từng vùng nguồn.
- wazuh01: tắt bằng `sudo systemctl poweroff` (lệnh `vmrun stop soft` → halt không cắt nguồn).
