#!/usr/bin/env bash
# harden-egress.sh — áp và vận hành bộ lọc egress của wazuh01 (T008; lõi của T014).
#
#   sudo harden-egress.sh --apply [--no-deadman]   cài ufw/sysctl/drop-in/sshd từ /opt/soc-lab/configs/wazuh01-os,
#                                                  bật/reload ufw, nạp chain tailscaled, netfilter-mode=off.
#                                                  Mặc định gài DEAD-MAN 240 s: nếu host không tạo được
#                                                  /tmp/soc-lab-deadman-ok bằng một kết nối SSH MỚI → tự hoàn tác.
#   sudo harden-egress.sh --open-apt [--minutes N] [--reason TEXT]
#                                                  mở cửa sổ provisioning: mọi tiến trình được TCP 80/443 + DNS tới
#                                                  gateway VMnet8 trên NIC NAT, TỰ ĐÓNG sau N phút (mặc định 30, tối đa 120)
#   sudo harden-egress.sh --close [--reason TEXT]  đóng cửa sổ ngay
#   sudo harden-egress.sh --status                 trạng thái ufw, chain, cửa sổ, bộ đếm
#   sudo harden-egress.sh --install-tailscaled-dropins   chỉ cài drop-in tailscaled (không đổi ufw), không restart
#   harden-egress.sh --render before.rules|before6.rules|user.rules   in bản render (không cần root; egress-check dùng)
#                                                  user.rules = CHỈ khối giữa "### RULES ###" và "### END RULES ###" (T013)
#
# Log (không bí mật, 0644): /var/log/soc-lab/egress-window.log (mở/đóng cửa sổ), /var/log/soc-lab/harden.log.
# Gỡ nhanh qua console VMware khi mất SSH: xem docs/01-ky-thuat/spikes/SP1-cgroup-egress.md §4.
set -euo pipefail

BASE="/opt/soc-lab"
CFG="$BASE/configs/wazuh01-os"
ENV_FILE="$BASE/.env.wazuh01"
SELF="$BASE/scripts/wazuh01/harden-egress.sh"
REFRESH="$BASE/scripts/wazuh01/tailscaled-egress-refresh.sh"
LOGDIR="/var/log/soc-lab"
WINLOG="$LOGDIR/egress-window.log"
HLOG="$LOGDIR/harden.log"
RUNDIR="/run/soc-lab"
WIN_STATE="$RUNDIR/egress-window.state"
WIN_CHAIN="ufw-soc-egress-window"
WIN_UNIT="soc-lab-egress-window-close"
DM_ARMED="$RUNDIR/deadman.armed"
DM_OK="/tmp/soc-lab-deadman-ok"
DM_UNIT="soc-lab-deadman"
DM_SECONDS=240

