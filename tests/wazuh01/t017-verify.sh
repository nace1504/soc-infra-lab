#!/usr/bin/env bash
# t017-verify.sh — chạy TRÊN wazuh01 trong phiên `ssh -t` do scripts/host/sync-to-wazuh01.ps1 mở (không cờ / -Verify).
#   bash ~/soc-lab-staging/tests/wazuh01/t017-verify.sh sync|verify
# Người dùng nhập mật khẩu sudo MỘT lần (sudo -v). KHÔNG dựa vào NOPASSWD. Không áp gì lên firewall/sshd.
#   sync  : bootstrap-opt.sh (staging → /opt/soc-lab, root:root) + kiểm quyền (T017)
#   verify: như sync + egress-check.sh + harden-egress.sh --status (chỉ đọc)
# Kết quả ghi ~/soc-lab-run/*.txt để host scp về. Mọi lệnh sudo có timeout, stdin=/dev/null (bài học treo 2026-11-25).
# Lý do là file riêng: lệnh nhiều tầng ngoặc gửi qua ssh từ PowerShell 5.1 bị mất dấu " (stat -c "%A %U:%G %n" hỏng).
set -uo pipefail
MODE="${1:-sync}"
[[ "$MODE" == sync || "$MODE" == verify ]] || { echo "dùng: $0 sync|verify"; exit 2; }
OUT="$HOME/soc-lab-run"; rm -rf "$OUT"; mkdir -p "$OUT"; chmod 700 "$OUT"
STAGE="$HOME/soc-lab-staging"
say() { local m; m="$(date -u +%FT%TZ) $*"; echo "$m" >> "$OUT/run.txt"; { echo "$m" > /dev/tty; } 2>/dev/null || echo "$m" >&2; }
T() { local secs="$1" name="$2"; shift 2; say "  … $name (tối đa ${secs}s)"; sudo timeout --kill-after=10 "$secs" "$@" < /dev/null; local r=$?
  if (( r == 124 || r == 137 )); then say "TIMEOUT: $name quá ${secs}s"; fi; return $r; }
rc=0

say "== MODE=$MODE"
sudo -v || { say "sudo -v thất bại"; exit 1; }      # hỏi mật khẩu MỘT lần (tty)
if T 120 bootstrap bash "$STAGE/scripts/wazuh01/bootstrap-opt.sh" > "$OUT/bootstrap.txt" 2>&1; then say "BOOTSTRAP OK"
else say "BOOTSTRAP FAIL (xem bootstrap.txt)"; exit 1; fi

envst="$(sudo stat -c '%A %U:%G %n' /opt/soc-lab/.env.wazuh01 2>&1)"
if [[ "$envst" == "-rw------- root:root /opt/soc-lab/.env.wazuh01" ]]; then say "ENV PASS: $envst"; else say "ENV FAIL: $envst"; rc=1; fi
bad="$(sudo find /opt/soc-lab \( -perm -g+w -o -perm -o+w -o ! -user root -o ! -group root \) -print 2>&1)"
if [[ -z "$bad" ]]; then say "PERM PASS: /opt/soc-lab không có file/thư mục ghi được bởi nhóm/người khác hoặc không thuộc root:root"
else say "PERM FAIL:"; echo "$bad" | sed 's/^/  PERM-BAD /' | tee -a "$OUT/run.txt"; rc=1; fi

if [[ "$MODE" == verify ]]; then
  T 120 egress-check /opt/soc-lab/tests/wazuh01/egress-check.sh > "$OUT/egress-check.txt" 2>&1; ec=$?
  cat "$OUT/egress-check.txt"
  if (( ec == 0 )); then say "EGRESS-CHECK PASS"; else say "EGRESS-CHECK FAIL (exit $ec)"; rc=1; fi
  T 30 "harden --status" /opt/soc-lab/scripts/wazuh01/harden-egress.sh --status > "$OUT/harden-status.txt" 2>&1 || true
fi
say "KẾT THÚC rc=$rc"
exit $rc
