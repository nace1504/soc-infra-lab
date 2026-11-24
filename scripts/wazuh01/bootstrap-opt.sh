#!/usr/bin/env bash
# bootstrap-opt.sh — chạy MỘT LẦN bằng sudo trên wazuh01 (T003), từ thư mục staging đã scp lên:
#   sudo bash ~/soc-lab-staging/scripts/wazuh01/bootstrap-opt.sh
# Việc làm:
#   1. Cài cây file staging vào /opt/soc-lab, chủ sở hữu root:root (user quản trị không sửa được).
#   2. Cài /opt/soc-lab/.env.wazuh01 quyền 600 root.
#   3. Render configs/wazuh01-os/sudoers.d/soc-lab.tmpl với WAZUH_ADMIN_USER (đọc trong .env.wazuh01),
#      kiểm bằng visudo -cf rồi cài /etc/sudoers.d/soc-lab (chỉ NOPASSWD cho các script liệt kê trong file đó).
# KHÔNG áp netplan — bước đó chạy riêng: sudo /opt/soc-lab/scripts/wazuh01/render-netplan.sh --apply
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "cần chạy bằng sudo" >&2; exit 1; }
STAGING="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEST="/opt/soc-lab"

[[ -f "$STAGING/.env.wazuh01" ]] || { echo "thiếu $STAGING/.env.wazuh01" >&2; exit 1; }
[[ -f "$STAGING/configs/wazuh01-os/sudoers.d/soc-lab.tmpl" ]] || { echo "thiếu file sudoers trong staging" >&2; exit 1; }

install -d -o root -g root -m 755 "$DEST"
# Chép cây (configs/, scripts/, tests/) — ghi đè bản cũ
for d in configs scripts tests; do
  [[ -d "$STAGING/$d" ]] || continue
  rm -rf "${DEST:?}/$d"
  cp -r "$STAGING/$d" "$DEST/$d"
done
chown -R root:root "$DEST"
find "$DEST" -type d -exec chmod 755 {} +
find "$DEST" -type f -exec chmod 644 {} +
find "$DEST" -type f -name '*.sh' -exec chmod 755 {} +
# Bỏ CR nếu file được tạo trên Windows
find "$DEST" -type f \( -name '*.sh' -o -name '*.tmpl' \) -exec sed -i 's/\r$//' {} +

install -o root -g root -m 600 "$STAGING/.env.wazuh01" "$DEST/.env.wazuh01"
sed -i 's/\r$//' "$DEST/.env.wazuh01"

# User được cấp NOPASSWD: lấy từ .env.wazuh01 (sinh từ phần user của WAZUH_SSH_TARGET trong .env trên host)
ADMIN_USER="$(grep -E '^WAZUH_ADMIN_USER=' "$DEST/.env.wazuh01" | tail -n1 | cut -d= -f2- | tr -d '"')"
[[ "$ADMIN_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || { echo "WAZUH_ADMIN_USER thiếu/không hợp lệ trong .env.wazuh01: '$ADMIN_USER'" >&2; exit 1; }
id -u "$ADMIN_USER" >/dev/null 2>&1 || { echo "user $ADMIN_USER không tồn tại trên máy này" >&2; exit 1; }

tmp="$(mktemp)"
sed -e 's/\r$//' -e "s|\${WAZUH_ADMIN_USER}|$ADMIN_USER|g" "$STAGING/configs/wazuh01-os/sudoers.d/soc-lab.tmpl" > "$tmp"
if grep -q '\${' "$tmp"; then echo "sudoers còn biến chưa render" >&2; rm -f "$tmp"; exit 1; fi
visudo -cf "$tmp"
install -o root -g root -m 440 "$tmp" /etc/sudoers.d/soc-lab
rm -f "$tmp"
visudo -c

echo "BOOTSTRAP OK: $DEST (root:root), /etc/sudoers.d/soc-lab (NOPASSWD giới hạn cho $ADMIN_USER)"
ls -la "$DEST"
