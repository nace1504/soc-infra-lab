#!/usr/bin/env bash
# render-netplan.sh — sinh /etc/netplan/50-lab.yaml cho wazuh01 từ template + file env (T003).
#
# Dùng:
#   render-netplan.sh [--env FILE] [--no-iface-check]            in bản render ra stdout
#   render-netplan.sh [--env FILE] --check                       so bản render với /etc/netplan/50-lab.yaml (exit 1 nếu khác)
#   sudo render-netplan.sh [--env FILE] --apply                  ghi /etc/netplan/50-lab.yaml, cất các file netplan khác,
#                                                                tắt cấu hình mạng của cloud-init, netplan apply
#   --check cũng FAIL nếu còn file netplan khác hoặc cloud-init chưa bị tắt cấu hình mạng.
#
# File env (mặc định /opt/soc-lab/.env.wazuh01) dạng KEY=VALUE, KHÔNG được `source` (chỉ đọc 5 khoá cần):
#   WAZUH_MGMT_IFACE, WAZUH_NAT_IFACE, WAZUH_NAT_IP, NAT_VMNET_CIDR, NAT_VMNET_GW
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEMPLATE="$REPO_ROOT/configs/wazuh01-os/netplan/50-lab.yaml.tmpl"
ENV_FILE="/opt/soc-lab/.env.wazuh01"
TARGET="/etc/netplan/50-lab.yaml"
BACKUP_DIR="/var/backups/soc-lab/netplan"
CLOUD_NET_CFG="/etc/cloud/cloud.cfg.d/99-soc-lab-disable-network-config.cfg"
MODE="print"
IFACE_CHECK=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) ENV_FILE="$2"; shift 2 ;;
    --check) MODE="check"; shift ;;
    --apply) MODE="apply"; shift ;;
    --no-iface-check) IFACE_CHECK=0; shift ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "Tham số không hợp lệ: $1" >&2; exit 2 ;;
  esac
done

die() { echo "render-netplan: $*" >&2; exit 1; }

[[ -r "$TEMPLATE" ]] || die "không đọc được template $TEMPLATE"
[[ -r "$ENV_FILE" ]] || die "không đọc được file env $ENV_FILE"

# Đọc giá trị một khoá từ file env (dòng cuối cùng thắng), bỏ CR và dấu nháy.
get_env() {
  local key="$1" val
  val="$(grep -E "^${key}=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | tr -d '\r' | sed -e 's/^"//' -e 's/"$//')"
  [[ -n "$val" ]] || die "thiếu $key trong $ENV_FILE"
  printf '%s' "$val"
}

WAZUH_MGMT_IFACE="$(get_env WAZUH_MGMT_IFACE)"
WAZUH_NAT_IFACE="$(get_env WAZUH_NAT_IFACE)"
WAZUH_NAT_IP="$(get_env WAZUH_NAT_IP)"
NAT_VMNET_CIDR="$(get_env NAT_VMNET_CIDR)"
NAT_VMNET_GW="$(get_env NAT_VMNET_GW)"

re_iface='^[a-zA-Z0-9_.-]{1,15}$'
re_ip='^([0-9]{1,3}\.){3}[0-9]{1,3}$'
[[ "$WAZUH_MGMT_IFACE" =~ $re_iface ]] || die "WAZUH_MGMT_IFACE không hợp lệ: $WAZUH_MGMT_IFACE"
[[ "$WAZUH_NAT_IFACE" =~ $re_iface ]] || die "WAZUH_NAT_IFACE không hợp lệ: $WAZUH_NAT_IFACE"
[[ "$WAZUH_MGMT_IFACE" != "$WAZUH_NAT_IFACE" ]] || die "hai NIC trùng tên"
[[ "$WAZUH_NAT_IP" =~ $re_ip ]] || die "WAZUH_NAT_IP không phải IPv4 (không kèm /prefix): $WAZUH_NAT_IP"
[[ "$NAT_VMNET_GW" =~ $re_ip ]] || die "NAT_VMNET_GW không phải IPv4: $NAT_VMNET_GW"
[[ "$NAT_VMNET_CIDR" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/([0-9]{1,2})$ ]] || die "NAT_VMNET_CIDR không hợp lệ: $NAT_VMNET_CIDR"
NAT_VMNET_PREFIX="${NAT_VMNET_CIDR#*/}"
NAT_NET="${NAT_VMNET_CIDR%/*}"
(( NAT_VMNET_PREFIX >= 8 && NAT_VMNET_PREFIX <= 30 )) || die "prefix /$NAT_VMNET_PREFIX ngoài khoảng 8–30"

