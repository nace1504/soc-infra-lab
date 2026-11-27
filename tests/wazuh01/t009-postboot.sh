#!/usr/bin/env bash
# t009-postboot.sh — SP2 (T009) sau reboot: KHÔNG cần mật khẩu (user quản trị qua SSH BatchMode).
#   bash t009-postboot.sh <dải log.tailscale.com>
# Đo: thời gian từ boot / từ lúc tailscaled khởi động tới online (không DNS hệ thống), MagicDNS, DNS ngoài bị chặn,
# không có kết nối tới log.tailscale.com (ss, 60 s), egress-check qua sudo -n (NOPASSWD). In ra stdout.
set -uo pipefail
LOGNET="${1:?cần dải IP log.tailscale.com}"
FQDN="${WAZUH_TAILNET_FQDN:-$(tailscale status --json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')}"   # không hardcode tên tailnet (2026-11-28)
mask() { sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}:[0-9]+ \(stun\)/<public-ip>:<port> (stun)/g; s/(v4a|v6a)=[^ ,]+/\1=<masked>/g'; }
sec() { echo; echo "=== $* ($(date -u +%T)Z)"; }
online() { tailscale status --json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"].get("Online"))' 2>/dev/null || echo False; }
dns() { echo "\$ dig $*"; timeout 8 dig +time=2 +tries=1 "$@" 2>&1 | grep -E 'status:|^[^;].*IN|timed out|no servers' | head -3; }

echo "### T009 sau reboot — wazuh01 $(date -u +%FT%TZ)"
sec "R1. thời gian tới online (không DNS hệ thống)"
for _ in $(seq 1 180); do [[ "$(online)" == True ]] && break; sleep 1; done
now=$(date +%s); boot=$(date -d "$(uptime -s)" +%s)
tsstart=$(date -d "$(systemctl show -p ActiveEnterTimestamp --value tailscaled)" +%s 2>/dev/null || echo "$boot")
echo "online=$(online); boot $(uptime -s); tailscaled active $(systemctl show -p ActiveEnterTimestamp --value tailscaled)"
echo "→ đo lúc $(date -u +%T)Z: $(( now - boot ))s từ boot, $(( now - tsstart ))s từ lúc tailscaled active (cận trên — gồm thời gian host chờ SSH)"
echo "TS_NO_LOGS_NO_SUPPORT trong unit: $(systemctl show -p Environment --value tailscaled)"
sec "R2. DNS ra ngoài bị chặn / MagicDNS"
dns example.com
dns @100.100.100.100 example.com
dns @100.100.100.100 "$FQDN"
resolvectl query "$FQDN" 2>&1 | head -1
sec "R3. kết nối tới log.tailscale.com ($LOGNET) — ss mỗi 5 s trong 60 s"
hits=0
for _ in $(seq 1 12); do n=$(ss -tnH state all "dst $LOGNET" 2>/dev/null | grep -c . || true); hits=$((hits+n)); sleep 5; done
echo "tổng số lần thấy socket TCP tới $LOGNET: $hits (kỳ vọng 0)"
echo "dòng JSON logtail phát lại từ boot: $(journalctl -u tailscaled -b --no-pager -o cat 2>/dev/null | grep -c '"logtail":{"client_time"')"
sec "R4. egress-check (online ≤ 120 s) — kỳ vọng 18/18"
sudo -n /opt/soc-lab/tests/wazuh01/egress-check.sh --require-online 120; echo "→ egress-check exit=$?"
