#!/usr/bin/env bash
# secure.sh — T033: đổi mọi mật khẩu mặc định sang giá trị trong /opt/soc-lab/.env.wazuh01, áp ISM xoá wazuh-alerts-*
# sau 30 ngày, tắt logall_json. Không cần Internet. Chạy bằng root SAU install.sh. KHÔNG in mật khẩu (output của
# wazuh-passwords-tool được che bằng sed trước khi ghi log).
#   sudo secure.sh
set -euo pipefail
BASE=/opt/soc-lab; ENV_FILE="$BASE/.env.wazuh01"; WORK=/root/soc-lab-wazuh; LOGDIR=/var/log/soc-lab
TOOL=/usr/share/wazuh-indexer/plugins/opensearch-security/tools/wazuh-passwords-tool.sh
# Indexer qua IP mgmt (có trong SAN, T031) để --cacert kiểm được TLS; 127.0.0.1 KHÔNG có trong SAN
CA=/etc/wazuh-indexer/certs/root-ca.pem; IDX=https://10.10.40.10:9200; API=https://127.0.0.1:55000
get_env() { grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
log() { echo "$(date -u +%FT%TZ) secure: $*" | tee -a "$LOGDIR/wazuh-secure.log"; }
die() { log "LỖI: $*"; exit 1; }
[[ $EUID -eq 0 ]] || die "cần root"
A_PW="$(get_env INDEXER_ADMIN_PASSWORD)"; K_PW="$(get_env INDEXER_KIBANASERVER_PASSWORD)"
W_PW="$(get_env WAZUH_API_PASSWORD)"; U_PW="$(get_env WAZUH_WUI_PASSWORD)"
for x in "$A_PW" "$K_PW" "$W_PW" "$U_PW"; do
  [[ ${#x} -ge 8 && "$x" =~ [a-z] && "$x" =~ [A-Z] && "$x" =~ [0-9] && "$x" =~ [.*+?-] ]] || die "mật khẩu trong .env.wazuh01 không đạt chính sách Wazuh"
done
mask() { sed -e "s/$(printf '%s' "$A_PW" | sed 's/[.*+?^$/\\[\]-]/\\&/g')/<ADMIN_PW>/g" \
             -e "s/$(printf '%s' "$K_PW" | sed 's/[.*+?^$/\\[\]-]/\\&/g')/<KIBANA_PW>/g" \
             -e "s/$(printf '%s' "$W_PW" | sed 's/[.*+?^$/\\[\]-]/\\&/g')/<API_PW>/g" \
             -e "s/$(printf '%s' "$U_PW" | sed 's/[.*+?^$/\\[\]-]/\\&/g')/<WUI_PW>/g" \
             -e "s/\(password[^:]*: *\)'[^']*'/\1'<redacted>'/Ig"; }
code() { curl -s -o /dev/null -w '%{http_code}' --cacert "$CA" "$@"; }

# Mật khẩu hiện tại (mặc định do installer sinh) trong wazuh-passwords.txt của tar — chỉ đọc vào biến
PWTXT="$(tar -xOf "$WORK/wazuh-install-files.tar" --wildcards '*/wazuh-passwords.txt')"
# Định dạng file: dòng "api_username: 'wazuh'" rồi ngay dưới là "api_password: '...'"
OLD_API_WAZUH="$(grep -A1 -E "api_username: *'wazuh'\s*$" <<<"$PWTXT" | sed -n "s/.*api_password: *'\(.*\)'.*/\1/p" | head -1)"
[[ -n "$OLD_API_WAZUH" ]] || die "không đọc được mật khẩu API wazuh hiện tại trong tar"

# 1. Indexer admin + kibanaserver (tool tự cập nhật keystore filebeat/dashboard trên máy all-in-one)
if [[ "$(code -u "admin:$A_PW" $IDX)" != 200 ]]; then
  log "đổi mật khẩu indexer admin"; bash "$TOOL" -u admin -p "$A_PW" 2>&1 | mask | tail -3 | tee -a "$LOGDIR/wazuh-secure.log"
else log "indexer admin đã dùng mật khẩu .env — bỏ qua"; fi
if [[ "$(code -u "kibanaserver:$K_PW" $IDX)" != 200 ]]; then
  log "đổi mật khẩu kibanaserver"; bash "$TOOL" -u kibanaserver -p "$K_PW" 2>&1 | mask | tail -3 | tee -a "$LOGDIR/wazuh-secure.log"
else log "kibanaserver đã dùng mật khẩu .env — bỏ qua"; fi

# 2. API wazuh + wazuh-wui
api_ok() { [[ "$(curl -sk -o /dev/null -w '%{http_code}' -u "$1:$2" -X POST "$API/security/user/authenticate")" == 200 ]]; }
if ! api_ok wazuh "$W_PW"; then
  log "đổi mật khẩu API wazuh"; bash "$TOOL" -A -au wazuh -ap "$OLD_API_WAZUH" -u wazuh -p "$W_PW" 2>&1 | mask | tail -3 | tee -a "$LOGDIR/wazuh-secure.log"
fi
if ! api_ok wazuh-wui "$U_PW"; then
  log "đổi mật khẩu API wazuh-wui"; bash "$TOOL" -A -au wazuh -ap "$W_PW" -u wazuh-wui -p "$U_PW" 2>&1 | mask | tail -3 | tee -a "$LOGDIR/wazuh-secure.log"
fi
# Dashboard dùng wazuh-wui để gọi API: cập nhật wazuh.yml (dòng password của host mặc định)
WY=/usr/share/wazuh-dashboard/data/wazuh/config/wazuh.yml
if [[ -f "$WY" ]] && ! grep -qF "password: \"$U_PW\"" "$WY"; then
  sed -i -E "s|^(\s*password:\s*).*|\1\"$U_PW\"|" "$WY"; systemctl restart wazuh-dashboard; log "đã cập nhật wazuh.yml (wazuh-wui) + restart dashboard"
fi

# 3. ISM 30 ngày cho wazuh-alerts-*
c="$(curl -s -o /dev/null -w '%{http_code}' --cacert "$CA" -u "admin:$A_PW" -H 'Content-Type: application/json' \
      -X PUT "$IDX/_plugins/_ism/policies/soc-lab-alerts-30d" --data-binary @"$BASE/configs/wazuh/indexer/ism-retention-30d.json")"
[[ "$c" == 201 || "$c" == 409 ]] || die "PUT ISM policy HTTP $c"
log "ISM soc-lab-alerts-30d: HTTP $c (201 tạo mới, 409 đã có)"

# 4. logall_json tắt
O=/var/ossec/etc/ossec.conf
if grep -q '<logall_json>yes</logall_json>' "$O"; then sed -i 's|<logall_json>yes</logall_json>|<logall_json>no</logall_json>|' "$O"; systemctl restart wazuh-manager; log "logall_json → no"; fi

# 5. Kiểm (nghiệm thu T033)
r() { printf '%-48s %s\n' "$1" "$2" | tee -a "$LOGDIR/wazuh-secure.log"; }
r "indexer admin:admin (mặc định)  → kỳ vọng 401" "$(code -u admin:admin $IDX)"
r "indexer admin:<.env>             → kỳ vọng 200" "$(code -u "admin:$A_PW" $IDX)"
r "indexer kibanaserver:kibanaserver → kỳ vọng 401" "$(code -u kibanaserver:kibanaserver $IDX)"
r "API wazuh:wazuh (mặc định)       → kỳ vọng 401" "$(curl -sk -o /dev/null -w '%{http_code}' -u wazuh:wazuh -X POST $API/security/user/authenticate)"
r "API wazuh:<.env>                 → kỳ vọng 200" "$(curl -sk -o /dev/null -w '%{http_code}' -u "wazuh:$W_PW" -X POST $API/security/user/authenticate)"
r "API wazuh-wui:<.env>             → kỳ vọng 200" "$(curl -sk -o /dev/null -w '%{http_code}' -u "wazuh-wui:$U_PW" -X POST $API/security/user/authenticate)"
r "GET ISM policy soc-lab-alerts-30d → kỳ vọng 200" "$(code -u "admin:$A_PW" "$IDX/_plugins/_ism/policies/soc-lab-alerts-30d")"
r "logall_json" "$(grep -o '<logall_json>[a-z]*</logall_json>' "$O" | head -1)"
log "XONG"