ip2int() { local IFS=.; read -r a b c d <<<"$1"; echo $(( (a<<24) + (b<<16) + (c<<8) + d )); }
mask=$(( (0xFFFFFFFF << (32 - NAT_VMNET_PREFIX)) & 0xFFFFFFFF ))
in_net() { [[ $(( $(ip2int "$1") & mask )) -eq $(( $(ip2int "$NAT_NET") & mask )) ]]; }
in_net "$WAZUH_NAT_IP" || die "WAZUH_NAT_IP $WAZUH_NAT_IP không thuộc $NAT_VMNET_CIDR"
in_net "$NAT_VMNET_GW" || die "NAT_VMNET_GW $NAT_VMNET_GW không thuộc $NAT_VMNET_CIDR"
[[ "$WAZUH_NAT_IP" != "$NAT_VMNET_GW" ]] || die "WAZUH_NAT_IP trùng gateway"

if (( IFACE_CHECK )); then
  for i in "$WAZUH_MGMT_IFACE" "$WAZUH_NAT_IFACE"; do
    ip link show "$i" >/dev/null 2>&1 || die "NIC $i không tồn tại trên máy này (ip -br link)"
  done
fi

render() {
  sed -e "s|\${WAZUH_MGMT_IFACE}|$WAZUH_MGMT_IFACE|g" \
      -e "s|\${WAZUH_NAT_IFACE}|$WAZUH_NAT_IFACE|g" \
      -e "s|\${WAZUH_NAT_IP}|$WAZUH_NAT_IP|g" \
      -e "s|\${NAT_VMNET_PREFIX}|$NAT_VMNET_PREFIX|g" \
      -e "s|\${NAT_VMNET_GW}|$NAT_VMNET_GW|g" \
      "$TEMPLATE"
}

OUT="$(render)"
if grep -q '\${' <<<"$OUT"; then die "còn biến chưa render: $(grep -o '\${[A-Z_]*}' <<<"$OUT" | sort -u | tr '\n' ' ')"; fi

case "$MODE" in
  print)
    printf '%s\n' "$OUT"
    ;;
  check)
    [[ -r "$TARGET" ]] || { echo "CHECK FAIL: không có $TARGET" >&2; exit 1; }
    shopt -s nullglob
    others=()
    for f in /etc/netplan/*.yaml /etc/netplan/*.yml; do [[ "$f" == "$TARGET" ]] || others+=("$f"); done
    (( ${#others[@]} == 0 )) || { echo "CHECK FAIL: còn file netplan khác: ${others[*]}" >&2; exit 1; }
    if [[ -d /etc/cloud ]] && ! grep -qs 'config: *disabled' "$CLOUD_NET_CFG"; then
      echo "CHECK FAIL: cloud-init chưa tắt cấu hình mạng ($CLOUD_NET_CFG)" >&2; exit 1
    fi
    if diff -u "$TARGET" <(printf '%s\n' "$OUT"); then echo "CHECK PASS: $TARGET khớp template + env"; else echo "CHECK FAIL: $TARGET khác bản render" >&2; exit 1; fi
    ;;
  apply)
    [[ $EUID -eq 0 ]] || die "--apply cần root (sudo)"
    ts="$(date -u +%Y%m%d-%H%M%S)"
    install -d -m 700 "$BACKUP_DIR"
    # Cất mọi file netplan khác (vd. 00-installer-config.yaml) để 50-lab.yaml là cấu hình duy nhất
    shopt -s nullglob
    for f in /etc/netplan/*.yaml /etc/netplan/*.yml; do
      [[ "$f" == "$TARGET" ]] && continue
      mv -v "$f" "$BACKUP_DIR/$(basename "$f").$ts"
    done
    [[ -f "$TARGET" ]] && cp -v "$TARGET" "$BACKUP_DIR/50-lab.yaml.$ts"
    # cloud-init không được sinh lại 50-cloud-init.yaml (DHCP) khi khởi động
    if [[ -d /etc/cloud ]]; then
      install -d -m 755 "$(dirname "$CLOUD_NET_CFG")"
      printf '%s
' '# soc-lab (render-netplan.sh): mạng do /etc/netplan/50-lab.yaml quản lý' 'network: {config: disabled}' > "$CLOUD_NET_CFG"
      chmod 644 "$CLOUD_NET_CFG"
    fi
    umask 077
    printf '%s\n' "$OUT" > "$TARGET"
    chmod 600 "$TARGET"
    netplan generate
    netplan apply
    echo "APPLIED: $TARGET (backup: $BACKUP_DIR/*.$ts)"
    ip -br addr
    ip route
    ;;
esac
