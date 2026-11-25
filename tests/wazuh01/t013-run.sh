#!/usr/bin/env bash
# t013-run.sh — chạy TRÊN wazuh01 trong phiên SSH tương tác do scripts/host/sync-to-wazuh01.ps1 -Apply mở (T013/T014/T017).
# Người dùng nhập mật khẩu sudo MỘT lần (sudo nhớ ~15 phút). Mọi kết quả ghi vào ~/soc-lab-run/ để host scp về.
#   1. bootstrap-opt.sh từ staging → /opt/soc-lab (root:root) + kiểm quyền (T014/T017)
#   2. harden-egress.sh --apply (dead-man 240 s; host xác nhận bằng SSH MỚI chỉ dùng khoá)
#   3. idempotent: iptables-save sau apply #1 == sau apply #2 (--no-deadman) (T014)
#   4. egress-check.sh (C01–C21, không --require-online: NIC NAT đang ngắt) + ufw status verbose
#   5. chờ dead-man kết thúc, in kết quả
set -uo pipefail
OUT="$HOME/soc-lab-run"; rm -rf "$OUT"; mkdir -p "$OUT"; chmod 700 "$OUT"
STAGE="$HOME/soc-lab-staging"
log() { echo "$(date -u +%FT%TZ) $*" | tee -a "$OUT/run.txt"; }
norm() { sudo iptables-save | sed -E '/^#/d; s/\[[0-9]+:[0-9]+\]//'; }
rc=0

log "== 1. bootstrap-opt.sh"
if sudo bash "$STAGE/scripts/wazuh01/bootstrap-opt.sh" > "$OUT/bootstrap.txt" 2>&1; then log "BOOTSTRAP OK"; else log "BOOTSTRAP FAIL (xem bootstrap.txt)"; exit 1; fi
log "env: $(sudo stat -c '%A %U:%G %n' /opt/soc-lab/.env.wazuh01)"
bad="$(sudo find /opt/soc-lab \( -perm -g+w -o -perm -o+w -o ! -user root -o ! -group root \) -print)"
if [[ -z "$bad" ]]; then log "PERM PASS: không file/thư mục nào ghi được bởi nhóm/người khác hoặc không thuộc root:root"
else log "PERM FAIL:"; echo "$bad" | tee -a "$OUT/run.txt"; rc=1; fi

log "== 2. harden-egress.sh --apply (dead-man 240 s)"
if sudo /opt/soc-lab/scripts/wazuh01/harden-egress.sh --apply > "$OUT/apply1.txt" 2>&1; then log "APPLY #1 OK"; else log "APPLY #1 FAIL (xem apply1.txt)"; cat "$OUT/apply1.txt"; exit 1; fi
norm > "$OUT/ipt1.txt"

log "== 3. apply lần 2 (--no-deadman) → so iptables-save"
if sudo /opt/soc-lab/scripts/wazuh01/harden-egress.sh --apply --no-deadman > "$OUT/apply2.txt" 2>&1; then log "APPLY #2 OK"; else log "APPLY #2 FAIL"; rc=1; fi
norm > "$OUT/ipt2.txt"
if cmp -s "$OUT/ipt1.txt" "$OUT/ipt2.txt"; then log "IDEMPOTENT PASS: iptables-save giống hệt ($(wc -l < "$OUT/ipt1.txt") dòng, bỏ bộ đếm)"
else log "IDEMPOTENT FAIL:"; diff "$OUT/ipt1.txt" "$OUT/ipt2.txt" | head -20 | tee -a "$OUT/run.txt"; rc=1; fi

log "== 4. egress-check + ufw status"
sudo /opt/soc-lab/tests/wazuh01/egress-check.sh > "$OUT/egress-check.txt" 2>&1; ec=$?
cat "$OUT/egress-check.txt"; log "egress-check exit=$ec"; (( ec == 0 )) || rc=1
sudo ufw status verbose > "$OUT/ufw-status.txt" 2>&1; log "ufw status: $(grep -c ' ALLOW ' "$OUT/ufw-status.txt") dòng ALLOW (xem ufw-status.txt)"
grep -iE 'skipping|malformed|error' "$OUT/ufw-status.txt" && { log "CẢNH BÁO: ufw status báo lỗi đọc user.rules"; rc=1; }
sudo sshd -T 2>/dev/null | grep -E '^(passwordauthentication|kbdinteractiveauthentication|listenaddress) ' > "$OUT/sshd-effective.txt"

log "== 5. chờ dead-man (≤ 300 s)"
for _ in $(seq 1 60); do [[ -e /run/soc-lab/deadman.armed ]] || break; sleep 5; done
dm="$(grep 'DEADMAN' /var/log/soc-lab/harden.log | tail -1)"; log "dead-man: ${dm:-không có dòng DEADMAN}"
grep -q 'đã xác nhận bằng SSH mới' <<<"$dm" || { log "DEAD-MAN KHÔNG XÁC NHẬN → cấu hình đã bị hoàn tác"; rc=1; }
cp /var/log/soc-lab/harden.log "$OUT/harden.log" 2>/dev/null
log "KẾT THÚC rc=$rc"
exit $rc
