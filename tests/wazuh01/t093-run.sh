#!/usr/bin/env bash
# t093-run.sh — chạy TRÊN wazuh01 bằng root (sudo-run.sh): bootstrap, tạo/cập nhật user Indexer `soar` CHỈ ĐỌC (role readall)
# với SOAR_API_PASSWORD trong .env.wazuh01, kiểm đọc wazuh-alerts-* được + ghi bị cấm, chép root CA ra home để host lấy.
set -uo pipefail
[[ $EUID -eq 0 ]] || { echo "chạy bằng sudo"; exit 1; }
U="${SUDO_USER:?}"; H="$(getent passwd "$U" | cut -d: -f6)"; OUT="$H/soc-lab-run"; rm -rf "$OUT"; install -d -m 700 -o "$U" -g "$U" "$OUT"
timeout 120 bash "$H/soc-lab-staging/scripts/wazuh01/bootstrap-opt.sh" > "$OUT/bootstrap.txt" 2>&1 < /dev/null || { echo "BOOTSTRAP FAIL"; exit 1; }
rm -f "$H/soc-lab-staging/.env.wazuh01"
E=/opt/soc-lab/.env.wazuh01; get_env() { grep -E "^$1=" "$E" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
A="$(get_env INDEXER_ADMIN_PASSWORD)"; S="$(get_env SOAR_API_PASSWORD)"
[[ ${#S} -ge 12 ]] || { echo "thiếu SOAR_API_PASSWORD"; exit 1; }
CA=/etc/wazuh-indexer/certs/root-ca.pem; IDX=https://10.10.40.10:9200
api() { curl -s -o "$OUT/api.json" -w '%{http_code}' --cacert "$CA" -u "admin:$A" -H 'Content-Type: application/json' -X PUT "$IDX/_plugins/_security/api/$1" --data-binary @-; }
# role riêng (readall là reserved, không gán được qua API): chỉ đọc/tìm wazuh-alerts-*
c="$(api roles/soar_read <<<'{"cluster_permissions":["cluster_composite_ops_ro"],"index_permissions":[{"index_patterns":["wazuh-alerts-*"],"allowed_actions":["read","indices:admin/mappings/get"]}]}')"; echo "PUT roles/soar_read → HTTP $c"
body="$(python3 -c 'import json,sys; print(json.dumps({"password":sys.argv[1],"backend_roles":[],"attributes":{"purpose":"SOAR pull alerts read-only"}}))' "$S")"
c="$(api internalusers/soar <<<"$body")"; echo "PUT internalusers/soar → HTTP $c ($(head -c 100 "$OUT/api.json"))"
c="$(api rolesmapping/soar_read <<<'{"users":["soar"]}')"; echo "PUT rolesmapping/soar_read → HTTP $c"
sleep 2
r="$(curl -s -o /dev/null -w '%{http_code}' --cacert "$CA" -u "soar:$S" "$IDX/wazuh-alerts-*/_search?size=1")"
w="$(curl -s -o /dev/null -w '%{http_code}' --cacert "$CA" -u "soar:$S" -H 'Content-Type: application/json' -X POST "$IDX/wazuh-alerts-soc-test/_doc" -d '{"x":1}')"
n="$(curl -s --cacert "$CA" -u "soar:$S" "$IDX/wazuh-alerts-*/_count" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("count"))')"
echo "soar đọc wazuh-alerts-* → HTTP $r (kỳ vọng 200); số alert: $n"
echo "soar GHI → HTTP $w (kỳ vọng 403)"
install -o "$U" -g "$U" -m 644 "$CA" "$OUT/root-ca.pem"
chown -R "$U:$U" "$OUT"
[[ "$r" == 200 && "$w" == 403 ]] && echo "T093 user soar PASS" || { echo "T093 user soar FAIL"; exit 1; }
