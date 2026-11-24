#!/usr/bin/env bash
# tailscaled-egress-refresh.sh — nạp (lại) chain ufw-soc-tailscaled-out: chỉ cgroup system.slice/tailscaled.service
# được gửi ra NIC NAT, và chỉ các luồng tailscaled cần (T007 bản nháp; dùng ở T008/T014).
#
# Gọi từ: ExecStartPre=+ của tailscaled (configs/wazuh01-os/systemd/tailscaled.service.d/10-soc-egress.conf)
#         và harden-egress.sh sau mỗi lần `ufw reload` (reload flush chain này → tailscaled bị chặn tới khi nạp lại).
# Dùng:
#   tailscaled-egress-refresh.sh            nạp chain (atomic, idempotent: chạy N lần cho cùng kết quả)
#   tailscaled-egress-refresh.sh --check    so chain đang chạy với bản mong đợi (exit 1 nếu khác/rỗng)
#   tailscaled-egress-refresh.sh --print    in bản iptables-restore sẽ nạp
#
# Vì sao không để luật cgroup trong before.rules: xt_cgroup gắn với cgroup lúc NẠP luật; cgroup của tailscaled
# chưa có lúc ufw nạp ở boot và được tạo lại (object mới) mỗi lần restart → luật cũ không khớp nữa.
# Fail-closed: mọi lỗi → exit ≠ 0 → (ExecStartPre) tailscaled không khởi động; chain rỗng = tailscaled bị chặn.
set -euo pipefail

ENV_FILE="/opt/soc-lab/.env.wazuh01"
CHAIN="ufw-soc-tailscaled-out"
CG_PATH="system.slice/tailscaled.service"
STAMP="/run/soc-lab/egress-refresh.inode"   # inode cgroup lúc nạp — để --check phát hiện cgroup cũ (stale)
MODE="apply"
case "${1:-}" in
  "") ;;
  --check) MODE="check" ;;
  --print) MODE="print" ;;
  *) echo "Tham số không hợp lệ: $1" >&2; exit 2 ;;
esac

