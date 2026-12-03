#!/usr/bin/env bash
# configure.sh — T034 + T084 + T085 (chế độ nhanh): cấu hình manager Wazuh trên wazuh01. Chạy bằng root, idempotent,
# KHÔNG cần Internet. Không in bí mật (secret webhook nằm trong ossec.conf 640 root:wazuh và /etc/soc-webhook-mock).
#   - <remote> syslog TCP 514 chỉ từ fw01 (10.10.40.254)
#   - rule/decoder của lab: configs/wazuh/rules/*.xml → /var/ossec/etc/rules/, decoders/*.xml → /var/ossec/etc/decoders/
#   - integration custom-socwebhook (HMAC + retry) tới SOAR_WEBHOOK_URL: khối 1 alert level >= 10; khối 2 rule_id 651,652,100150,100151,100152
#   - active-response firewall-drop (agent 001) + netsh (agent 002), timeout 900 s, chỉ kích hoạt qua API PUT /active-response
#   - SOAR_WEBHOOK_MOCK=1: mock receiver 127.0.0.1:8443 (systemd, Restart=always, bật khi boot)
#   - SOAR_WEBHOOK_URL https:// (2026-11-28): CA tin cậy của webhook $CW/soar-webhook-ca.pem (sync-to-wazuh01.ps1 chép từ
#     file mà SOAR_WEBHOOK_CA trong .env host trỏ tới) → /var/ossec/etc/soar-webhook-ca.pem root:wazuh 640. Thiếu → dừng.
set -euo pipefail
BASE=/opt/soc-lab; ENV_FILE="$BASE/.env.wazuh01"; CW="$BASE/configs/wazuh"; O=/var/ossec/etc/ossec.conf
get_env() { grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
log() { echo "$(date -u +%FT%TZ) configure: $*" | tee -a /var/log/soc-lab/wazuh-configure.log; }
[[ $EUID -eq 0 ]] || { echo "cần root"; exit 1; }
URL="$(get_env SOAR_WEBHOOK_URL)"; SEC="$(get_env SOAR_WEBHOOK_SECRET)"; MOCK="$(get_env SOAR_WEBHOOK_MOCK)"
[[ -n "$URL" && ${#SEC} -ge 32 ]] || { log "thiếu SOAR_WEBHOOK_URL/SOAR_WEBHOOK_SECRET"; exit 1; }
cp -a "$O" "$O.bak-$(date -u +%Y%m%d%H%M%S)"
changed=0

# 1. syslog từ fw01
if ! grep -q '<allowed-ips>10.10.40.254</allowed-ips>' "$O"; then
  python3 - "$O" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read()
blk='''  <remote>
    <connection>syslog</connection>
    <port>514</port>
    <protocol>tcp</protocol>
    <allowed-ips>10.10.40.254</allowed-ips>
    <local_ip>10.10.40.10</local_ip>
  </remote>

'''
i=s.find('  <remote>'); s=s[:i]+blk+s[i:] if i>=0 else s.replace('</ossec_config>', blk+'</ossec_config>',1)
open(p,'w').write(s)
PY
  changed=1; log "thêm <remote> syslog tcp/514 từ 10.10.40.254"
fi

# 1b. vulnerability-detection cần tải feed từ Internet (không có) → chỉ báo lỗi + sinh nhiễu egress; tắt
if grep -qzP '<vulnerability-detection>\s*<enabled>yes</enabled>' "$O"; then
  python3 - "$O" <<'PY'
import re,sys; p=sys.argv[1]; s=open(p).read()
s=re.sub(r'(<vulnerability-detection>\s*<enabled>)yes(</enabled>)', r'\1no\2', s, count=1); open(p,'w').write(s)
PY
  changed=1; log "vulnerability-detection → no (không có Internet)"
fi

# 1c. active-responses.log: đặt <log_format>json</log_format> (decoder ar_log_json cần JSON, không syslog)
# Lịch sử: default Wazuh 4.14.11 không có (hoặc có syslog) cho active-responses.log → decoder ar_log_json không match →
# rule 650/651/652 không trigger. Sau host reboot (2026-12-02) vấn đề nổi lên. Fix: đặt log_format=json.
python3 - "$O" <<'PY'
import re,sys; p=sys.argv[1]; s=open(p).read()
# Tìm localfile entry với active-responses.log, replace/add log_format=json
# Pattern: <localfile> ... <location>/var/ossec/logs/active-responses.log</location> ... </localfile>
pattern_replace = r'(<localfile>\s*)<log_format>syslog</log_format>(\s*<location>/var/ossec/logs/active-responses\.log</location>)'
pattern_add = r'(<localfile>\s*)(<location>/var/ossec/logs/active-responses\.log</location>)'
s_new = s
if re.search(pattern_replace, s):
    s_new = re.sub(pattern_replace, r'\1<log_format>json</log_format>\2', s_new, count=1)
elif re.search(pattern_add, s):
    s_new = re.sub(pattern_add, r'\1<log_format>json</log_format>\n    \2', s_new, count=1)
if s_new != s:
    open(p,'w').write(s_new); print('CHANGED')
PY
[ $? -eq 0 ] && changed=1; log "active-responses.log: log_format=json (decoder ar_log_json)"

# 2. rule + decoder của lab
for d in rules decoders; do
  for f in "$CW/$d"/*.xml; do
    [[ -e "$f" ]] || continue
    dst="/var/ossec/etc/$d/$(basename "$f")"
    if ! cmp -s <(sed 's/\r$//' "$f") "$dst" 2>/dev/null; then sed 's/\r$//' "$f" > "$dst"; chown wazuh:wazuh "$dst"; chmod 660 "$dst"; changed=1; log "cài $d/$(basename "$f")"; fi
  done
done

# 3. integration webhook (HMAC + retry; https → verify chứng chỉ bằng CA riêng của webhook, không tắt verify)
case "$URL" in
  https://*)
    CA_SRC="$CW/soar-webhook-ca.pem"; CA_DST=/var/ossec/etc/soar-webhook-ca.pem
    [[ -s "$CA_SRC" ]] || { log "SOAR_WEBHOOK_URL là https nhưng thiếu $CA_SRC (đặt SOAR_WEBHOOK_CA trong .env host)"; exit 1; }
    openssl x509 -in "$CA_SRC" -noout 2>/dev/null || { log "$CA_SRC không phải chứng chỉ PEM"; exit 1; }
    if ! cmp -s "$CA_SRC" "$CA_DST"; then install -o root -g wazuh -m 640 "$CA_SRC" "$CA_DST"; changed=1; fi
    log "CA webhook: $(openssl x509 -in "$CA_DST" -noout -subject -enddate | xargs)" ;;
  http://127.0.0.1:*|http://localhost:*) ;;
  *) log "SOAR_WEBHOOK_URL phải là https:// (hoặc http://127.0.0.1 cho mock)"; exit 1 ;;
esac
cat > /var/ossec/integrations/custom-socwebhook <<'SH'
#!/bin/sh
exec /var/ossec/framework/python/bin/python3 /var/ossec/integrations/custom-socwebhook.py "$@"
SH
chown root:wazuh /var/ossec/integrations/custom-socwebhook; chmod 750 /var/ossec/integrations/custom-socwebhook
if ! cmp -s "$CW/integrations/custom-socwebhook.py" /var/ossec/integrations/custom-socwebhook.py; then
  install -o root -g wazuh -m 750 "$CW/integrations/custom-socwebhook.py" /var/ossec/integrations/custom-socwebhook.py; changed=1
fi
python3 - "$O" "$URL" "$SEC" <<'PY'
import sys, re; p,url,sec=sys.argv[1:4]; s=open(p).read()
# Khối 1: alert phát hiện (level >= 10). Khối 2 (2026-11-29): kết quả Active Response firewall-drop
# (651/652 chặn/gỡ firewall-drop, 100151/100152 chặn/gỡ netsh, 100150 thất bại vì thiếu srcip — 2026-12-01 thêm netsh) — các rule level 3 nên lọc theo rule_id, không theo level.
blk=f'''  <integration>
    <name>custom-socwebhook</name>
    <hook_url>{url}</hook_url>
    <api_key>{sec}</api_key>
    <level>10</level>
    <alert_format>json</alert_format>
  </integration>
  <integration>
    <name>custom-socwebhook</name>
    <hook_url>{url}</hook_url>
    <api_key>{sec}</api_key>
    <rule_id>651,652,100150,100151,100152</rule_id>
    <alert_format>json</alert_format>
  </integration>
'''
s2=re.sub(r'  <integration>\s*<name>custom-socwebhook</name>.*?</integration>\n', '', s, flags=re.S)
s2=s2.replace('</ossec_config>', blk+'</ossec_config>', 1)
if s2!=s: open(p,'w').write(s2); print('CHANGED')
PY
log "integration custom-socwebhook → ${URL%%\?*} (level >= 10; rule_id 651,652,100150,100151,100152)"
changed=1

# 3b. Active Response (chỉ để SOAR gọi qua PUT /active-response; không <level>/<rules_id>/<rules_group> → không tự
# kích hoạt theo alert nào; execd tự gỡ sau timeout và không chặn trùng nhờ check_keys):
#   firewall-drop → agent 001 web01 (2026-11-29; ar.conf "firewall-drop900")
#   netsh         → agent 002 dc01  (2026-12-01; ar.conf "netsh900"; <command>netsh</command> = netsh.exe có sẵn
#                   trong ossec.conf mặc định của Wazuh — không thêm command/script riêng)
python3 - "$O" <<'PY'
import sys, re; p=sys.argv[1]; s=open(p).read()
ars=[('firewall-drop','001',900), ('netsh','002',900)]
s2=s
for cmd,_,_ in ars:
    s2=re.sub(r'  <active-response>\s*<command>'+re.escape(cmd)+r'</command>.*?</active-response>\n', '', s2, flags=re.S)
blk=''.join(f'''  <active-response>
    <command>{cmd}</command>
    <location>defined-agent</location>
    <agent_id>{agent}</agent_id>
    <timeout>{t}</timeout>
  </active-response>
''' for cmd,agent,t in ars)
s2=s2.replace('</ossec_config>', blk+'</ossec_config>', 1)
if s2!=s: open(p,'w').write(s2); print('CHANGED')
PY
log "active-response: firewall-drop → agent 001, netsh → agent 002, timeout 900 s (chỉ qua API)"

# 4. mock receiver (chỉ khi SOAR_WEBHOOK_MOCK=1)
if [[ "$MOCK" == 1 ]]; then
  install -d -m 700 /etc/soc-webhook-mock
  ( umask 077; printf '%s' "$SEC" > /etc/soc-webhook-mock/secret )
  install -o root -g root -m 755 "$CW/integrations/webhook-mock.py" /usr/local/bin/soc-webhook-mock
  port="$(sed -E 's|^[a-z]+://[^:/]+:?([0-9]*).*|\1|' <<<"$URL")"; port="${port:-80}"
  cat > /etc/systemd/system/soc-webhook-mock.service <<EOF
[Unit]
Description=SOC-LAB mock SOAR webhook receiver (T085) 127.0.0.1:$port
After=network.target
[Service]
DynamicUser=yes
LogsDirectory=soc-webhook-mock
LoadCredential=secret:/etc/soc-webhook-mock/secret
Environment=MOCK_PORT=$port MOCK_OUT=/var/log/soc-webhook-mock/alerts.jsonl
ExecStart=/usr/bin/python3 /usr/local/bin/soc-webhook-mock
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload; systemctl enable --now soc-webhook-mock >/dev/null 2>&1; systemctl restart soc-webhook-mock
  log "mock: $(systemctl is-active soc-webhook-mock) trên 127.0.0.1:$port"
fi

# 5. Restart=always cho dịch vụ Wazuh (ổn định qua đêm)
for s in wazuh-manager wazuh-indexer wazuh-dashboard filebeat; do
  install -d /etc/systemd/system/$s.service.d
  printf '[Service]\nRestart=always\nRestartSec=10\n' > /etc/systemd/system/$s.service.d/20-soc-restart.conf
  systemctl enable $s >/dev/null 2>&1 || true
done
systemctl daemon-reload
/var/ossec/bin/wazuh-analysisd -t >/dev/null 2>&1 || { log "LỖI cú pháp rule/decoder (wazuh-analysisd -t) — xem /var/ossec/logs/ossec.log"; /var/ossec/bin/wazuh-analysisd -t 2>&1 | tail -5; exit 1; }
systemctl restart wazuh-manager
sleep 10
log "wazuh-manager $(systemctl is-active wazuh-manager); remoted 514: $(ss -ltnH 'sport = :514' | awk '{print $4}' | xargs)"
grep -iE 'error|critical' /var/ossec/logs/ossec.log | tail -5 | sed 's/^/  ossec.log: /' || true
log "XONG"
