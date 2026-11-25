#!/usr/bin/env bash
# t046-run.sh — chạy TRÊN web01 bằng ROOT (sudo), NIC NAT ens33 ĐÃ NỐI bởi host (cửa sổ provisioning web01; wazuh01/ethernet1
# phải ngắt, kali01 tắt). Chế độ nhanh: T046–T050 gộp.
#   1. cửa sổ: DHCP trên ens33, default route TẠM qua NAT, DNS gateway NAT — trap LUÔN gỡ (netplan apply)
#   2. Nginx + libnginx-mod-http-modsecurity + modsecurity-crs (CRS mặc định, SecRuleEngine On) + PHP-FPM + MariaDB + DVWA
#   3. wazuh-agent (đúng bản manager, WAZUH_VERSION tham số 1) → manager 10.10.40.10; log nginx access/error + modsec audit
#   4. dịch vụ enable + Restart=always; ghi kết quả ~/soc-lab-run/web01-*.txt
set -uo pipefail
[[ $EUID -eq 0 ]] || { echo "cần root"; exit 1; }
WVER="${1:?cần phiên bản wazuh-agent, vd 4.14.1-1}"
U="${SUDO_USER:-nguyen}"; H="$(getent passwd "$U" | cut -d: -f6)"; OUT="$H/soc-lab-run"; install -d -m 700 -o "$U" -g "$U" "$OUT"
LOG="$OUT/web01-t046.txt"; : > "$LOG"; chown "$U:$U" "$LOG"
say() { echo "$(date -u +%FT%TZ) $*" | tee -a "$LOG"; }
NAT=ens33; export DEBIAN_FRONTEND=noninteractive
DBPW="$(head -c 18 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"

close_win() {
  dhclient -r "$NAT" >/dev/null 2>&1 || true; ip addr flush dev "$NAT" 2>/dev/null || true
  resolvectl revert "$NAT" 2>/dev/null || true; netplan apply 2>/dev/null || true
  say "cửa sổ web01 ĐÓNG: default $(ip route show default | head -1); $NAT: $(ip -br addr show $NAT | awk '{print $3}')"
}
trap close_win EXIT

say "== 1. mở cửa sổ (carrier $NAT=$(cat /sys/class/net/$NAT/carrier))"
[[ "$(cat /sys/class/net/$NAT/carrier)" == 1 ]] || { say "NIC NAT chưa nối"; exit 1; }
ip link set "$NAT" up
command -v dhclient >/dev/null || { say "không có dhclient"; exit 1; }
timeout 40 dhclient -1 "$NAT" || { say "DHCP thất bại"; exit 1; }
GW="$(ip route show dev "$NAT" | awk '/default/ {print $3; exit}')"; [[ -n "$GW" ]] || GW=192.168.111.2
# Giữ đường về SOC qua fw01 TRƯỚC khi đổi default: phiên SSH của host (10.10.40.1) đi qua fw01 — nếu trả lời theo default
# mới (NAT) thì bất đối xứng, kết nối bị reset (lần chạy 2026-11-25 20:24Z).
ip route replace 10.10.40.0/24 via 10.10.20.254 dev ens32
ip route del default via 10.10.20.254 2>/dev/null || true
ip route replace default via "$GW" dev "$NAT"
resolvectl dns "$NAT" "$GW"; resolvectl domain "$NAT" '~.'
say "NAT: $(ip -br addr show $NAT | awk '{print $3}') gw $GW"

say "== 2. gói"
timeout 600 apt-get update -q >/dev/null 2>&1 || { say "apt-get update lỗi"; exit 1; }
timeout 1500 apt-get install -y -q nginx libnginx-mod-http-modsecurity modsecurity-crs php-fpm php-mysql php-gd mariadb-server git curl gnupg >> "$LOG.apt" 2>&1 \
  || { say "apt install lỗi (xem web01-t046.txt.apt)"; tail -5 "$LOG.apt"; exit 1; }
say "gói OK: nginx $(dpkg-query -W -f='${Version}' nginx), modsec-nginx $(dpkg-query -W -f='${Version}' libnginx-mod-http-modsecurity), crs $(dpkg-query -W -f='${Version}' modsecurity-crs)"

say "== 3. DVWA"
if [[ ! -d /var/www/dvwa ]]; then timeout 300 git clone -q --depth 1 https://github.com/digininja/DVWA.git /var/www/dvwa || { say "git clone DVWA lỗi"; exit 1; }; fi
cp /var/www/dvwa/config/config.inc.php.dist /var/www/dvwa/config/config.inc.php
sed -i -E "s/^(\\\$_DVWA\[ 'db_password' \] *= *).*/\1'$DBPW';/; s/^(\\\$_DVWA\[ 'db_user' \] *= *).*/\1'dvwa';/; s/^(\\\$_DVWA\[ 'db_server' \] *= *).*/\1'127.0.0.1';/; s/^(\\\$_DVWA\[ 'default_security_level' \] *= *).*/\1'low';/" /var/www/dvwa/config/config.inc.php
chown -R www-data:www-data /var/www/dvwa; chmod 640 /var/www/dvwa/config/config.inc.php
systemctl enable --now mariadb >/dev/null 2>&1
mysql -e "CREATE DATABASE IF NOT EXISTS dvwa; CREATE USER IF NOT EXISTS 'dvwa'@'127.0.0.1' IDENTIFIED BY '$DBPW'; ALTER USER 'dvwa'@'127.0.0.1' IDENTIFIED BY '$DBPW'; GRANT ALL ON dvwa.* TO 'dvwa'@'127.0.0.1'; FLUSH PRIVILEGES;"
PHPV="$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')"
sed -i -E 's/^;?allow_url_include.*/allow_url_include = On/' /etc/php/$PHPV/fpm/php.ini