die() { echo "harden-egress: $*" >&2; exit 1; }
now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
get_env() { grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
hlog() { install -d -m 755 "$LOGDIR"; echo "$(now) $*" | tee -a "$HLOG"; chmod 644 "$HLOG"; }
wlog() { install -d -m 755 "$LOGDIR"; echo "$(now) $*" | tee -a "$WINLOG"; chmod 644 "$WINLOG"; }

load_env() {
  [[ -r "$ENV_FILE" ]] || die "không đọc được $ENV_FILE"
  MGMT_IF="$(get_env WAZUH_MGMT_IFACE)"; NAT_IF="$(get_env WAZUH_NAT_IFACE)"; NAT_GW="$(get_env NAT_VMNET_GW)"
  WEBHOOK_PORT="$(get_env SOAR_WEBHOOK_PORT)"; ADMIN_USER="$(get_env WAZUH_ADMIN_USER)"
  [[ "$MGMT_IF" =~ ^[a-zA-Z0-9_.-]{1,15}$ && "$NAT_IF" =~ ^[a-zA-Z0-9_.-]{1,15}$ ]] || die "tên NIC không hợp lệ"
  [[ "$NAT_GW" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || die "NAT_VMNET_GW không hợp lệ"
  [[ "$WEBHOOK_PORT" =~ ^[1-9][0-9]{0,4}$ ]] && (( WEBHOOK_PORT <= 65535 )) || die "SOAR_WEBHOOK_PORT thiếu/không hợp lệ (1–65535) trong $ENV_FILE"
  [[ "$ADMIN_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "WAZUH_ADMIN_USER không hợp lệ"
}

render() {  # $1 = before.rules | before6.rules | user.rules (khối RULES của /etc/ufw/user.rules)
  local t="$CFG/ufw/$1.tmpl" out
  [[ "$1" == user.rules ]] && t="$CFG/ufw/user-rules.tmpl"
  [[ -r "$t" ]] || die "thiếu template $t"
  out="$(sed -e "s|\${WAZUH_MGMT_IFACE}|$MGMT_IF|g" -e "s|\${WAZUH_NAT_IFACE}|$NAT_IF|g" \
             -e "s|\${SOAR_WEBHOOK_PORT}|$WEBHOOK_PORT|g" -e 's/\r$//' "$t")"
  if grep -q '\${' <<<"$out"; then die "còn biến chưa render trong $1"; fi
  # user.rules: CHỈ dòng tuple + dòng -A (ufw viết lại user.rules từ tuple mỗi lần reload → chú thích/luật thô sẽ mất)
  if [[ "$1" == user.rules ]]; then out="$(grep -E '^(### tuple ### |-A )' <<<"$out")"; fi
  printf '%s\n' "$out"
}

ufw_active() { ufw status 2>/dev/null | grep -q '^Status: active'; }

window_close() {  # $1 = lý do
  local reason="$1" opened="" dur=""
  if [[ -r "$WIN_STATE" ]]; then opened="$(grep '^opened_epoch=' "$WIN_STATE" | cut -d= -f2)"; fi
  printf '*filter\n:%s - [0:0]\nCOMMIT\n' "$WIN_CHAIN" | iptables-restore -w --noflush 2>/dev/null || true
  resolvectl revert "$NAT_IF" 2>/dev/null || true
  # Chỉ dừng TIMER. KHÔNG `systemctl stop` service soc-lab-egress-window-close: khi tự đóng (auto-timeout)
  # chính script này đang chạy trong service đó → systemd kill nó trước khi ghi log/xoá state (lỗi T008).
  systemctl stop "$WIN_UNIT.timer" 2>/dev/null || true
  if [[ -n "$opened" ]]; then dur="$(( $(date +%s) - opened ))s"; fi
  if [[ -e "$WIN_STATE" ]]; then
    wlog "CLOSE window reason=$reason duration=${dur:-n/a} nat=$NAT_IF"
    rm -f "$WIN_STATE"
  fi
}

deadman_revert() {
  hlog "DEADMAN: không có xác nhận SSH mới → HOÀN TÁC (ufw disable, gỡ sshd ListenAddress)"
  ufw --force disable || true
  # gỡ cả 10-soc-nopass.conf: nếu SSH mới thất bại vì khoá, mật khẩu là đường vào còn lại (console vẫn có)
  rm -f /etc/ssh/sshd_config.d/10-soc-listen.conf /etc/ssh/sshd_config.d/10-soc-nopass.conf /etc/systemd/system/ssh.service.d/10-soc-wait-online.conf
  systemctl daemon-reload || true
  systemctl restart ssh || true
  rm -f "$DM_ARMED"
}

mode="${1:-}"; shift || true
MINUTES=30; REASON=""; DEADMAN=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --minutes) MINUTES="$2"; shift 2 ;;
    --reason) REASON="$2"; shift 2 ;;
    --no-deadman) DEADMAN=0; shift ;;
    before.rules|before6.rules|user.rules) RENDER_WHAT="$1"; shift ;;
    *) die "tham số không hợp lệ: $1" ;;
  esac
done
REASON="$(tr -cd 'A-Za-z0-9 ._:/-' <<<"$REASON" | cut -c1-80)"

