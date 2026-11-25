#!/usr/bin/env bash
# t031-t033-run.sh — chạy TRÊN wazuh01 bằng ROOT trong phiên `ssh -t` (sync-to-wazuh01.ps1 -RunRoot … -Nat):
#   sudo bash ~/soc-lab-staging/tests/wazuh01/t031-t033-run.sh
# Mật khẩu sudo nhập MỘT lần (cả quá trình chạy bằng root — cài Wazuh lâu hơn thời gian sudo nhớ mật khẩu).
#   1. bootstrap-opt.sh (staging → /opt/soc-lab), xoá .env.wazuh01 trong staging (có mật khẩu)
#   2. egress-check trước; NIC NAT phải nối (carrier=1)
#   3. --open-apt (≤ 120 phút) → install.sh (T031 cert + T032 cài) → --close (trap: LUÔN đóng, kể cả khi lỗi)
#   4. secure.sh (T033, không cần Internet) → kiểm SAN (T031) → egress-check sau
# Kết quả: ~/soc-lab-run/*.txt (IP/FQDN tailnet đã che). Không in mật khẩu.
set -uo pipefail
[[ $EUID -eq 0 ]] || { echo "chạy bằng sudo"; exit 1; }
U="${SUDO_USER:?chạy qua sudo}"; H="$(getent passwd "$U" | cut -d: -f6)"
OUT="$H/soc-lab-run"; rm -rf "$OUT"; install -d -m 700 -o "$U" -g "$U" "$OUT"
STAGE="$H/soc-lab-staging"; HE=/opt/soc-lab/scripts/wazuh01/harden-egress.sh; EC=/opt/soc-lab/tests/wazuh01/egress-check.sh
say() { local m; m="$(date -u +%FT%TZ) $*"; echo "$m" >> "$OUT/run.txt"; { echo "$m" > /dev/tty; } 2>/dev/null || echo "$m" >&2; }
T() { local secs="$1" name="$2"; shift 2; say "  … $name (tối đa ${secs}s)"; timeout --kill-after=15 "$secs" "$@" < /dev/null; local r=$?
  if (( r == 124 || r == 137 )); then say "TIMEOUT: $name quá ${secs}s"; fi; return $r; }
fin() { chown -R "$U:$U" "$OUT"; }
rc=0

