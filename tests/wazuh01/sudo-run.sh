#!/usr/bin/env bash
# sudo-run.sh — chạy tests/wazuh01/<x>-run.sh bằng root KHÔNG cần người: đọc mật khẩu sudo ở dòng 1 của stdin
# (bỏ \r — PowerShell 5.1 nối CRLF khi pipe chuỗi vào exe, làm sudo báo sai mật khẩu, 2026-11-26), xác thực sudo -S -v,
# rồi chạy script bằng sudo -n với stdin=/dev/null. Mật khẩu không vào tham số/log.
#   <mật khẩu> | bash ~/soc-lab-staging/tests/wazuh01/sudo-run.sh t031-t033-run.sh
set -uo pipefail
x="${1:-}"; s="$HOME/soc-lab-staging/tests/wazuh01/$x"
[[ "$x" =~ ^[a-z0-9-]+-run\.sh$ && -f "$s" ]] || { echo "sudo-run: tên script không hợp lệ: '$x'"; exit 2; }
IFS= read -r p || true; p="${p%$'\r'}"; p="${p#$'\xef\xbb\xbf'}"   # bỏ CR + BOM UTF-8 mà PowerShell thêm
printf '%s\n' "$p" | sudo -S -p '' -v 2>/dev/null || { unset p; echo "sudo-run: xác thực sudo thất bại"; exit 1; }
unset p
exec sudo -n bash "$s" < /dev/null