case "$mode" in
  --render)
    load_env; render "${RENDER_WHAT:?cần before.rules hoặc before6.rules}" ;;

  --apply)
    [[ $EUID -eq 0 ]] || die "cần root"
    load_env
    ts="$(date -u +%Y%m%d-%H%M%S)"; bk="/var/backups/soc-lab/ufw/$ts"
    tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
    render before.rules > "$tmp/before.rules"; render before6.rules > "$tmp/before6.rules"
    # T013: user.rules = file ufw đang có, CHỈ thay khối giữa hai marker bằng bản render (phần LOGGING/RATE LIMITING
    # và khai báo chain giữ nguyên như ufw sinh ra). Thiếu marker → dừng (không tự đoán định dạng của ufw).
    render user.rules > "$tmp/user-rules.body"
    [[ -r /etc/ufw/user.rules ]] || die "thiếu /etc/ufw/user.rules (ufw chưa cài?)"
    [[ "$(grep -cx '### RULES ###' /etc/ufw/user.rules)" == 1 && "$(grep -cx '### END RULES ###' /etc/ufw/user.rules)" == 1 ]] \
      || die "/etc/ufw/user.rules không có đúng 1 cặp marker ### RULES ### / ### END RULES ### — KHÔNG cài"
    awk -v body="$tmp/user-rules.body" '
      $0 == "### RULES ###"     { print; while ((getline l < body) > 0) print l; skip = 1; next }
      $0 == "### END RULES ###" { skip = 0 }
      !skip { print }' /etc/ufw/user.rules > "$tmp/user.rules"
    # Nạp thử trong network namespace tạm (`unshare -n`: bảng netfilter riêng, firewall thật không bị đụng) — sai thì
    # dừng TRƯỚC khi cài. user.rules tự khai báo mọi chain nó dùng (gồm ufw-logging-deny mà before.rules cần) → nạp trước.
    # Q4 dùng "-m owner ! --socket-exists": T010 từng thấy `iptables -S` báo "incompatible" với một bản gộp → kiểm luôn.
    # BÀI HỌC 2026-11-25 (treo 11 phút): iptables 1.8.7 coi đối số ngay sau `-w` là SỐ GIÂY CHỜ → `iptables-restore -w FILE`
    # BỎ QUA FILE và đọc stdin; stdin là tty của phiên `ssh -t` → chờ vô hạn. Không phải tranh khoá: backend nft không dùng
    # /run/xtables.lock. Từ nay: dữ liệu LUÔN qua `< file`, không `-w` trong netns (bảng riêng, không ai tranh), mỗi bước
    # timeout 20 s, cả khối timeout 90 s, stdin = /dev/null; lỗi in rõ bước nào.
    cat > "$tmp/netns-test.sh" <<EOF
set -u
step() { local n="\$1" f="\$2"; shift 2; timeout --kill-after=5 20 "\$@" < "\$f"; local rc=\$?
  if (( rc == 124 || rc == 137 )); then echo "NETNS-TEST TIMEOUT ở bước \$n (20 s)"; exit 3; fi
  if (( rc != 0 )); then echo "NETNS-TEST FAIL ở bước \$n (rc=\$rc)"; exit 1; fi; echo "netns ok: \$n"; }
