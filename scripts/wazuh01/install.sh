#!/usr/bin/env bash
# install.sh — T032: cài Wazuh all-in-one trên wazuh01 bằng installer chính thức (chế độ từng thành phần, cùng máy),
# dùng cert T031 (gen-certs.sh). CHỈ chạy khi cửa sổ egress đang mở (harden-egress.sh --open-apt): installer tải gói
# từ packages.wazuh.com qua TCP 443. Chạy bằng root; idempotent ở mức "đã cài thì bỏ qua bước cài".
#   sudo install.sh
# Sau cài: heap Indexer 1g (-Xms1g -Xmx1g), Indexer bind 0.0.0.0 (publish 10.10.40.10), API host 0.0.0.0 (mặc định),
# pin bản cài (apt-mark hold), ghi phiên bản vào /var/log/soc-lab/wazuh-versions.txt. Không in mật khẩu.
set -euo pipefail
BASE=/opt/soc-lab; ENV_FILE="$BASE/.env.wazuh01"; CFG="$BASE/configs/wazuh"
WORK=/root/soc-lab-wazuh; LOGDIR=/var/log/soc-lab
get_env() { grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
log() { echo "$(date -u +%FT%TZ) install: $*" | tee -a "$LOGDIR/wazuh-install.log"; }
die() { log "LỖI: $*"; exit 1; }
[[ $EUID -eq 0 ]] || die "cần root"
[[ -e /run/soc-lab/egress-window.state ]] || die "cửa sổ egress chưa mở (harden-egress.sh --open-apt trước)"
install -d -m 700 "$WORK"; install -d -m 755 "$LOGDIR"; cd "$WORK"

# 1. Chọn bản installer: WAZUH_INSTALLER_VERSION trong .env, hoặc bản 4.x mới nhất có trên packages.wazuh.com
v="$(get_env WAZUH_INSTALLER_VERSION || true)"
if [[ -z "$v" ]]; then
  for m in $(seq 40 -1 7); do
    if curl -sfI -m 10 "https://packages.wazuh.com/4.$m/wazuh-install.sh" >/dev/null; then v="4.$m"; break; fi
  done
fi
[[ "$v" =~ ^4\.[0-9]+$ ]] || die "không tìm được installer 4.x (đặt WAZUH_INSTALLER_VERSION)"
log "installer $v"
curl -sSfL -m 120 -o wazuh-install.sh "https://packages.wazuh.com/$v/wazuh-install.sh"
log "wazuh-install.sh sha256=$(sha256sum wazuh-install.sh | cut -d' ' -f1)"

# 2. Cert (T031): sinh tar bằng installer rồi ký lại SAN
if [[ ! -f wazuh-install-files.tar ]]; then
  sed 's/\r$//' "$CFG/certs/config.yml.tmpl" | grep -v '^#' > config.yml
  bash wazuh-install.sh -g >> "$LOGDIR/wazuh-install.log" 2>&1 < /dev/null || die "wazuh-install.sh -g lỗi (xem log)"
  [[ -f wazuh-install-files.tar ]] || die "installer -g không tạo wazuh-install-files.tar"
  bash "$BASE/scripts/wazuh01/gen-certs.sh" "$WORK/wazuh-install-files.tar" | tee "$WORK/gen-certs.out"
else log "đã có wazuh-install-files.tar — dùng lại (không sinh cert mới)"; fi
chmod 600 wazuh-install-files.tar*

# 3. Cài từng thành phần (cùng máy). -i: bỏ kiểm tra phần cứng (4 GB RAM, dưới khuyến nghị của installer)
run() {  # set -e + pipefail: KHÔNG pipe trực tiếp (grep không khớp sẽ làm thoát ngang) — ghi log rồi mới lọc
  log "== $*"; local rc=0 start; start="$(wc -l < "$LOGDIR/wazuh-install.log")"
  bash wazuh-install.sh "$@" -i >> "$LOGDIR/wazuh-install.log" 2>&1 < /dev/null || rc=$?
  tail -n +"$((start + 1))" "$LOGDIR/wazuh-install.log" | grep -E 'INFO|ERROR|WARN' | tail -8 || true
  (( rc == 0 )) || die "wazuh-install.sh $1 rc=$rc (xem $LOGDIR/wazuh-install.log)"; }
dpkg -s wazuh-indexer >/dev/null 2>&1   || run --wazuh-indexer wazuh-indexer
curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:9200 | grep -q 401 || run --start-cluster
dpkg -s wazuh-manager >/dev/null 2>&1   || run --wazuh-server wazuh-server
dpkg -s wazuh-dashboard >/dev/null 2>&1 || run --wazuh-dashboard wazuh-dashboard

# 4. Hậu cấu hình theo T032
J=/etc/wazuh-indexer/jvm.options; Y=/etc/wazuh-indexer/opensearch.yml
sed -i -E 's/^-Xms[0-9]+[gGmM]$/-Xms1g/; s/^-Xmx[0-9]+[gGmM]$/-Xmx1g/' "$J"
sed -i -E 's/^network\.host:.*/network.host: "0.0.0.0"/' "$Y"
grep -q '^network.publish_host:' "$Y" || echo 'network.publish_host: "10.10.40.10"' >> "$Y"
systemctl restart wazuh-indexer
for _ in $(seq 1 60); do curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:9200 | grep -q 401 && break; sleep 5; done
log "heap: $(grep -E '^-Xm[sx]' "$J" | xargs); $(grep -E '^network\.(host|publish_host):' "$Y" | xargs)"
# API dùng cert wazuh-server (đã ký lại SAN ở T031) thay cert tự ký mặc định của Wazuh API → SOAR kiểm TLS bằng root CA
S=/var/ossec/api/configuration/ssl; FB=/etc/filebeat/certs
if [[ -f "$FB/wazuh-server.pem" && -f "$FB/wazuh-server-key.pem" ]] && ! cmp -s "$FB/wazuh-server.pem" "$S/server.crt"; then
  cp -a "$S/server.crt" "$S/server.crt.orig" 2>/dev/null || true; cp -a "$S/server.key" "$S/server.key.orig" 2>/dev/null || true
  install -o wazuh -g wazuh -m 400 "$FB/wazuh-server.pem" "$S/server.crt"
  install -o wazuh -g wazuh -m 400 "$FB/wazuh-server-key.pem" "$S/server.key"
  systemctl restart wazuh-manager; log "API: thay cert bằng wazuh-server.pem (SAN T031) + restart wazuh-manager"
fi
for _ in $(seq 1 30); do curl -sk -o /dev/null https://127.0.0.1:55000 && break; sleep 5; done
if grep -qE '^\s*host:' /var/ossec/api/configuration/api.yaml 2>/dev/null; then log "api.yaml: $(grep -E '^\s*host:' /var/ossec/api/configuration/api.yaml | head -1 | xargs)"
else log "api.yaml: không đặt host → mặc định của Wazuh API (0.0.0.0)"; fi

# 5. Pin + ghi phiên bản; tắt repo Wazuh để apt-get update ngoài cửa sổ không gọi ra ngoài
apt-mark hold wazuh-indexer wazuh-manager wazuh-dashboard filebeat >/dev/null
if [[ -f /etc/apt/sources.list.d/wazuh.list ]]; then sed -i 's/^deb /#deb /' /etc/apt/sources.list.d/wazuh.list; fi
dpkg-query -W -f='${Package} ${Version}\n' wazuh-indexer wazuh-manager wazuh-dashboard filebeat | tee "$LOGDIR/wazuh-versions.txt"
for s in wazuh-indexer wazuh-manager filebeat wazuh-dashboard; do log "$s: $(systemctl is-active "$s")"; done
log "XONG"