die() { echo "tailscaled-egress-refresh: $*" >&2; exit 1; }
[[ -r "$ENV_FILE" ]] || die "không đọc được $ENV_FILE"
get_env() { grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
NAT_IF="$(get_env WAZUH_NAT_IFACE)"
NAT_GW="$(get_env NAT_VMNET_GW)"
TS_PORT="$(grep -E '^PORT=' /etc/default/tailscaled 2>/dev/null | cut -d= -f2 | tr -d '"' || true)"
TS_PORT="${TS_PORT:-41641}"
[[ "$NAT_IF" =~ ^[a-zA-Z0-9_.-]{1,15}$ ]] || die "WAZUH_NAT_IFACE không hợp lệ: '$NAT_IF'"
[[ "$NAT_GW" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || die "NAT_VMNET_GW không hợp lệ: '$NAT_GW'"
[[ "$TS_PORT" =~ ^[0-9]{1,5}$ ]] || die "PORT trong /etc/default/tailscaled không hợp lệ: '$TS_PORT'"

# Bản mong đợi của chain. Mỗi luật: CHỈ cgroup tailscaled, CHỈ ra NIC NAT (jump [E1] đã lọc -o NAT_IF).
#  R1 UDP sport ${TS_PORT}: socket magicsock — WireGuard tới peer (cổng đích bất kỳ), disco, STUN tới DERP
#  R2 UDP dport 3478:      STUN tới DERP khi magicsock phải đổi cổng nguồn (rebind)
#  R3 TCP dport 443:       control plane (controlplane.tailscale.com, Noise qua HTTPS) + DERP relay (HTTPS)
#  R4/R5 UDP/TCP dport 53 tới gateway VMnet8: chỉ khi CHÍNH tailscaled gửi DNS (vd. dnsfallback); phân giải tên
#        hệ thống đi qua systemd-resolved (cgroup KHÁC) nên vẫn bị chặn — xem SP2 (T009)
#  Không có: TCP 80 (control/captive-portal fallback — chặn + log, T008 kiểm join vẫn được), ICMP (netcheck
#  fallback), NTP (đồng hồ lấy từ fw01 qua NIC mgmt), mọi cổng của tiến trình khác.
render() {
  local m="-m cgroup --path ${CG_PATH}"
  cat <<EOF
*filter
:${CHAIN} - [0:0]
-A ${CHAIN} ${m} -p udp --sport ${TS_PORT} -m comment --comment "SOC-LAB R1 tailscaled wireguard/disco/stun" -j ACCEPT
-A ${CHAIN} ${m} -p udp --dport 3478 -m comment --comment "SOC-LAB R2 tailscaled stun" -j ACCEPT
-A ${CHAIN} ${m} -p tcp --dport 443 -m comment --comment "SOC-LAB R3 tailscaled control+derp" -j ACCEPT
-A ${CHAIN} ${m} -d ${NAT_GW}/32 -p udp --dport 53 -m comment --comment "SOC-LAB R4 tailscaled dns gw" -j ACCEPT
-A ${CHAIN} ${m} -d ${NAT_GW}/32 -p tcp --dport 53 -m comment --comment "SOC-LAB R5 tailscaled dns gw" -j ACCEPT
COMMIT
EOF
}

if [[ "$MODE" == "print" ]]; then render; exit 0; fi
[[ $EUID -eq 0 ]] || die "cần root"
[[ -d "/sys/fs/cgroup/${CG_PATH}" ]] || die "cgroup /sys/fs/cgroup/${CG_PATH} chưa tồn tại"
iptables -w -n -L "$CHAIN" >/dev/null 2>&1 || die "chain $CHAIN chưa có — ufw chưa nạp before.rules của SOC-LAB (ufw disabled?)"
iptables -w -C ufw-before-output -o "$NAT_IF" -j "$CHAIN" 2>/dev/null || die "thiếu luật nhảy [E1] -o $NAT_IF -j $CHAIN trong ufw-before-output"
iptables -w -C ufw-before-output -o "$NAT_IF" -j DROP 2>/dev/null || die "thiếu luật DROP [E1] cho -o $NAT_IF"

current_S() { iptables -w -S "$CHAIN" | grep '^-A ' ; }

case "$MODE" in
  apply)
    render | iptables-restore -w --noflush
    n="$(current_S | wc -l)"
    [[ "$n" -eq 5 ]] || die "sau khi nạp chain có $n luật (mong đợi 5)"
    install -d -m 755 "$(dirname "$STAMP")"
    stat -c %i "/sys/fs/cgroup/${CG_PATH}" > "$STAMP"
    echo "tailscaled-egress-refresh: OK — $CHAIN nạp 5 luật cho cgroup ${CG_PATH} (inode $(stat -c %i "/sys/fs/cgroup/${CG_PATH}")) ra $NAT_IF"
    ;;
  check)
    # So số luật + từng chú thích R1..R5 (iptables -S chuẩn hoá thứ tự tham số nên không so nguyên văn)
    cur="$(current_S)"
    [[ "$(wc -l <<<"$cur")" -eq 5 && -n "$cur" ]] || { echo "CHECK FAIL: $CHAIN có $(grep -c . <<<"$cur") luật (mong đợi 5)" >&2; exit 1; }
    for r in R1 R2 R3 R4 R5; do grep -q "SOC-LAB $r " <<<"$cur" || { echo "CHECK FAIL: thiếu luật $r" >&2; exit 1; }; done
    grep -q -- "--path ${CG_PATH}" <<<"$cur" || { echo "CHECK FAIL: luật không trỏ tới cgroup ${CG_PATH}" >&2; exit 1; }
    # Luật cgroup gắn với object cgroup lúc nạp: nếu tailscaled đã restart mà không qua ExecStartPre → stale
    want="$(stat -c %i "/sys/fs/cgroup/${CG_PATH}")"; got="$(cat "$STAMP" 2>/dev/null || echo none)"
    [[ "$want" == "$got" ]] || { echo "CHECK FAIL: luật nạp cho cgroup inode $got, cgroup hiện tại inode $want (stale — chạy lại refresh)" >&2; exit 1; }
    echo "CHECK PASS: $CHAIN đủ R1–R5 cho cgroup ${CG_PATH} (inode $want, khớp lúc nạp)"
    ;;
esac