step user.rules    '$tmp/user.rules'    iptables-restore
step before.rules  '$tmp/before.rules'  iptables-restore --noflush
S="\$(timeout 20 iptables -S 2>&1 < /dev/null)" || { echo "NETNS-TEST FAIL: iptables -S"; exit 1; }
if grep -qi incompatible <<<"\$S"; then echo "NETNS-TEST FAIL: iptables -S báo incompatible (Q4?)"; grep -i incompatible <<<"\$S" | head -3; exit 1; fi
grep -q -- '--socket-exists' <<<"\$S" || { echo "NETNS-TEST FAIL: không thấy luật Q4 (--socket-exists) sau khi nạp"; exit 1; }
printf '*filter\n:ufw6-logging-deny - [0:0]\nCOMMIT\n' > '$tmp/v6-pre'
step v6-logging    '$tmp/v6-pre'        ip6tables-restore
step before6.rules '$tmp/before6.rules' ip6tables-restore --noflush
echo "NETNS-TEST PASS"
EOF
    nrc=0; timeout --kill-after=10 90 unshare -n bash "$tmp/netns-test.sh" < /dev/null > "$tmp/netns.log" 2>&1 || nrc=$?   # set -e: bắt rc, không thoát ngang
    sed 's/^/  /' "$tmp/netns.log"
    (( nrc == 124 || nrc == 137 )) && die "nạp thử netns QUÁ 90 s (timeout) — KHÔNG cài; firewall thật không đổi"
    (( nrc == 0 )) || die "nạp thử netns thất bại (rc=$nrc, xem dòng NETNS-TEST ở trên) — KHÔNG cài; firewall thật không đổi"
    sed 's/\r$//' "$CFG/ssh/sshd_config.d/10-soc-listen.conf" > "$tmp/10-soc-listen.conf"
    sed 's/\r$//' "$CFG/ssh/sshd_config.d/10-soc-nopass.conf" > "$tmp/10-soc-nopass.conf"
    # ufw ghi lại ufw.conf và /etc/default/ufw bằng codec ascii → ký tự ngoài ASCII làm ufw crash (T008); user.rules
    # được ufw (python) đọc khi `ufw status` → cũng giữ ASCII
    for f in "$CFG/ufw/ufw.conf" "$CFG/default/ufw" "$tmp/user.rules"; do
      if LC_ALL=C grep -q '[^[:print:][:space:]]' "$f"; then die "$f có ký tự ngoài ASCII — ufw sẽ crash khi đọc/ghi lại file; KHÔNG cài"; fi
    done
    install -d -m 700 "$bk"
    for f in /etc/ufw/before.rules /etc/ufw/before6.rules /etc/ufw/user.rules /etc/ufw/ufw.conf /etc/default/ufw; do [[ -e "$f" ]] && cp -a "$f" "$bk/"; done
    rm -f "$RUNDIR/apply.done"
    hlog "APPLY bắt đầu (backup $bk)"

    install -o root -g root -m 640 "$tmp/before.rules" /etc/ufw/before.rules
    install -o root -g root -m 640 "$tmp/before6.rules" /etc/ufw/before6.rules
    install -o root -g root -m 640 "$tmp/user.rules" /etc/ufw/user.rules
    sed 's/\r$//' "$CFG/ufw/ufw.conf" > "$tmp/ufw.conf";    install -o root -g root -m 644 "$tmp/ufw.conf" /etc/ufw/ufw.conf
    sed 's/\r$//' "$CFG/default/ufw" > "$tmp/default-ufw"; install -o root -g root -m 644 "$tmp/default-ufw" /etc/default/ufw
    sed 's/\r$//' "$CFG/sysctl.d/90-no-forward.conf" > "$tmp/sysctl"; install -o root -g root -m 644 "$tmp/sysctl" /etc/sysctl.d/90-no-forward.conf
    sysctl -q -p /etc/sysctl.d/90-no-forward.conf
    install -d -m 755 /etc/systemd/system/tailscaled.service.d /etc/systemd/system/ssh.service.d
    sed 's/\r$//' "$CFG/systemd/tailscaled.service.d/10-soc-egress.conf" > "$tmp/ts-dropin"
    install -o root -g root -m 644 "$tmp/ts-dropin" /etc/systemd/system/tailscaled.service.d/10-soc-egress.conf
    sed 's/\r$//' "$CFG/systemd/tailscaled.service.d/20-soc-nologs.conf" > "$tmp/ts-nologs"
    install -o root -g root -m 644 "$tmp/ts-nologs" /etc/systemd/system/tailscaled.service.d/20-soc-nologs.conf
    sed 's/\r$//' "$CFG/systemd/ssh.service.d/10-soc-wait-online.conf" > "$tmp/ssh-dropin"
    install -o root -g root -m 644 "$tmp/ssh-dropin" /etc/systemd/system/ssh.service.d/10-soc-wait-online.conf
    systemctl daemon-reload

    if (( DEADMAN )); then
      install -d -m 755 "$RUNDIR"; rm -f "$DM_OK"; date +%s > "$DM_ARMED"; chmod 644 "$DM_ARMED"
      systemctl stop "$DM_UNIT.timer" 2>/dev/null || true
      systemd-run --quiet --unit="$DM_UNIT" --on-active="${DM_SECONDS}s" --timer-property=AccuracySec=1s "$SELF" --deadman-fire
      hlog "DEADMAN gài ${DM_SECONDS}s: host phải chạy qua SSH MỚI: touch $DM_OK"
    fi

    if ufw_active; then ufw reload >/dev/null; else ufw --force enable >/dev/null; fi
    hlog "ufw: $(ufw status | head -1)"
    window_close "apply"          # ufw reload đã flush chain cửa sổ; dọn state + DNS tạm nếu có
    if systemctl is-active --quiet tailscaled; then "$REFRESH" | tee -a "$HLOG"; fi

    # Tailscale netfilter: ghi lại chain ts-* trước khi tắt (bằng chứng K2), rồi --netfilter-mode=off
    { echo "--- ts-* chains TRƯỚC (iptables-save | grep ts-)"; iptables-save 2>/dev/null | grep -E '(^:ts-|-j ts-|-A ts-)' || echo "(không có)"; } >> "$HLOG"
    if systemctl is-active --quiet tailscaled; then
      nf="$(tailscale debug prefs 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin).get("NetfilterMode"))' || echo unknown)"
      if [[ "$nf" != "0" ]]; then tailscale set --netfilter-mode=off; hlog "tailscale set --netfilter-mode=off (trước: NetfilterMode=$nf)"; fi
    else
      hlog "CẢNH BÁO: tailscaled không chạy — chưa đặt --netfilter-mode=off (egress-check sẽ FAIL mục này)"
    fi
    { echo "--- ts-* chains SAU"; iptables-save 2>/dev/null | grep -E '(^:ts-|-j ts-|-A ts-)' || echo "(không có)"; } >> "$HLOG"

    # sshd chỉ nghe NIC mgmt + (T014) chỉ khoá: kiểm cú pháp TRƯỚC khi reload; phiên SSH hiện tại không bị cắt khi HUP.
    # Dead-man ở trên bảo vệ trường hợp khoá không vào được (host kiểm bằng SSH MỚI chỉ dùng khoá).
    install -o root -g root -m 644 "$tmp/10-soc-listen.conf" /etc/ssh/sshd_config.d/10-soc-listen.conf
    install -o root -g root -m 644 "$tmp/10-soc-nopass.conf" /etc/ssh/sshd_config.d/10-soc-nopass.conf
    if ! sshd -t; then rm -f /etc/ssh/sshd_config.d/10-soc-listen.conf /etc/ssh/sshd_config.d/10-soc-nopass.conf; die "sshd -t FAIL — đã gỡ 10-soc-listen/10-soc-nopass, không reload"; fi
    systemctl reload ssh
    sleep 1
    hlog "sshd nghe: $(ss -ltnH 'sport = :22' | awk '{print $4}' | tr '\n' ' '); $(sshd -T 2>/dev/null | grep -E '^(passwordauthentication|kbdinteractiveauthentication) ' | tr '\n' ' ')"
    # Tín hiệu cho host: CHỈ ghi sau khi ufw + sshd đã áp → xác nhận dead-man lúc này mới có nghĩa
    install -d -m 755 "$RUNDIR"; date +%s > "$RUNDIR/apply.done"; chmod 644 "$RUNDIR/apply.done"
    hlog "APPLY xong"
    ;;

  --install-tailscaled-dropins)
    # Chỉ cài drop-in của tailscaled (10-soc-egress, 20-soc-nologs) + daemon-reload. KHÔNG đổi ufw/sshd (không cần
    # dead-man), KHÔNG restart tailscaled (người gọi tự restart khi muốn áp). Dùng ở T009.
    [[ $EUID -eq 0 ]] || die "cần root"
    tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
    install -d -m 755 /etc/systemd/system/tailscaled.service.d
    for f in 10-soc-egress.conf 20-soc-nologs.conf; do
      sed 's/\r$//' "$CFG/systemd/tailscaled.service.d/$f" > "$tmp/$f"
      install -o root -g root -m 644 "$tmp/$f" "/etc/systemd/system/tailscaled.service.d/$f"
    done
    systemctl daemon-reload
    hlog "INSTALL drop-in tailscaled: 10-soc-egress.conf, 20-soc-nologs.conf (cần restart tailscaled để áp)"
    ;;

  --deadman-fire)
    [[ $EUID -eq 0 ]] || die "cần root"
    armed="$(cat "$DM_ARMED" 2>/dev/null || echo 0)"
    ok_owner="$(stat -c %U "$DM_OK" 2>/dev/null || echo none)"; ok_mtime="$(stat -c %Y "$DM_OK" 2>/dev/null || echo 0)"
    load_env
    if [[ "$ok_owner" == "$ADMIN_USER" && "$ok_mtime" -ge "$armed" && "$armed" -gt 0 ]]; then
      hlog "DEADMAN: đã xác nhận bằng SSH mới (owner=$ok_owner) → giữ cấu hình"; rm -f "$DM_ARMED"
    else
      deadman_revert
    fi
    ;;

  --open-apt)
    [[ $EUID -eq 0 ]] || die "cần root"
    load_env
    [[ "$MINUTES" =~ ^[0-9]+$ && "$MINUTES" -ge 1 && "$MINUTES" -le 120 ]] || die "--minutes 1..120"
    ufw_active || die "ufw không active — không mở cửa sổ trên bộ lọc chưa áp"
    [[ -e "$WIN_STATE" ]] && die "cửa sổ đang mở (xem --status); --close trước"
    cat <<EOF | iptables-restore -w --noflush
