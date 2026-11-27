#!/usr/bin/env bash
# t009-probe.sh — SP2 (T009): tailscaled khi KHÔNG có DNS hệ thống ra ngoài + tắt logtail + MagicDNS.
# Chạy bằng sudo trong phiên do scripts/host/wazuh01-t009.ps1 mở (NIC NAT đã cắm, bộ lọc egress đã áp từ T008).
#   sudo t009-probe.sh <dải-log.tailscale.com, vd. 199.165.136.0/24>
# Kết quả (không bí mật; che IP công khai): ~$SUDO_USER/t009-probe.txt
# Đếm gói tới log.tailscale.com bằng luật CHỈ ĐẾM (không -j) chèn đầu chain cgroup: không đổi hành vi lọc; chain được
# nạp lại (xoá luật đếm) mỗi lần tailscaled khởi động, nên chèn lại sau mỗi restart.
set -uo pipefail

LOGNET="${1:?cần dải IP của log.tailscale.com}"
[[ "$LOGNET" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$ ]] || { echo "dải không hợp lệ: $LOGNET"; exit 2; }
BASE="/opt/soc-lab"; HE="$BASE/scripts/wazuh01/harden-egress.sh"; EC="$BASE/tests/wazuh01/egress-check.sh"
CHAIN="ufw-soc-tailscaled-out"
[[ $EUID -eq 0 ]] || { echo "cần sudo"; exit 1; }
get_env() { grep -E "^$1=" "$BASE/.env.wazuh01" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
NAT_IF="$(get_env WAZUH_NAT_IFACE)"; ADMIN="$(get_env WAZUH_ADMIN_USER)"
OUT="$(getent passwd "${SUDO_USER:-$ADMIN}" | cut -d: -f6)/t009-probe.txt"
FQDN="$(get_env WAZUH_TAILNET_FQDN)"; [[ -n "$FQDN" ]] || { echo "thiếu WAZUH_TAILNET_FQDN trong .env.wazuh01"; exit 1; }   # không hardcode (2026-11-28)
mask() { sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}:[0-9]+ \(stun\)/<public-ip>:<port> (stun)/g; s/(v4a|v6a)=[^ ,]+/\1=<masked>/g; s/MAC=[0-9a-f:]+/MAC=<masked>/g'; }
sec() { echo; echo "=== $* ($(date -u +%T)Z)"; }
online() { tailscale status --json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"].get("Online"))' 2>/dev/null || echo False; }
# Thời gian tới online (giây) tính từ $1 (epoch); tối đa 180 s
time_to_online() { local t0="$1"; for _ in $(seq 1 180); do [[ "$(online)" == True ]] && { echo $(( $(date +%s) - t0 )); return 0; }; sleep 1; done; echo ">180"; return 1; }
count_add() { iptables -w -I "$CHAIN" 1 -d "$LOGNET" -p tcp --dport 443 -m comment --comment "T009 dem log.tailscale.com" 2>/dev/null; }
count_get() { iptables -w -L "$CHAIN" -v -n -x 2>/dev/null | awk '/T009 dem log.tailscale.com/ {print $1; f=1} END {if(!f) print "n/a"}'; }
count_del() { while iptables -w -D "$CHAIN" -d "$LOGNET" -p tcp --dport 443 -m comment --comment "T009 dem log.tailscale.com" 2>/dev/null; do :; done; }
dns() { echo "\$ dig $*"; timeout 8 dig +time=2 +tries=1 "$@" 2>&1 | grep -E 'status:|^[^;].*IN|timed out|no servers|connection refused' | head -4 | mask; }

{
echo "### T009 probe (SP2) — wazuh01 $(date -u +%FT%TZ); dải log.tailscale.com đếm: $LOGNET"
sec "0. NIC NAT + trạng thái DNS hệ thống"
echo "carrier $NAT_IF=$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null)"
echo "tailscaled lúc bắt đầu probe: $(tailscale status --json 2>/dev/null | python3 -c 'import json,sys; s=json.load(sys.stdin); print(s["BackendState"], "Online="+str(s["Self"]["Online"]))') (boot khi NIC NAT ngắt → NoState/logged out tới khi tới được control)"
t0=$(date +%s); r="$(time_to_online "$t0")"
echo "online lúc $(date -u +%T)Z (chờ ${r}s tính từ đầu probe; so với giờ cắm NIC trong host-run.txt = kịch bản lab-up sau boot với NIC ngắt)"
resolvectl status --no-pager | grep -E '^Link|DNS Servers|DNS Domain|Current DNS' | mask

sec "1. DNS ra ngoài KHÔNG được (kỳ vọng thất bại tất cả)"
dns example.com                      # qua stub 127.0.0.53 → systemd-resolved → 10.10.40.254 (chưa tồn tại)
dns @10.10.40.254 example.com        # fw01 chưa dựng
dns @192.168.111.2 example.com       # gateway VMnet8 — bị bộ lọc egress chặn
dns @1.1.1.1 example.com             # DNS công cộng — bị chặn
echo "# MagicDNS forwarder của tailscaled (100.100.100.100) với tên NGOÀI tailnet — nếu trả lời được = kênh DNS qua tailscaled:"
dns @100.100.100.100 example.com

sec "2. Mốc: logtail ĐANG BẬT — đếm gói tới log.tailscale.com trong 120 s"
echo "Environment tailscaled: $(systemctl show -p Environment --value tailscaled)"
count_del; count_add; sleep 120
echo "gói tới $LOGNET:443 trong 120 s (logtail bật): $(count_get)"
count_del

sec "3. Cài drop-in 20-soc-nologs (TS_NO_LOGS_NO_SUPPORT=true) + restart"
"$HE" --install-tailscaled-dropins
declare -a TIMES
for n in 1 2 3; do
  t0=$(date +%s); systemctl restart tailscaled; count_add
  r="$(time_to_online "$t0")"; TIMES+=("restart#$n=${r}s")
  echo "restart #$n → online sau ${r}s; env: $(tr '\0' '\n' < /proc/$(systemctl show -p MainPID --value tailscaled)/environ | grep -c '^TS_NO_LOGS_NO_SUPPORT=true') (1 = có TS_NO_LOGS_NO_SUPPORT)"
  sleep 40; echo "  gói tới $LOGNET:443 từ restart (≈ $(( $(date +%s) - t0 ))s): $(count_get)"; count_del
done
for n in 1 2; do
  t0=$(date +%s); systemctl kill -s KILL tailscaled
  for _ in $(seq 1 30); do systemctl is-active --quiet tailscaled && break; sleep 1; done; count_add
  r="$(time_to_online "$t0")"; TIMES+=("kill9#$n=${r}s")
  echo "kill -9 #$n → active lại + online sau ${r}s (Restart=on-failure)"
  sleep 40; echo "  gói tới $LOGNET:443 từ kill (≈ $(( $(date +%s) - t0 ))s): $(count_get)"; count_del
done
echo "TÓM TẮT thời gian online: ${TIMES[*]}"

sec "4. Thông điệp logtail/DNS của tailscaled từ lần restart đầu (che IP công khai)"
journalctl -u tailscaled --since "-6min" --no-pager -o cat | grep -iE 'logtail|logpolicy|no.logs|dnsfallback|bootstrap|DialPlan|dial plan' | grep -v '"logtail":{"client_time"' | tail -n 12 | mask | cut -c1-220
echo "dòng JSON logtail phát lại trong 6 phút: $(journalctl -u tailscaled --since '-6min' --no-pager -o cat | grep -c '"logtail":{"client_time"')"

sec "5. MagicDNS cho tên của chính wazuh01"
resolvectl query "$FQDN" 2>&1 | head -2
dns @100.100.100.100 "$FQDN"
getent hosts wazuh01 || echo "getent hosts wazuh01: không phân giải (search domain)"
dns @100.100.100.100 -x "$(tailscale ip -4 2>/dev/null | head -1)"
echo "# Tên thiết bị tag:soar: chưa có thiết bị → để T006 (dig @100.100.100.100 <soar>.${FQDN#wazuh01.})"
dns @100.100.100.100 soar-test.${FQDN#wazuh01.}

sec "6. egress-check (online ≤ 60 s) — kỳ vọng 18/18 PASS"
"$EC" --require-online 60; echo "→ egress-check exit=$?"
} > "$OUT" 2>&1
count_del
chown "${SUDO_USER:-$ADMIN}:" "$OUT"; chmod 644 "$OUT"
echo "T009 probe xong: $OUT"; grep -E 'TÓM TẮT|gói tới|### KẾT QUẢ|status:' "$OUT" | tail -n 20
