#!/usr/bin/env bash
# t008-probe.sh — phép thử CHỦ ĐỘNG của T008 (SP1), chạy bằng sudo trong phiên do scripts/host/wazuh01-t008.ps1 mở,
# NGAY SAU `harden-egress.sh --apply`. Kết quả (không bí mật, đã che MAC + IP công khai): ~$SUDO_USER/t008-probe.txt
#
# Bước 0: chờ host (a) xác nhận dead-man bằng SSH MỚI (/tmp/soc-lab-deadman-ok) và (b) kết nối NIC NAT (carrier=1).
# Sau đó: test plan SP1 §6 + kiểm ts-input + đo TCP 80 / UDP 3478 / DNS của tailscaled (luật DIAG).
set -uo pipefail

BASE="/opt/soc-lab"
HE="$BASE/scripts/wazuh01/harden-egress.sh"; REFRESH="$BASE/scripts/wazuh01/tailscaled-egress-refresh.sh"
EC="$BASE/tests/wazuh01/egress-check.sh"
[[ $EUID -eq 0 ]] || { echo "cần sudo"; exit 1; }
get_env() { grep -E "^$1=" "$BASE/.env.wazuh01" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
NAT_IF="$(get_env WAZUH_NAT_IFACE)"; ADMIN="$(get_env WAZUH_ADMIN_USER)"
OUT="$(getent passwd "${SUDO_USER:-$ADMIN}" | cut -d: -f6)/t008-probe.txt"
T0="$(date +%s)"
mask() { sed -E 's/MAC=[0-9a-f:]+/MAC=<masked>/g; s/([0-9a-f]{2}:){5}[0-9a-f]{2}/XX:XX:XX:XX:XX:XX/g; s/(v4a|v6a|GlobalAddr|PublicIP)=[^ ,]+/\1=<masked>/g'; }
sec() { echo; echo "=== $* ($(date -u +%T)Z)"; }
run() { echo "\$ $*"; timeout 70 "$@" 2>&1 | mask | tail -n 6; echo "→ exit=${PIPESTATUS[0]}"; }
online() { tailscale status --json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"].get("Online"))' 2>/dev/null || echo False; }
wait_online() { local t=0; while (( t < ${1:-120} )); do [[ "$(online)" == True ]] && { echo "online sau ${t}s"; return 0; }; sleep 3; t=$((t+3)); done; echo "CHƯA online sau ${1:-120}s"; return 1; }
klog_since() { journalctl -k --since "@$1" --no-pager -o short-iso 2>/dev/null; }

{
echo "### T008 probe — wazuh01 $(date -u +%FT%TZ)"
sec "0. chờ host xác nhận dead-man (SSH mới) + kết nối NIC NAT"
for i in $(seq 1 60); do
  [[ -e /tmp/soc-lab-deadman-ok && "$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null)" == 1 ]] && break; sleep 3
done
echo "deadman-ok: $( [[ -e /tmp/soc-lab-deadman-ok ]] && echo có || echo KHÔNG ) ; carrier $NAT_IF=$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null)"
[[ "$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null)" == 1 ]] || { echo "NIC NAT chưa kết nối — dừng probe"; exit 1; }
TS_START="$(date +%s)"

sec "0b. iptables hỗ trợ -m cgroup (root) + chain ts-* (K2, ghi bởi --apply)"
iptables -m cgroup --help 2>&1 | grep -A3 'cgroup match options' | head -4
sed -n '/ts-\* chains TRƯỚC/,/APPLY xong/p' /var/log/soc-lab/harden.log | tail -n 30

sec "1. egress-check (sau apply, chờ online ≤ 120 s)"
"$EC" --require-online 120; echo "→ egress-check exit=$?"

sec "2. (b) tailscaled online + counter luật cgroup"
wait_online 120
iptables -w -L ufw-soc-tailscaled-out -v -n -x | mask

sec "3. (a) tiến trình KHÁC tailscaled bị chặn (kỳ vọng exit ≠ 0 tất cả)"
run curl -sS -m5 https://example.com -o /dev/null
run curl -sS -m5 --interface "$NAT_IF" https://1.1.1.1 -o /dev/null
run curl -sS -m5 --interface "$NAT_IF" http://1.1.1.1 -o /dev/null
run wget -q -T5 -t1 -O /dev/null http://1.1.1.1
run ping -c2 -W2 1.1.1.1
run apt-get update -o Acquire::Retries=0 -o Acquire::http::Timeout=5 -o Acquire::https::Timeout=5
echo "# tiến trình trong một service khác của system.slice (không phải tailscaled):"
run systemd-run --quiet --wait --pipe -p RuntimeMaxSec=20 curl -sS -m5 --interface "$NAT_IF" https://1.1.1.1 -o /dev/null

sec "4. (a-log) log chặn có giới hạn tốc độ"
L="$(klog_since "$TS_START")"
echo "[UFW EGRESS BLOCK] OUT=$NAT_IF: $(grep -c "\[UFW EGRESS BLOCK\].*OUT=$NAT_IF" <<<"$L") dòng; mẫu:"
grep "\[UFW EGRESS BLOCK\]" <<<"$L" | tail -n 3 | mask
echo "/var/log/ufw.log có prefix: $(grep -c 'UFW EGRESS BLOCK' /var/log/ufw.log 2>/dev/null || echo 0) dòng"

sec "5. (c) forwarding"
sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding

sec "6. IPv6 trên NIC NAT (kỳ vọng thất bại)"
run ping -6 -c2 -W2 -I "$NAT_IF" 2001:4860:4860::8888
ip -6 addr show dev "$NAT_IF" | mask

sec "7. ts-input / tailscale0 input (K2): chỉ 55000,9200 được accept"
{ iptables-save; ip6tables-save; } 2>/dev/null | grep -E '^:ts-|tailscale0' | mask
tailscale debug prefs | python3 -c 'import json,sys; print("NetfilterMode:", json.load(sys.stdin).get("NetfilterMode"))'

sec "8. restart tailscaled → ExecStartPre nạp lại luật cgroup"
i1="$(stat -c %i /sys/fs/cgroup/system.slice/tailscaled.service)"
t=$(date +%s); systemctl restart tailscaled; echo "restart exit=$?"
i2="$(stat -c %i /sys/fs/cgroup/system.slice/tailscaled.service)"; echo "cgroup inode: $i1 → $i2"
"$REFRESH" --check; wait_online 120; echo "(tính từ restart: $(( $(date +%s) - t ))s)"

sec "9. kill -9 tailscaled (Restart=on-failure) → luật vẫn khớp cgroup mới"
systemctl kill -s KILL tailscaled; sleep 5
for i in $(seq 1 20); do systemctl is-active --quiet tailscaled && break; sleep 1; done
echo "tailscaled: $(systemctl is-active tailscaled), inode $(stat -c %i /sys/fs/cgroup/system.slice/tailscaled.service)"
"$REFRESH" --check; wait_online 120

sec "10. ufw reload → chain rỗng (fail-closed) → refresh → PASS"
ufw reload >/dev/null; echo "ufw reload exit=$?"
"$REFRESH" --check; echo "→ check sau reload exit=$? (kỳ vọng 1)"
"$REFRESH"; "$REFRESH" --check; wait_online 120

sec "11. cửa sổ egress (--open-apt 1 phút, tự đóng)"
"$HE" --open-apt --minutes 1 --reason t008-auto-close-test
"$HE" --status
run apt-get update -o Acquire::Retries=0
echo "# chờ timer tự đóng (≤ 100 s)"
for i in $(seq 1 50); do [[ -e /run/soc-lab/egress-window.state ]] || break; sleep 2; done
"$HE" --status
run curl -sS -m5 --interface "$NAT_IF" https://1.1.1.1 -o /dev/null
tail -n 3 /var/log/soc-lab/egress-window.log

sec "12. ĐO TCP 80 / UDP 3478 / DNS của tailscaled (luật DIAG, từ lúc NIC NAT kết nối)"
L="$(klog_since "$TS_START")"
D="$(grep '\[TS EGRESS DIAG\]' <<<"$L")"
echo "tổng dòng DIAG (gói của tailscaled KHÔNG khớp R1/R3, bị DROP): $(grep -c . <<<"$D")"
echo "theo PROTO/DPT:"; grep -oE 'PROTO=[A-Z0-9]+ .*DPT=[0-9]+' <<<"$D" | sed -E 's/PROTO=([A-Z0-9]+) .*DPT=([0-9]+)/\1 \2/' | sort | uniq -c | sort -rn | head
echo "PROTO không có cổng (ICMP...):"; grep -v 'DPT=' <<<"$D" | grep -oE 'PROTO=[A-Z0-9]+' | sort | uniq -c
echo "mẫu:"; tail -n 3 <<<"$D" | mask
echo "# netcheck của tailscaled (udp=true nghĩa là STUN qua R1 hoạt động):"
journalctl -u tailscaled --since "@$TS_START" --no-pager -o cat | grep -E 'netcheck: report:' | tail -n 3 | mask | cut -c1-300
echo "# kết nối control/DERP:"
journalctl -u tailscaled --since "@$TS_START" --no-pager -o cat | grep -E 'controlhttp|port 80|derp.*connected|home is now' | tail -n 6 | mask | cut -c1-220

sec "13. sshd chỉ nghe NIC mgmt"
ss -ltnH 'sport = :22'

sec "14. egress-check cuối (online ≤ 60 s)"
"$EC" --require-online 60; echo "→ egress-check exit=$?"
echo; echo "### xong sau $(( $(date +%s) - T0 ))s"
} > "$OUT" 2>&1
chown "${SUDO_USER:-$ADMIN}:" "$OUT"; chmod 644 "$OUT"
echo "T008 probe xong: $OUT"; grep -E '^(PASS|FAIL) C|### KẾT QUẢ' "$OUT" | tail -n 20
