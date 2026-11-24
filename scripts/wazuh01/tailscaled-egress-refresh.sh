#!/usr/bin/env bash
# tailscaled-egress-refresh.sh — nạp (lại) chain ufw-soc-tailscaled-out: chỉ cgroup system.slice/tailscaled.service
# được gửi ra NIC NAT, chỉ với các luật bật trong configs/wazuh01-os/ufw/tailscaled-egress.conf (T007/T008).
#
# Gọi từ: ExecStartPre=+ của tailscaled (drop-in 10-soc-egress.conf) và harden-egress.sh sau mỗi `ufw enable|reload`.
# Dùng:
#   tailscaled-egress-refresh.sh            nạp chain (atomic iptables-restore --noflush, idempotent)
#   tailscaled-egress-refresh.sh --check    so chain đang chạy với cấu hình + cgroup hiện tại (exit 1 nếu khác/stale)
#   tailscaled-egress-refresh.sh --print    in bản iptables-restore sẽ nạp (không cần root)
#
# Vì sao không để luật cgroup trong before.rules: xt_cgroup gắn với cgroup lúc NẠP luật; cgroup của tailscaled
# chưa có lúc ufw nạp ở boot (→ lỗi nạp, ufw fail-open) và được tạo lại mỗi lần restart (→ luật cũ không khớp).
# Fail-closed: mọi lỗi → exit ≠ 0 → (ExecStartPre) tailscaled không khởi động; chain rỗng = tailscaled bị chặn.
set -euo pipefail

BASE="/opt/soc-lab"
ENV_FILE="${SOC_ENV_FILE:-$BASE/.env.wazuh01}"
CONF="${SOC_TS_EGRESS_CONF:-$BASE/configs/wazuh01-os/ufw/tailscaled-egress.conf}"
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
[[ -r "$CONF" ]] || die "không đọc được $CONF"
get_kv() { grep -E "^$2=" "$1" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
NAT_IF="$(get_kv "$ENV_FILE" WAZUH_NAT_IFACE)"
NAT_GW="$(get_kv "$ENV_FILE" NAT_VMNET_GW)"
RULES="$(get_kv "$CONF" RULES)"
DIAG="$(get_kv "$CONF" DIAG)"
QUIET="$(get_kv "$CONF" QUIET_DROP)"
TS_PORT="$(get_kv /etc/default/tailscaled PORT 2>/dev/null || true)"; TS_PORT="${TS_PORT:-41641}"
[[ "$NAT_IF" =~ ^[a-zA-Z0-9_.-]{1,15}$ ]] || die "WAZUH_NAT_IFACE không hợp lệ: '$NAT_IF'"
[[ "$NAT_GW" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || die "NAT_VMNET_GW không hợp lệ: '$NAT_GW'"
[[ "$TS_PORT" =~ ^[0-9]{1,5}$ ]] || die "PORT trong /etc/default/tailscaled không hợp lệ: '$TS_PORT'"
[[ "$DIAG" == yes || "$DIAG" == no ]] || die "DIAG phải là yes|no"
for r in $RULES; do [[ "$r" =~ ^R[1-6]$ ]] || die "luật không hợp lệ trong RULES: '$r'"; done
for q in $QUIET; do [[ "$q" =~ ^Q[1-2]$ ]] || die "luật không hợp lệ trong QUIET_DROP: '$q'"; done
[[ " $RULES " == *" R3 "* ]] || die "RULES phải có R3 (control plane) — nếu không tailscaled không bao giờ online"

M="-m cgroup --path ${CG_PATH}"
rule_line() {
  case "$1" in
    R1) echo "-A ${CHAIN} ${M} -p udp --sport ${TS_PORT} -m comment --comment \"SOC-LAB R1 tailscaled magicsock\" -j ACCEPT" ;;
    R2) echo "-A ${CHAIN} ${M} -p udp --dport 3478 -m comment --comment \"SOC-LAB R2 tailscaled stun\" -j ACCEPT" ;;
    R3) echo "-A ${CHAIN} ${M} -p tcp --dport 443 -m comment --comment \"SOC-LAB R3 tailscaled control+derp\" -j ACCEPT" ;;
    R4) echo "-A ${CHAIN} ${M} -d ${NAT_GW}/32 -p udp --dport 53 -m comment --comment \"SOC-LAB R4 tailscaled dns gw\" -j ACCEPT" ;;
    R5) echo "-A ${CHAIN} ${M} -d ${NAT_GW}/32 -p tcp --dport 53 -m comment --comment \"SOC-LAB R5 tailscaled dns gw\" -j ACCEPT" ;;
    R6) echo "-A ${CHAIN} ${M} -p tcp --dport 80 -m comment --comment \"SOC-LAB R6 tailscaled http fallback\" -j ACCEPT" ;;
    # Q*: DROP KHÔNG log các gói dò phụ của chính tailscaled (đo ở T008: không cần để online) — tránh
    # [UFW EGRESS BLOCK] giả (rule 100410). Không mở gì thêm; tiến trình khác vẫn bị log + DROP ở [E1].
    Q1) echo "-A ${CHAIN} ${M} -p udp -m multiport --dports 1900,5351 -m comment --comment \"SOC-LAB Q1 tailscaled upnp/nat-pmp probe quiet drop\" -j DROP" ;;
    Q2) echo "-A ${CHAIN} ${M} -p tcp --dport 80 -m comment --comment \"SOC-LAB Q2 tailscaled captive-portal probe quiet drop\" -j DROP" ;;
  esac
}
render() {
  echo "*filter"
  echo ":${CHAIN} - [0:0]"
  for r in $RULES; do rule_line "$r"; done
  if [[ "$DIAG" == yes ]]; then
    echo "-A ${CHAIN} ${M} -m limit --limit 30/min --limit-burst 50 -m comment --comment \"SOC-LAB DIAG\" -j LOG --log-prefix \"[TS EGRESS DIAG] \" --log-level 4"
  fi
  for q in $QUIET; do rule_line "$q"; done
  echo "COMMIT"
}
expected_tags() {
  for r in $RULES; do echo "SOC-LAB $r "; done
  [[ "$DIAG" == yes ]] && echo "SOC-LAB DIAG"
  for q in $QUIET; do echo "SOC-LAB $q "; done
  true
}

