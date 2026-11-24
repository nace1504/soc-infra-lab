#!/usr/bin/env bash
# t023-finish.sh — T023 bước 10 trên web01 (chạy MỘT lần bằng sudo, phiên SSH tương tác do
# scripts/host/web01-t023-finish.ps1 mở). Không in bí mật.
#  1. Tắt đăng nhập SSH bằng mật khẩu: /etc/ssh/sshd_config.d/10-soc-nopass.conf (đứng TRƯỚC 50-cloud-init.conf
#     → giá trị đầu tiên thắng), `sshd -t` trước khi reload; phiên hiện tại giữ nguyên.
#     Chờ host mở phiên MỚI bằng khoá và tạo /tmp/soc-t023-ok (≤ 120 s); không có → HOÀN TÁC (gỡ drop-in, reload).
#  2. Bật link ens33 (NIC NAT, provisioning) KHÔNG địa chỉ/không DHCP để đọc được carrier qua SSH (SP5/lab-netcheck):
#     /etc/netplan/60-soc-web01-nat.yaml. Cửa sổ provisioning (DHCP, route-metric) làm ở task sau.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "cần sudo"; exit 1; }
NAT_IF="ens33"; NAT_MAC="00:50:56:0a:03:08"
TS="$(date -u +%Y%m%d-%H%M%S)"; BK="/var/backups/soc-lab/t023-$TS"; install -d -m 700 "$BK"
READY=/run/soc-t023.ready; OK=/tmp/soc-t023-ok; rm -f "$READY" "$OK"

echo "=== 0. Hiện trạng (không bí mật)"
grep -hiE '^\s*(PasswordAuthentication|KbdInteractiveAuthentication|PermitRootLogin)' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null | sed 's/^/  /' || true
echo "  sshd -T: $(sshd -T 2>/dev/null | grep -E '^passwordauthentication ' )"
echo "  netplan hiện có:"; ls -l /etc/netplan/ | sed 's/^/    /'
sed -E 's/([0-9a-f]{2}:){5}[0-9a-f]{2}/<mac>/Ig' /etc/netplan/50-cloud-init.yaml | sed 's/^/    /'
[[ "$(cat /sys/class/net/$NAT_IF/address)" == "$NAT_MAC" ]] || { echo "MAC $NAT_IF khác $NAT_MAC — dừng"; exit 1; }

echo "=== 1. Tắt PasswordAuthentication"
cp -a /etc/ssh/sshd_config.d "$BK/"
printf '%s\n' '# /etc/ssh/sshd_config.d/10-soc-nopass.conf — T023 (đứng trước 50-cloud-init.conf: giá trị đầu tiên thắng)' \
  'PasswordAuthentication no' 'KbdInteractiveAuthentication no' > /etc/ssh/sshd_config.d/10-soc-nopass.conf
chmod 644 /etc/ssh/sshd_config.d/10-soc-nopass.conf
if ! sshd -t; then rm -f /etc/ssh/sshd_config.d/10-soc-nopass.conf; echo "sshd -t FAIL — đã gỡ, KHÔNG reload"; exit 1; fi
systemctl reload ssh
echo "  sshd -T sau reload: $(sshd -T | grep -E '^(passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication) ' | tr '\n' ' ')"
date +%s > "$READY"; chmod 644 "$READY"
echo "  chờ host mở phiên MỚI bằng khoá (tạo $OK), tối đa 120 s — phiên này vẫn mở…"
for _ in $(seq 1 60); do [[ -e "$OK" ]] && break; sleep 2; done
if [[ -e "$OK" && "$(stat -c %U "$OK")" == "${SUDO_USER:-nguyen}" ]]; then
  echo "  XÁC NHẬN: phiên mới bằng khoá vào được → giữ cấu hình"
else
  rm -f /etc/ssh/sshd_config.d/10-soc-nopass.conf; systemctl reload ssh
  echo "  KHÔNG có xác nhận → ĐÃ HOÀN TÁC (gỡ 10-soc-nopass.conf, reload)"; exit 1
fi

echo "=== 2. Bật link $NAT_IF (không địa chỉ, không DHCP) để đọc carrier"
[[ -e /etc/netplan/60-soc-web01-nat.yaml ]] && cp -a /etc/netplan/60-soc-web01-nat.yaml "$BK/"
cat > /etc/netplan/60-soc-web01-nat.yaml <<EOF
# /etc/netplan/60-soc-web01-nat.yaml — T023: NIC NAT (VMnet8) chỉ dùng trong cửa sổ provisioning.
# Bật link để đọc carrier qua SSH (lab-netcheck, SP5); KHÔNG địa chỉ, KHÔNG DHCP, KHÔNG route.
network:
  version: 2
  ethernets:
    $NAT_IF:
      match:
        macaddress: "$NAT_MAC"
      set-name: $NAT_IF
      dhcp4: false
      dhcp6: false
      accept-ra: false
      link-local: []
      optional: true
EOF
chmod 600 /etc/netplan/60-soc-web01-nat.yaml
netplan generate
netplan apply
sleep 3
echo "  $(ip -br link show $NAT_IF | sed -E 's/([0-9a-f]{2}:){5}[0-9a-f]{2}/<mac>/')"
echo "  carrier $NAT_IF = $(cat /sys/class/net/$NAT_IF/carrier) (kỳ vọng 0: ethernet1 ngắt)"
echo "  ip -br addr:"; ip -br addr | sed 's/^/    /'; echo "  ip route:"; ip route | sed 's/^/    /'
echo "=== XONG (backup: $BK)"