*filter
:${WIN_CHAIN} - [0:0]
-A ${WIN_CHAIN} -p tcp -m multiport --dports 80,443 -m conntrack --ctstate NEW -m limit --limit 60/min --limit-burst 100 -j LOG --log-prefix "[EGRESS WINDOW] " --log-level 4
-A ${WIN_CHAIN} -p tcp -m multiport --dports 80,443 -m comment --comment "SOC-LAB WINDOW http/https" -j ACCEPT
-A ${WIN_CHAIN} -d ${NAT_GW}/32 -p udp --dport 53 -m comment --comment "SOC-LAB WINDOW dns gw" -j ACCEPT
-A ${WIN_CHAIN} -d ${NAT_GW}/32 -p tcp --dport 53 -m comment --comment "SOC-LAB WINDOW dns gw" -j ACCEPT
COMMIT
EOF
    resolvectl dns "$NAT_IF" "$NAT_GW"; resolvectl domain "$NAT_IF" '~.'
    install -d -m 755 "$RUNDIR"
    deadline="$(date -u -d "+${MINUTES} min" +%Y-%m-%dT%H:%M:%SZ)"
    printf 'opened_epoch=%s\nopened_utc=%s\ndeadline_utc=%s\nby=%s\nreason=%s\n' \
      "$(date +%s)" "$(now)" "$deadline" "${SUDO_USER:-root}" "${REASON:-n/a}" > "$WIN_STATE"; chmod 644 "$WIN_STATE"
    systemctl stop "$WIN_UNIT.timer" 2>/dev/null || true
    # AccuracySec=1s: mặc định timer systemd gộp tới 1 phút → cửa sổ 1 phút từng kéo dài 80 s (recheck T008)
    systemd-run --quiet --unit="$WIN_UNIT" --on-active="${MINUTES}min" --timer-property=AccuracySec=1s "$SELF" --close --reason auto-timeout
    wlog "OPEN window minutes=$MINUTES deadline=$deadline by=${SUDO_USER:-root} reason=${REASON:-n/a} nat=$NAT_IF allow=tcp80,443+dns:$NAT_GW"
    ;;

  --close)
    [[ $EUID -eq 0 ]] || die "cần root"
    load_env
    window_close "${REASON:-manual}"
    ;;

  --status)
    load_env
    echo "ufw: $(ufw status 2>/dev/null | head -1)"
    echo "chain ufw-soc-tailscaled-out: $(iptables -w -S ufw-soc-tailscaled-out 2>/dev/null | grep -c '^-A' || true) luật"
    echo "chain $WIN_CHAIN: $(iptables -w -S "$WIN_CHAIN" 2>/dev/null | grep -c '^-A' || true) luật"
    if [[ -e "$WIN_STATE" ]]; then echo "cửa sổ: MỞ"; sed 's/^/  /' "$WIN_STATE"; else echo "cửa sổ: đóng"; fi
    systemctl list-timers --all --no-pager 2>/dev/null | grep -E "$WIN_UNIT|$DM_UNIT" || true
    # Bộ đếm gói/byte từng luật (chỉ đọc; NOPASSWD trong sudoers cho đúng `--status`) — T010 đọc Q1/Q2
    echo "--- bộ đếm ufw-soc-tailscaled-out (từ lần nạp gần nhất: $(cat "$RUNDIR/egress-refresh.inode" 2>/dev/null | sed 's/^/cgroup inode /'))"
    iptables -w -L ufw-soc-tailscaled-out -v -n -x 2>/dev/null | sed -n '3,$p' | awk '{c=""; for(i=1;i<=NF;i++) if($i=="/*"){for(j=i+1;j<=NF&&$j!="*/";j++) c=c" "$j}; printf "%10s pkts %12s bytes %s\n",$1,$2,c}'
    ;;

  *) sed -n '2,19p' "$0"; exit 2 ;;
esac
