#!/usr/bin/env bash
# tailscale-join.sh — cài Tailscale (apt chính thức) và join tailnet với tag:wazuh (T005; T017 dùng lại).
# Chạy bằng sudo TRONG cửa sổ provisioning (NIC NAT đang kết nối), auth key đọc từ STDIN (không phải tty):
#   printf '%s' "$LC_TSKEY" | sudo /opt/soc-lab/scripts/wazuh01/tailscale-join.sh
# Khoá KHÔNG được in, KHÔNG ghi ra đĩa, KHÔNG nằm trên dòng lệnh (tailscale up --auth-key=file:/dev/stdin).
# Việc làm:
#   1. Kiểm NIC NAT có carrier + default route.
#   2. Tạm đặt DNS cho NIC NAT = gateway VMnet8 (resolvectl, chỉ runtime; trap tự revert khi thoát).
#   3. Thêm repo apt chính thức pkgs.tailscale.com (keyring + list), cài tailscale, apt-mark hold.
#   4. tailscale up với cờ cố định (không route, không exit node, không SSH, tag:wazuh).
#   5. Ghi kết quả kiểm (không bí mật) vào ~$SUDO_USER/t005-verify.txt.
set -euo pipefail

ENV_FILE="/opt/soc-lab/.env.wazuh01"
die() { echo "tailscale-join: $*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "cần sudo"
[[ ! -t 0 ]] || die "auth key phải đến qua stdin (pipe), không nhập tay trên tty"
[[ -r "$ENV_FILE" ]] || die "thiếu $ENV_FILE (chạy bootstrap-opt.sh trước)"

get_env() { grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
NAT_IF="$(get_env WAZUH_NAT_IFACE)"; NAT_GW="$(get_env NAT_VMNET_GW)"
[[ -n "$NAT_IF" && -n "$NAT_GW" ]] || die "thiếu WAZUH_NAT_IFACE / NAT_VMNET_GW"

# Đọc khoá một lần từ stdin vào biến (không echo)
IFS= read -r TSKEY || true
[[ "$TSKEY" == tskey-auth-* ]] || { unset TSKEY; die "stdin không phải auth key dạng tskey-auth-… (giá trị không in ra)"; }

[[ "$(cat "/sys/class/net/$NAT_IF/carrier" 2>/dev/null)" == 1 ]] || die "$NAT_IF không có carrier — cửa sổ provisioning chưa mở"
ip route | grep -q "^default via $NAT_GW dev $NAT_IF" || die "không có default route qua $NAT_GW dev $NAT_IF"

cleanup() { resolvectl revert "$NAT_IF" 2>/dev/null || true; unset TSKEY; }
trap cleanup EXIT
resolvectl dns "$NAT_IF" "$NAT_GW"
resolvectl domain "$NAT_IF" '~.'

. /etc/os-release
KEYRING=/usr/share/keyrings/tailscale-archive-keyring.gpg
LIST=/etc/apt/sources.list.d/tailscale.list
curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/${VERSION_CODENAME}.noarmor.gpg" -o "$KEYRING"
curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/${VERSION_CODENAME}.tailscale-keyring.list" -o "$LIST"
chmod 644 "$KEYRING" "$LIST"
DEBIAN_FRONTEND=noninteractive apt-get update -o Dir::Etc::sourcelist="$LIST" -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0
DEBIAN_FRONTEND=noninteractive apt-get install -y tailscale
apt-mark hold tailscale
systemctl enable --now tailscaled

printf '%s' "$TSKEY" | tailscale up --auth-key=file:/dev/stdin \
  --hostname=wazuh01 --advertise-tags=tag:wazuh \
  --advertise-routes= --advertise-exit-node=false --accept-routes=false \
  --ssh=false --accept-dns=true --timeout=90s
unset TSKEY

OUT="$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)/t005-verify.txt"
{
  echo "### T005 verify — VM $(date -u +%FT%TZ)"
  echo "\$ tailscale version"; tailscale version
  echo; echo "\$ dpkg -l tailscale | apt-mark showhold"; dpkg-query -W -f='${Package} ${Version} ${Status}\n' tailscale; apt-mark showhold
  echo; echo "\$ apt-cache policy tailscale (nguồn)"; apt-cache policy tailscale | sed -n '1,6p'
  echo; echo "\$ gpg --show-keys keyring (fingerprint)"; gpg --show-keys --with-fingerprint "$KEYRING" 2>/dev/null | sed -n '1,4p'
  echo; echo "\$ tailscale debug prefs (lọc trường cần kiểm)"
  tailscale debug prefs | python3 -c 'import json,sys; p=json.load(sys.stdin); [print(f"{k}: {json.dumps(p.get(k))}") for k in ("WantRunning","Hostname","AdvertiseTags","AdvertiseRoutes","RouteAll","ExitNodeID","ExitNodeIP","RunSSH","CorpDNS","ShieldsUp","OperatorUser")]'
  echo; echo "\$ sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding"; sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding
  echo; echo "\$ tailscale status --json (Self + số peer)"
  tailscale status --json | python3 -c 'import json,sys; s=json.load(sys.stdin); me=s["Self"]; print("BackendState:",s.get("BackendState")); print("MagicDNSSuffix:",s.get("MagicDNSSuffix")); print("Self.DNSName:",me.get("DNSName")); print("Self.Tags:",me.get("Tags")); print("Self.Online:",me.get("Online")); print("Self.TailscaleIPs:",me.get("TailscaleIPs")); print("PrimaryRoutes:",me.get("PrimaryRoutes")); print("Peers:",len(s.get("Peer") or {}))'
  echo; echo "\$ tailscale status"; tailscale status || true
  FQDN="$(tailscale status --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')"
  echo; echo "\$ resolvectl query $FQDN (MagicDNS)"; resolvectl query "$FQDN" || true
  echo; echo "\$ resolvectl status tailscale0 (DNS)"; resolvectl status tailscale0 | grep -E 'DNS (Servers|Domain)|Current DNS' || true
  echo; echo "\$ ip route show table all | grep -E 'tailscale0' (không nhận route lab/subnet)"; ip route show table all | grep tailscale0 || true
} > "$OUT" 2>&1
chown "${SUDO_USER:-root}:" "$OUT"; chmod 644 "$OUT"
echo "T005 JOIN OK — kết quả kiểm: $OUT"
