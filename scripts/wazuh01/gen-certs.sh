#!/usr/bin/env bash
# gen-certs.sh — T031: ký lại cert node trong wazuh-install-files.tar (từ `wazuh-install.sh -g`) để SAN đủ cho truy cập
# qua mgmt VÀ tailnet. Giữ nguyên khoá riêng + subject (DN khớp opensearch.yml/nodes_dn mà installer sinh), cùng root CA.
#   sudo gen-certs.sh /root/soc-lab-wazuh/wazuh-install-files.tar
# SAN mỗi cert node: IP:10.10.40.10, IP:${WAZUH_TAILNET_IP}, DNS:${WAZUH_TAILNET_FQDN}, DNS:wazuh01, DNS:<tên node>.
# In SAN để kiểm (người gọi tự che IP/FQDN tailnet khi đưa vào evidence). Không in khoá/mật khẩu.
set -euo pipefail
TAR="${1:?cần đường dẫn wazuh-install-files.tar}"
ENV_FILE=/opt/soc-lab/.env.wazuh01
get_env() { grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
TS_IP="$(get_env WAZUH_TAILNET_IP)"; TS_FQDN="$(get_env WAZUH_TAILNET_FQDN)"
[[ "$TS_IP" =~ ^100\.([0-9]{1,3}\.){2}[0-9]{1,3}$ ]] || { echo "gen-certs: WAZUH_TAILNET_IP thiếu/không phải 100.x" >&2; exit 1; }
[[ "$TS_FQDN" =~ ^[a-z0-9-]+\.[a-z0-9.-]+\.ts\.net$ ]] || { echo "gen-certs: WAZUH_TAILNET_FQDN thiếu/không phải *.ts.net" >&2; exit 1; }
[[ $EUID -eq 0 ]] || { echo "gen-certs: cần root" >&2; exit 1; }

W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT; umask 077
tar -xf "$TAR" -C "$W"
D="$(dirname "$(find "$W" -name root-ca.pem | head -1)")"
[[ -f "$D/root-ca.pem" && -f "$D/root-ca.key" ]] || { echo "gen-certs: tar thiếu root-ca.pem/root-ca.key" >&2; exit 1; }

for n in wazuh-indexer wazuh-server wazuh-dashboard; do
  [[ -f "$D/$n.pem" && -f "$D/$n-key.pem" ]] || { echo "gen-certs: tar thiếu $n.pem/$n-key.pem" >&2; exit 1; }
  subj="$(openssl x509 -in "$D/$n.pem" -noout -subject -nameopt RFC2253 | sed 's/^subject=//')"
  cat > "$W/$n.ext" <<EOF
basicConstraints = CA:FALSE
keyUsage = critical, digitalSignature, nonRepudiation, keyEncipherment
extendedKeyUsage = serverAuth, clientAuth
subjectAltName = IP:10.10.40.10, IP:$TS_IP, DNS:$TS_FQDN, DNS:wazuh01, DNS:$n
EOF
  # CSR từ chính cert cũ: subject giữ nguyên từng byte (thứ tự RDN, mã hoá) — DN phải khớp nodes_dn/admin_dn của installer
  openssl x509 -x509toreq -in "$D/$n.pem" -signkey "$D/$n-key.pem" -out "$W/$n.csr" 2>/dev/null
  openssl x509 -req -in "$W/$n.csr" -CA "$D/root-ca.pem" -CAkey "$D/root-ca.key" -CAcreateserial \
    -days 825 -sha256 -extfile "$W/$n.ext" -out "$W/$n.pem" 2>/dev/null
  openssl verify -CAfile "$D/root-ca.pem" "$W/$n.pem" >/dev/null
  # khoá công khai của cert mới phải khớp khoá riêng cũ (không đổi khoá)
  [[ "$(openssl x509 -in "$W/$n.pem" -noout -pubkey | sha256sum)" == "$(openssl pkey -in "$D/$n-key.pem" -pubout | sha256sum)" ]] \
    || { echo "gen-certs: khoá $n không khớp" >&2; exit 1; }
  [[ "$(openssl x509 -in "$W/$n.pem" -noout -subject -nameopt RFC2253)" == "subject=$subj" ]] \
    || { echo "gen-certs: subject $n bị đổi" >&2; exit 1; }
  cp "$W/$n.pem" "$D/$n.pem"
  echo "$n: subject=$subj"
  echo "  SAN: $(openssl x509 -in "$D/$n.pem" -noout -ext subjectAltName | tail -n +2 | xargs)"
done
cp -a "$TAR" "$TAR.orig-$(date -u +%Y%m%d%H%M%S)"
( cd "$W" && tar -cf "$TAR" "$(basename "$D")" )
chmod 600 "$TAR"
echo "gen-certs: OK — đã ký lại 3 cert node trong $TAR (bản gốc .orig-*)"
