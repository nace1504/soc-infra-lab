#!/usr/bin/env bash
# t008-postboot.sh — T008 bước reboot: chạy KHÔNG cần mật khẩu (user quản trị qua SSH BatchMode) sau khi host
# reboot wazuh01 và kết nối lại NIC NAT. Phần cần root chỉ qua `sudo -n egress-check.sh` (NOPASSWD).
# In ra stdout (host lưu vào evidence, đã che MAC + IP công khai).
set -uo pipefail
NAT_IF="${1:-ens33}"
mask() { sed -E 's/MAC=[0-9a-f:]+/MAC=<masked>/g; s/([0-9a-f]{2}:){5}[0-9a-f]{2}/XX:XX:XX:XX:XX:XX/g; s/(v4a|v6a)=[^ ,]+/\1=<masked>/g'; }
sec() { echo; echo "=== $* ($(date -u +%T)Z)"; }
run() { echo "\$ $*"; timeout 30 "$@" 2>&1 | mask | tail -n 4; echo "→ exit=${PIPESTATUS[0]}"; }
BOOT="$(date -d "$(uptime -s)" +%s)"

echo "### T008 sau reboot — wazuh01 $(date -u +%FT%TZ), boot $(uptime -s) (giờ VM = UTC)"
sec "R1. egress-check sau reboot (chờ online ≤ 120 s)"
sudo -n /opt/soc-lab/tests/wazuh01/egress-check.sh --require-online 120; echo "→ egress-check exit=$?"
sec "R2. (a) tiến trình khác bị chặn (user thường)"
run curl -sS -m5 https://example.com -o /dev/null
run curl -sS -m5 --interface "$NAT_IF" https://1.1.1.1 -o /dev/null
run wget -q -T5 -t1 -O /dev/null http://1.1.1.1
run ping -c2 -W2 1.1.1.1
run /usr/lib/apt/apt-helper download-file http://archive.ubuntu.com/ubuntu/dists/jammy/Release /tmp/t008-release
sec "R3. log chặn từ lúc boot"
L="$(journalctl -k -b --no-pager -o short-iso 2>/dev/null)"
echo "[UFW EGRESS BLOCK] OUT=$NAT_IF: $(grep -c "\[UFW EGRESS BLOCK\].*OUT=$NAT_IF" <<<"$L")"
grep "\[UFW EGRESS BLOCK\]" <<<"$L" | tail -n 2 | mask
D="$(grep '\[TS EGRESS DIAG\]' <<<"$L")"
echo "[TS EGRESS DIAG] từ boot: $(grep -c . <<<"$D") — theo PROTO/DPT:"
grep -oE 'PROTO=[A-Z0-9]+ .*DPT=[0-9]+' <<<"$D" | sed -E 's/PROTO=([A-Z0-9]+) .*DPT=([0-9]+)/\1 \2/' | sort | uniq -c | sort -rn | head
sec "R4. (c) forwarding + sshd + tailscale"
sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding
ss -ltnH 'sport = :22'
tailscale status --json | python3 -c 'import json,sys; s=json.load(sys.stdin); print("BackendState:",s["BackendState"],"Online:",s["Self"]["Online"],"Tags:",s["Self"].get("Tags"))'
journalctl -u tailscaled -b --no-pager -o cat | grep -E 'tailscaled-egress-refresh|netcheck: report:' | tail -n 3 | mask | cut -c1-260
systemctl is-active ufw tailscaled ssh