say "== 4. ModSecurity + CRS + nginx"
install -d /etc/nginx/modsec
CRSSETUP="$(ls /etc/modsecurity/crs/crs-setup.conf 2>/dev/null || ls /usr/share/modsecurity-crs/crs-setup.conf* 2>/dev/null | head -1)"
CRSRULES="$(dirname "$(ls /usr/share/modsecurity-crs/rules/REQUEST-901-INITIALIZATION.conf 2>/dev/null | head -1)")"
[[ -n "$CRSSETUP" && -d "$CRSRULES" ]] || { say "không thấy CRS ($CRSSETUP, $CRSRULES)"; exit 1; }
cat > /etc/nginx/modsec/main.conf <<EOF
# SOC-LAB T047: ModSecurity v3 + OWASP CRS mặc định (không tinh chỉnh). Chặn (403) khi anomaly score vượt ngưỡng mặc định.
SecRuleEngine On
SecRequestBodyAccess On
SecResponseBodyAccess Off
SecRequestBodyLimit 13107200
SecRequestBodyNoFilesLimit 131072
SecAuditEngine RelevantOnly
SecAuditLogRelevantStatus "^(?:5|4(?!04))"
SecAuditLogParts ABIJDEFHZ
SecAuditLogType Serial
SecAuditLogFormat JSON
SecAuditLog /var/log/nginx/modsec_audit.log
SecArgumentSeparator &
SecCookieFormat 0
SecStatusEngine Off
Include $CRSSETUP
Include $CRSRULES/*.conf
EOF
cat > /etc/nginx/sites-available/dvwa <<EOF
server {
    listen 80 default_server;
    server_name _;
    root /var/www/dvwa;
    index index.php;
    modsecurity on;
    modsecurity_rules_file /etc/nginx/modsec/main.conf;
    location / { try_files \$uri \$uri/ =404; }
    location ~ \.php\$ { include snippets/fastcgi-php.conf; fastcgi_pass unix:/run/php/php$PHPV-fpm.sock; }
}
EOF
ln -sf /etc/nginx/sites-available/dvwa /etc/nginx/sites-enabled/dvwa; rm -f /etc/nginx/sites-enabled/default
nginx -t >> "$LOG" 2>&1 || { say "nginx -t lỗi"; tail -5 "$LOG"; exit 1; }
for s in nginx php$PHPV-fpm mariadb; do
  install -d /etc/systemd/system/$s.service.d; printf '[Service]\nRestart=always\nRestartSec=5\n' > /etc/systemd/system/$s.service.d/20-soc-restart.conf
done
systemctl daemon-reload; systemctl enable nginx php$PHPV-fpm mariadb >/dev/null 2>&1; systemctl restart php$PHPV-fpm nginx

say "== 5. wazuh-agent $WVER"
if ! dpkg -s wazuh-agent >/dev/null 2>&1; then
  curl -fsS -m 60 https://packages.wazuh.com/key/GPG-KEY-WAZUH | gpg --dearmor -o /usr/share/keyrings/wazuh.gpg --yes
  echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/4.x/apt/ stable main" > /etc/apt/sources.list.d/wazuh.list
  timeout 300 apt-get update -q >/dev/null 2>&1
  WAZUH_MANAGER=10.10.40.10 WAZUH_AGENT_NAME=web01 timeout 600 apt-get install -y -q "wazuh-agent=$WVER" >> "$LOG.apt" 2>&1 || { say "cài wazuh-agent lỗi"; tail -5 "$LOG.apt"; exit 1; }
fi
apt-mark hold wazuh-agent >/dev/null; sed -i 's/^deb /#deb /' /etc/apt/sources.list.d/wazuh.list
A=/var/ossec/etc/ossec.conf
for lf in "/var/log/nginx/access.log:syslog" "/var/log/nginx/error.log:syslog"; do   # syslog = dòng thô → decoder nginx có sẵn
  f="${lf%%:*}"; fmt="${lf##*:}"
  grep -q "<location>$f</location>" "$A" || sed -i "s|</ossec_config>|  <localfile>\n    <log_format>$fmt</log_format>\n    <location>$f</location>\n  </localfile>\n</ossec_config>|" "$A"
done
install -d /etc/systemd/system/wazuh-agent.service.d; printf '[Service]\nRestart=always\nRestartSec=10\n' > /etc/systemd/system/wazuh-agent.service.d/20-soc-restart.conf
systemctl daemon-reload; systemctl enable wazuh-agent >/dev/null 2>&1; systemctl restart wazuh-agent

say "== 6. kiểm"
sleep 3
say "nginx $(systemctl is-active nginx), php-fpm $(systemctl is-active php$PHPV-fpm), mariadb $(systemctl is-active mariadb), wazuh-agent $(systemctl is-active wazuh-agent)"
say "GET / → $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1/login.php); SQLi thử → $(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1/vulnerabilities/sqli/?id=1%27%20OR%201=1--%20-&Submit=Submit") (kỳ vọng 403)"
chown -R "$U:$U" "$OUT"
say "XONG (cửa sổ sẽ đóng bởi trap)"