say "== 1. bootstrap"
T 120 bootstrap bash "$STAGE/scripts/wazuh01/bootstrap-opt.sh" > "$OUT/bootstrap.txt" 2>&1 || { say "BOOTSTRAP FAIL"; fin; exit 1; }
rm -f "$STAGE/.env.wazuh01"; say "BOOTSTRAP OK (đã xoá .env.wazuh01 trong staging)"
get_env() { grep -E "^$1=" /opt/soc-lab/.env.wazuh01 | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
TS_IP="$(get_env WAZUH_TAILNET_IP)"; TS_FQDN="$(get_env WAZUH_TAILNET_FQDN)"; TS_NET="${TS_FQDN#*.}"
mask() { sed -e "s/${TS_IP//./\\.}/<TAILNET_IP>/g" -e "s/${TS_FQDN//./\\.}/<TAILNET_FQDN>/g" -e "s/${TS_NET//./\\.}/<TAILNET>/g"; }

# T018: lần tắt trước bị "halt" không cắt nguồn → vmrun hard powerOff. Ghi lần boot trước dừng ở đâu + fsck lần này.
{ echo "### journalctl -b -1 (30 dòng cuối)"; journalctl -b -1 -n 30 --no-pager -o short-iso 2>&1
  echo "### fsck/EXT4 lần boot này"; journalctl -b 0 -k --no-pager 2>&1 | grep -iE 'EXT4-fs|fsck|recover' | head -5; } > "$OUT/prev-shutdown.txt"
say "== 2. trước khi mở cửa sổ"
NAT_IF="$(get_env WAZUH_NAT_IFACE)"; car="$(cat "/sys/class/net/$NAT_IF/carrier" 2>/dev/null)"
[[ "$car" == 1 ]] || { say "NIC NAT $NAT_IF carrier=$car — host phải nối ethernet1 trước (-Nat)"; fin; exit 1; }
T 200 egress-check "$EC" --require-online 120 > "$OUT/egress-before.txt" 2>&1 || { say "egress-check TRƯỚC FAIL — không mở cửa sổ"; grep '^FAIL' "$OUT/egress-before.txt"; fin; exit 1; }
say "egress-check trước: PASS"

say "== 3. cửa sổ + cài Wazuh (T031/T032)"
close_win() { "$HE" --close --reason T032-end >/dev/null 2>&1 < /dev/null; say "cửa sổ ĐÃ ĐÓNG ($(tail -1 /var/log/soc-lab/egress-window.log | cut -c1-80))"; }
trap 'close_win; fin' EXIT
T 60 open-apt "$HE" --open-apt --minutes 120 --reason T032-wazuh-install > "$OUT/window.txt" 2>&1 || { say "--open-apt FAIL"; cat "$OUT/window.txt"; exit 1; }
T 5400 install.sh bash /opt/soc-lab/scripts/wazuh01/install.sh > "$OUT/install.raw" 2>&1; ir=$?
mask < "$OUT/install.raw" > "$OUT/install.txt"; rm -f "$OUT/install.raw"
tail -15 "$OUT/install.txt"
close_win; trap 'fin' EXIT
(( ir == 0 )) || { say "install.sh FAIL rc=$ir (xem install.txt, /var/log/soc-lab/wazuh-install.log)"; exit 1; }
say "install.sh OK"

say "== 4. T033 secure.sh (không cần Internet)"
T 900 secure.sh bash /opt/soc-lab/scripts/wazuh01/secure.sh > "$OUT/secure.txt" 2>&1; sr=$?
cat "$OUT/secure.txt" | tail -10
(( sr == 0 )) || { say "secure.sh FAIL rc=$sr"; rc=1; }

say "== 5. SAN (T031) + dịch vụ + phiên bản"
{ for c in /etc/wazuh-indexer/certs/wazuh-indexer.pem /var/ossec/api/configuration/ssl/server.crt /etc/wazuh-dashboard/certs/wazuh-dashboard.pem; do
    echo "$c: $(openssl x509 -in "$c" -noout -ext subjectAltName 2>&1 | tail -n +2 | xargs)"
    echo "  verify: $(openssl verify -CAfile /etc/wazuh-indexer/certs/root-ca.pem "$c" 2>&1 | sed 's/.*: //')"
  done
  echo "--- TLS thực tế (SAN cert đang phục vụ)"
  for p in 9200 55000 443; do echo "  :$p $(echo | openssl s_client -connect 10.10.40.10:$p -CAfile /etc/wazuh-indexer/certs/root-ca.pem 2>/dev/null | grep -E 'Verify return code' | xargs)"; done
} | mask > "$OUT/san.txt"
cat "$OUT/san.txt"
need=0; for c in "IP Address:10.10.40.10" "IP Address:<TAILNET_IP>" "DNS:<TAILNET_FQDN>"; do
  n="$(grep -c "$c" "$OUT/san.txt")"; (( n >= 3 )) || need=1; done
(( need == 0 )) && say "T031 SAN PASS (3 cert có đủ IP mgmt, IP tailnet, FQDN tailnet)" || { say "T031 SAN FAIL"; rc=1; }
{ for s in wazuh-indexer wazuh-manager filebeat wazuh-dashboard; do echo "$s $(systemctl is-active $s)"; done; cat /var/log/soc-lab/wazuh-versions.txt 2>/dev/null; apt-mark showhold; } > "$OUT/services.txt"
cat "$OUT/services.txt"

say "== 6. egress-check sau"
T 200 egress-check "$EC" --require-online 120 > "$OUT/egress-after.txt" 2>&1 && say "egress-check sau: PASS" || { say "egress-check sau: FAIL"; grep '^FAIL' "$OUT/egress-after.txt"; rc=1; }
say "KẾT THÚC rc=$rc"
exit $rc
