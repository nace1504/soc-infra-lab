#!/usr/bin/env bash
# t013-run.sh — chạy TRÊN wazuh01 trong phiên SSH tương tác do scripts/host/sync-to-wazuh01.ps1 -Apply mở (T013/T014/T017).
# Người dùng nhập mật khẩu sudo MỘT lần (sudo nhớ ~15 phút). Mọi kết quả ghi vào ~/soc-lab-run/ để host scp về.
#   1. bootstrap-opt.sh từ staging → /opt/soc-lab (root:root) + kiểm quyền (T014/T017)
#   2. harden-egress.sh --apply (dead-man 240 s; host xác nhận bằng SSH MỚI chỉ dùng khoá)
#   3. idempotent: iptables-save sau apply #1 == sau apply #2 (--no-deadman) (T014)
#   4. egress-check.sh (C01–C21, không --require-online: NIC NAT đang ngắt) + ufw status verbose
#   5. chờ dead-man kết thúc, in kết quả
set -uo pipefail
# Chạy được cả hai kiểu: người dùng thường (ssh -t, sudo hỏi mật khẩu) hoặc root qua sudo-run.sh (sync-to-wazuh01.ps1
# -RunRoot t013-run.sh -SudoFromEnv …): khi là root, $HOME=/root → lấy home + chủ sở hữu từ SUDO_USER (2026-11-28).
U="${SUDO_USER:-$(id -un)}"; H="$(getent passwd "$U" | cut -d: -f6)"; H="${H:-$HOME}"
OUT="$H/soc-lab-run"; rm -rf "$OUT"; mkdir -p "$OUT"; chmod 700 "$OUT"
STAGE="$H/soc-lab-staging"
trap '[[ $EUID -eq 0 ]] && chown -R "$U:" "$OUT" 2>/dev/null' EXIT
log() { echo "$(date -u +%FT%TZ) $*" | tee -a "$OUT/run.txt"; }
norm() { sudo timeout 30 iptables-save < /dev/null | sed -E '/^#/d; s/\[[0-9]+:[0-9]+\]//'; }
rc=0
# Chống treo (bài học 2026-11-25): mọi lệnh có giới hạn thời gian và stdin=/dev/null — không lệnh nào được đọc tty của
# phiên `ssh -t` (sudo vẫn hỏi mật khẩu qua /dev/tty). Hết giờ → in TIMEOUT + tên bước, dừng.
# Dòng tiến độ ghi thẳng ra /dev/tty (stdout của T thường bị chuyển vào file kết quả)
say() { local m; m="$(date -u +%FT%TZ) $*"; echo "$m" >> "$OUT/run.txt"; { echo "$m" > /dev/tty; } 2>/dev/null || echo "$m" >&2; }
T() { local secs="$1" name="$2"; shift 2; say "  … $name (tối đa ${secs}s)"; sudo timeout --kill-after=10 "$secs" "$@" < /dev/null; local r=$?
  if (( r == 124 || r == 137 )); then say "TIMEOUT: $name quá ${secs}s — đã kill, xem file kết quả của bước này"; fi; return $r; }

log "== 1. bootstrap-opt.sh"
sudo -v || { log "sudo -v thất bại"; exit 1; }   # hỏi mật khẩu MỘT lần ở đây (tty)
if T 120 bootstrap bash "$STAGE/scripts/wazuh01/bootstrap-opt.sh" > "$OUT/bootstrap.txt" 2>&1; then log "BOOTSTRAP OK"; else log "BOOTSTRAP FAIL (xem bootstrap.txt)"; exit 1; fi
log "env: $(sudo stat -c '%A %U:%G %n' /opt/soc-lab/.env.wazuh01)"
bad="$(sudo find /opt/soc-lab \( -perm -g+w -o -perm -o+w -o ! -user root -o ! -group root \) -print)"
if [[ -z "$bad" ]]; then log "PERM PASS: không file/thư mục nào ghi được bởi nhóm/người khác hoặc không thuộc root:root"
else log "PERM FAIL:"; echo "$bad" | tee -a "$OUT/run.txt"; rc=1; fi

log "== 2. harden-egress.sh --apply (dead-man 240 s)"
if T 300 "apply #1" /opt/soc-lab/scripts/wazuh01/harden-egress.sh --apply > "$OUT/apply1.txt" 2>&1; then log "APPLY #1 OK"; else log "APPLY #1 FAIL (xem apply1.txt)"; cat "$OUT/apply1.txt"; exit 1; fi
norm > "$OUT/ipt1.txt"

log "== 3. apply lần 2 (--no-deadman) → so iptables-save"
if T 300 "apply #2" /opt/soc-lab/scripts/wazuh01/harden-egress.sh --apply --no-deadman > "$OUT/apply2.txt" 2>&1; then log "APPLY #2 OK"; else log "APPLY #2 FAIL"; rc=1; fi
norm > "$OUT/ipt2.txt"
if cmp -s "$OUT/ipt1.txt" "$OUT/ipt2.txt"; then log "IDEMPOTENT PASS: iptables-save giống hệt ($(wc -l < "$OUT/ipt1.txt") dòng, bỏ bộ đếm)"
else log "IDEMPOTENT FAIL:"; diff "$OUT/ipt1.txt" "$OUT/ipt2.txt" | head -20 | tee -a "$OUT/run.txt"; rc=1; fi

log "== 4. egress-check + ufw status"
T 120 egress-check /opt/soc-lab/tests/wazuh01/egress-check.sh > "$OUT/egress-check.txt" 2>&1; ec=$?
cat "$OUT/egress-check.txt"; log "egress-check exit=$ec"; (( ec == 0 )) || rc=1
T 60 "ufw status" ufw status verbose > "$OUT/ufw-status.txt" 2>&1; log "ufw status: $(grep -c ' ALLOW ' "$OUT/ufw-status.txt") dòng ALLOW (xem ufw-status.txt)"
grep -iE 'skipping|malformed|error' "$OUT/ufw-status.txt" && { log "CẢNH BÁO: ufw status báo lỗi đọc user.rules"; rc=1; }
sudo timeout 20 sshd -T < /dev/null 2>/dev/null | grep -E '^(passwordauthentication|kbdinteractiveauthentication|listenaddress) ' > "$OUT/sshd-effective.txt"

log "== 5. chờ dead-man (≤ 300 s)"
for _ in $(seq 1 60); do [[ -e /run/soc-lab/deadman.armed ]] || break; sleep 5; done
dm="$(grep 'DEADMAN' /var/log/soc-lab/harden.log | tail -1)"; log "dead-man: ${dm:-không có dòng DEADMAN}"
grep -q 'đã xác nhận bằng SSH mới' <<<"$dm" || { log "DEAD-MAN KHÔNG XÁC NHẬN → cấu hình đã bị hoàn tác"; rc=1; }
cp /var/log/soc-lab/harden.log "$OUT/harden.log" 2>/dev/null
log "KẾT THÚC rc=$rc"
exit $rc
