#!/usr/bin/env bash
# egress-recheck.sh — kiểm lại sau khi sửa lỗi T008 (C08, C09, ufw crash vì ufw.conf non-ASCII, cửa sổ tự đóng),
# chạy bằng sudo NGAY SAU `harden-egress.sh --apply` trong phiên do `wazuh01-t008.ps1 -Recheck` mở.
# Kết quả (không bí mật, đã che MAC): ~$SUDO_USER/egress-recheck.txt. Kỳ vọng cuối: egress-check 17/17 PASS.
set -uo pipefail

BASE="/opt/soc-lab"
HE="$BASE/scripts/wazuh01/harden-egress.sh"; REFRESH="$BASE/scripts/wazuh01/tailscaled-egress-refresh.sh"
EC="$BASE/tests/wazuh01/egress-check.sh"
[[ $EUID -eq 0 ]] || { echo "cần sudo"; exit 1; }
get_env() { grep -E "^$1=" "$BASE/.env.wazuh01" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
NAT_IF="$(get_env WAZUH_NAT_IFACE)"; ADMIN="$(get_env WAZUH_ADMIN_USER)"
OUT="$(getent passwd "${SUDO_USER:-$ADMIN}" | cut -d: -f6)/egress-recheck.txt"
mask() { sed -E 's/MAC=[0-9a-f:]+/MAC=<masked>/g; s/([0-9a-f]{2}:){5}[0-9a-f]{2}/XX:XX:XX:XX:XX:XX/g'; }
sec() { echo; echo "=== $* ($(date -u +%T)Z)"; }
T0="$(date +%s)"

{
echo "### egress-recheck — wazuh01 $(date -u +%FT%TZ)"
sec "0. chờ host xác nhận dead-man (SSH mới) + kết nối NIC NAT"
for i in $(seq 1 60); do
  [[ -e /tmp/soc-lab-deadman-ok && "$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null)" == 1 ]] && break; sleep 3
done
echo "deadman-ok: $( [[ -e /tmp/soc-lab-deadman-ok ]] && echo có || echo KHÔNG ) ; carrier $NAT_IF=$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null)"

sec "1. ufw.conf + /etc/default/ufw chỉ ASCII (ufw ghi lại bằng codec ascii)"
for f in /etc/ufw/ufw.conf /etc/default/ufw; do
  python3 -c "import sys; open(sys.argv[1],'rb').read().decode('ascii')" "$f" && echo "ASCII OK: $f" || echo "NON-ASCII: $f"
done

sec "2. ufw reload (T008: crash UnicodeEncodeError) → chain cgroup rỗng (fail-closed) → refresh → PASS"
ufw reload; echo "→ ufw reload exit=$?"
"$REFRESH" --check; echo "→ check ngay sau reload exit=$? (kỳ vọng 1: chain rỗng)"
"$REFRESH"; "$REFRESH" --check; echo "→ check sau refresh exit=$? (kỳ vọng 0)"

sec "3. cửa sổ tự đóng (1 phút) — phải có CLOSE reason=auto-timeout + xoá state"
"$HE" --open-apt --minutes 1 --reason recheck-auto-close
"$EC" | grep C09
for i in $(seq 1 60); do [[ -e /run/soc-lab/egress-window.state ]] || break; sleep 2; done
"$HE" --status
tail -n 2 /var/log/soc-lab/egress-window.log

sec "4. cửa sổ đóng tay"
"$HE" --open-apt --minutes 5 --reason recheck-manual
"$HE" --close --reason recheck-manual
"$HE" --status | grep -E 'cửa sổ|chain ufw-soc-egress'
tail -n 2 /var/log/soc-lab/egress-window.log

sec "5. dò phụ của tailscaled bị DROP im lặng (Q1/Q2) — không còn [UFW EGRESS BLOCK] tới 80/1900/5351 từ lúc apply"
sleep 20
iptables -w -L ufw-soc-tailscaled-out -v -n -x | mask
L="$(journalctl -k --since "@$T0" --no-pager -o short-iso 2>/dev/null)"
echo "[UFW EGRESS BLOCK] OUT=$NAT_IF tới DPT 80/1900/5351 từ lúc recheck: $(grep "\[UFW EGRESS BLOCK\].*OUT=$NAT_IF" <<<"$L" | grep -cE 'DPT=(80|1900|5351) ')"
echo "[UFW EGRESS BLOCK] OUT=$NAT_IF tổng từ lúc recheck: $(grep -c "\[UFW EGRESS BLOCK\].*OUT=$NAT_IF" <<<"$L")"

sec "6. egress-check cuối (online ≤ 120 s) — kỳ vọng 17/17 PASS"
"$EC" --require-online 120; echo "→ egress-check exit=$?"
echo; echo "### xong sau $(( $(date +%s) - T0 ))s"
} > "$OUT" 2>&1
chown "${SUDO_USER:-$ADMIN}:" "$OUT"; chmod 644 "$OUT"
echo "egress-recheck xong: $OUT"; grep -E '^(PASS|FAIL) C|### KẾT QUẢ' "$OUT" | tail -n 17