if [[ "$MODE" == "print" ]]; then render; exit 0; fi
[[ $EUID -eq 0 ]] || die "cần root"
[[ -d "/sys/fs/cgroup/${CG_PATH}" ]] || die "cgroup /sys/fs/cgroup/${CG_PATH} chưa tồn tại"
iptables -w -n -L "$CHAIN" >/dev/null 2>&1 || die "chain $CHAIN chưa có — ufw chưa nạp before.rules của SOC-LAB (ufw disabled?)"
iptables -w -C ufw-before-output -o "$NAT_IF" -j "$CHAIN" >/dev/null 2>&1 || die "thiếu luật nhảy [E1] -o $NAT_IF -j $CHAIN"
iptables -w -C ufw-before-output -o "$NAT_IF" -j DROP >/dev/null 2>&1 || die "thiếu luật DROP [E1] cho -o $NAT_IF"

current_S() { iptables -w -S "$CHAIN" | grep '^-A ' || true; }
want_n="$(expected_tags | wc -l)"

case "$MODE" in
  apply)
    render | iptables-restore -w --noflush
    n="$(current_S | grep -c . || true)"
    [[ "$n" -eq "$want_n" ]] || die "sau khi nạp chain có $n luật (mong đợi $want_n)"
    install -d -m 755 "$(dirname "$STAMP")"
    stat -c %i "/sys/fs/cgroup/${CG_PATH}" > "$STAMP"
    echo "tailscaled-egress-refresh: OK — $CHAIN = [$RULES] DIAG=$DIAG, cgroup ${CG_PATH} inode $(cat "$STAMP"), ra $NAT_IF"
    ;;
  check)
    cur="$(current_S)"
    n="$(grep -c . <<<"$cur" || true)"
    [[ "$n" -eq "$want_n" ]] || { echo "CHECK FAIL: $CHAIN có $n luật (mong đợi $want_n: [$RULES] DIAG=$DIAG)" >&2; exit 1; }
    while IFS= read -r t; do grep -qF -- "$t" <<<"$cur" || { echo "CHECK FAIL: thiếu luật '${t% }'" >&2; exit 1; }; done < <(expected_tags)
    # iptables -S in --path CÓ dấu nháy (--path "system.slice/...") → khớp cả hai dạng (lỗi C08 ở T008)
    if grep -vE -- "--path \"?${CG_PATH}\"?( |$)" <<<"$cur" | grep -q .; then echo "CHECK FAIL: có luật không giới hạn cgroup ${CG_PATH}" >&2; exit 1; fi
    want="$(stat -c %i "/sys/fs/cgroup/${CG_PATH}")"; got="$(cat "$STAMP" 2>/dev/null || echo none)"
    [[ "$want" == "$got" ]] || { echo "CHECK FAIL: luật nạp cho cgroup inode $got, cgroup hiện tại inode $want (stale)" >&2; exit 1; }
    echo "CHECK PASS: $CHAIN = [$RULES] DIAG=$DIAG, cgroup ${CG_PATH} inode $want khớp lúc nạp"
    ;;
esac
