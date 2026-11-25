#!/usr/bin/env bash
# t034-run.sh — chạy TRÊN wazuh01 bằng root (sudo-run.sh / -RunRoot): bootstrap (đưa configs mới vào /opt/soc-lab) rồi
# configure.sh (T034 + T084 + T085). Không cần Internet, không đổi ufw/sshd.
set -uo pipefail
[[ $EUID -eq 0 ]] || { echo "chạy bằng sudo"; exit 1; }
U="${SUDO_USER:?}"; H="$(getent passwd "$U" | cut -d: -f6)"; OUT="$H/soc-lab-run"; rm -rf "$OUT"; install -d -m 700 -o "$U" -g "$U" "$OUT"
timeout 120 bash "$H/soc-lab-staging/scripts/wazuh01/bootstrap-opt.sh" > "$OUT/bootstrap.txt" 2>&1 < /dev/null || { echo "BOOTSTRAP FAIL"; exit 1; }
rm -f "$H/soc-lab-staging/.env.wazuh01"
timeout 300 bash /opt/soc-lab/scripts/wazuh01/configure.sh < /dev/null 2>&1 | tee "$OUT/configure.txt"; rc=${PIPESTATUS[0]}
chown -R "$U:$U" "$OUT"; exit "$rc"
