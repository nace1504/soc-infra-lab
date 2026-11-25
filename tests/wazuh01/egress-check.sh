#!/usr/bin/env bash
# egress-check.sh — kiểm (CHỈ ĐỌC) các biện pháp bù của wazuh01 (T015 lõi; dùng ở T008 và lab-up.ps1 bước 6).
# Chạy: sudo /opt/soc-lab/tests/wazuh01/egress-check.sh [--require-online SECONDS]
# NOPASSWD trong /etc/sudoers.d/soc-lab. Exit 0 = PASS, 1 = FAIL. In từng mục PASS/FAIL. Không in bí mật.
# Không tạo lưu lượng ra ngoài (thử chặn thật nằm ở tests/wazuh01/t008-probe.sh).
set -uo pipefail

BASE="/opt/soc-lab"; CFG="$BASE/configs/wazuh01-os"
HE="$BASE/scripts/wazuh01/harden-egress.sh"; REFRESH="$BASE/scripts/wazuh01/tailscaled-egress-refresh.sh"
ENV_FILE="$BASE/.env.wazuh01"
REQ_ONLINE=0
[[ "${1:-}" == "--require-online" ]] && REQ_ONLINE="${2:-60}"
[[ $EUID -eq 0 ]] || { echo "cần root (sudo -n)"; exit 1; }
get_env() { grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2- | tr -d '\r"'; }
NAT_IF="$(get_env WAZUH_NAT_IFACE)"; MGMT_IP="10.10.40.10"

fails=0
ok()  { printf 'PASS %-34s %s\n' "$1" "${2:-}"; }
bad() { printf 'FAIL %-34s %s\n' "$1" "${2:-}"; fails=$((fails+1)); }
chk() { local id="$1" msg="$2"; shift 2; if "$@" >/dev/null 2>&1; then ok "$id" "$msg"; else bad "$id" "$msg"; fi; }
same() { cmp -s <(sed 's/\r$//' "$1") "$2"; }

echo "### egress-check wazuh01 $(date -u +%FT%TZ)"
st="$(ufw status verbose 2>/dev/null)"
chk C01-ufw-active          "ufw Status: active"                 grep -q '^Status: active' <<<"$st"
# C02 chỉ là policy CUỐI CHUỖI: gói khớp luật trước đó (before.rules, user.rules) không tới policy. Trước T013, [M1]
# accept-all trên NIC mgmt nằm trong before.rules → C02 PASS mà NIC mgmt vẫn nhận mọi gói (RST thay vì DROP). Việc
# NIC mgmt thật sự lọc được kiểm ở C03 (không còn [M1]) + C21 (danh sách cho phép trong user.rules).
chk C02-ufw-default         "policy deny in/out (mgmt: xem C21)" grep -qE 'Default: deny \(incoming\), deny \(outgoing\), (deny|disabled) \(routed\)' <<<"$st"
chk C03-before-rules        "/etc/ufw/before.rules == render"    cmp -s /etc/ufw/before.rules <("$HE" --render before.rules)
chk C04-before6-rules       "/etc/ufw/before6.rules == render"   cmp -s /etc/ufw/before6.rules <("$HE" --render before6.rules)
# C21 (T013): danh sách cho phép NIC mgmt — kiểm NGHĨA, không so văn bản. Phát hiện 2026-11-25: mỗi `ufw reload` VIẾT LẠI
# user.rules từ dòng tuple (chú thích/luật thô mất, định dạng là của ufw) → bản so văn bản cũ FAIL dù luật đúng. Cần:
# (a) tập tuple trong user.rules == render; (b) mọi dòng -A của render đang nạp (iptables -C);
# (c) số luật nạp mỗi chain == render (không thừa ACCEPT); (d) [E06]: ufw tự sinh LOG "[UFW BLOCK]" trong
# ufw-after-logging-output (policy out DROP + logging low). FAIL in rõ mục nào.
rn="$("$HE" --render user.rules 2>/dev/null)"
c21=""
if ! cmp -s <(grep '^### tuple ###' /etc/ufw/user.rules 2>/dev/null | sed 's/[[:space:]]*$//' | sort) <(grep '^### tuple ###' <<<"$rn" | sort); then
  c21+="(a) tuple khác render [user.rules $(grep -c '^### tuple ###' /etc/ufw/user.rules 2>/dev/null), render $(grep -c '^### tuple ###' <<<"$rn")]; "
fi
nmiss=0
while read -r l; do [[ -n "$l" ]] || continue; iptables -w ${l/#-A /-C } >/dev/null 2>&1 || nmiss=$((nmiss+1)); done < <(grep '^-A ' <<<"$rn")
(( nmiss == 0 )) || c21+="(b) $nmiss luật của render chưa nạp; "
for ch in ufw-user-input ufw-user-output; do
  want="$(grep -c "^-A $ch " <<<"$rn")"; have="$(iptables -w -S "$ch" 2>/dev/null | grep -c '^-A ')"
  [[ "$want" == "$have" ]] || c21+="(c) $ch nạp $have luật, render $want; "
done
iptables -w -S ufw-after-logging-output 2>/dev/null | grep -q 'UFW BLOCK' || c21+="(d) thiếu LOG [UFW BLOCK] trong ufw-after-logging-output (E06); "
nin="$(iptables -w -S ufw-user-input 2>/dev/null | grep -c '^-A ')"; nout="$(iptables -w -S ufw-user-output 2>/dev/null | grep -c '^-A ')"
# Thông tin thêm (không quyết định PASS): user.rules còn chú thích/luật thô của bản cài đầu không? 0 = ufw đã viết lại file.
raw="chú thích T013: $(grep -c '^# SOC-LAB T013' /etc/ufw/user.rules 2>/dev/null), LOG thô ufw-user-output: $(grep -c '^-A ufw-user-output .*-j LOG' /etc/ufw/user.rules 2>/dev/null)"
if [[ -z "$c21" ]]; then ok C21-mgmt-allowlist "in $nin + out $nout luật == render, tuple khớp; E06 = policy DROP + LOG của ufw ($raw)"
else bad C21-mgmt-allowlist "$c21($raw)"; fi
chk C05-ufw-conf            "/etc/ufw/ufw.conf == repo"          same "$CFG/ufw/ufw.conf" /etc/ufw/ufw.conf
chk C06-default-ufw         "/etc/default/ufw == repo"           same "$CFG/default/ufw" /etc/default/ufw
chk C07-nat-drop            "-o $NAT_IF jump+LOG+DROP có"        bash -c "iptables -w -C ufw-before-output -o $NAT_IF -j ufw-soc-tailscaled-out && iptables -w -C ufw-before-output -o $NAT_IF -j DROP"
if out="$("$REFRESH" --check 2>&1)"; then ok C08-tailscaled-chain "$out"; else bad C08-tailscaled-chain "$out"; fi
# C09 cửa sổ egress: đọc CẢ chain lẫn state. Đã quá hạn mà timer tự đóng đang chạy → chờ ≤ 20 s (tránh race).
WS=/run/soc-lab/egress-window.state
win_n() { iptables -w -S ufw-soc-egress-window 2>/dev/null | grep -c '^-A' || true; }
if [[ -e "$WS" ]]; then
  dl="$(grep '^deadline_utc=' "$WS" | cut -d= -f2)"
  if [[ -n "$dl" && "$(date -u +%s)" -ge "$(date -u -d "$dl" +%s 2>/dev/null || echo 0)" ]]; then
    for _ in $(seq 1 10); do [[ -e "$WS" ]] || break; sleep 2; done
  fi
fi
wn="$(win_n)"
if   [[ "$wn" == 0 && ! -e "$WS" ]]; then ok  C09-window-closed "cửa sổ egress đóng (chain rỗng, không state)"
elif [[ "$wn" != 0 &&   -e "$WS" ]]; then bad C09-window-closed "cửa sổ egress ĐANG MỞ ($wn luật, hạn $(grep '^deadline_utc=' "$WS" | cut -d= -f2))"
elif [[ "$wn" == 0 ]];               then bad C09-window-closed "lệch: còn state $WS nhưng chain rỗng — chạy harden-egress.sh --close"
else                                      bad C09-window-closed "lệch: chain có $wn luật nhưng không có state — chạy harden-egress.sh --close"
fi
chk C10-dropin-tailscaled   "drop-in ExecStartPre == repo"       same "$CFG/systemd/tailscaled.service.d/10-soc-egress.conf" /etc/systemd/system/tailscaled.service.d/10-soc-egress.conf
# C18 (T009): không upload log lên log.tailscale.com — drop-in khớp repo VÀ tiến trình đang chạy thật sự có biến
nl_env="$(tr '\0' '\n' < "/proc/$(systemctl show -p MainPID --value tailscaled 2>/dev/null)/environ" 2>/dev/null | grep -c '^TS_NO_LOGS_NO_SUPPORT=true$' || true)"
if same "$CFG/systemd/tailscaled.service.d/20-soc-nologs.conf" /etc/systemd/system/tailscaled.service.d/20-soc-nologs.conf && [[ "$nl_env" == 1 ]]; then
  ok C18-tailscaled-nologs "drop-in == repo, tiến trình có TS_NO_LOGS_NO_SUPPORT=true"
else bad C18-tailscaled-nologs "drop-in khác repo hoặc tiến trình tailscaled chưa có TS_NO_LOGS_NO_SUPPORT=true (restart sau khi cài?)"; fi
f4="$(sysctl -n net.ipv4.ip_forward)"; f6="$(sysctl -n net.ipv6.conf.all.forwarding)"
if [[ "$f4" == 0 && "$f6" == 0 ]]; then ok C11-no-forward "ip_forward=0, v6 forwarding=0"; else bad C11-no-forward "ip_forward=$f4 v6=$f6"; fi

prefs="$(tailscale debug prefs 2>/dev/null || true)"
pchk="$(python3 - "$prefs" <<'PY'
import json, sys
try: p = json.loads(sys.argv[1])
except Exception: print("FAIL không đọc được prefs"); sys.exit()
errs = []
if p.get("AdvertiseRoutes") not in (None, []): errs.append(f"AdvertiseRoutes={p.get('AdvertiseRoutes')}")
if p.get("RouteAll") is not False: errs.append(f"RouteAll={p.get('RouteAll')}")
if p.get("RunSSH") is not False: errs.append(f"RunSSH={p.get('RunSSH')}")
if p.get("AdvertiseTags") != ["tag:wazuh"]: errs.append(f"AdvertiseTags={p.get('AdvertiseTags')}")
if p.get("ExitNodeID") or p.get("ExitNodeIP"): errs.append("có exit node")
if p.get("NetfilterMode") != 0: errs.append(f"NetfilterMode={p.get('NetfilterMode')} (cần 0=off)")
print("PASS" if not errs else "FAIL " + "; ".join(errs))
PY
)"
if [[ "$pchk" == PASS ]]; then ok C12-tailscale-prefs "routes rỗng, RouteAll/RunSSH false, tag:wazuh, netfilter off"; else bad C12-tailscale-prefs "${pchk#FAIL }"; fi

acc="$( { iptables-save; ip6tables-save; } 2>/dev/null | grep -E -- '-i tailscale0 .*-j ACCEPT' | grep -vE -- '--dports 55000,9200' || true)"
tsch="$( { iptables-save; ip6tables-save; } 2>/dev/null | grep -cE '^:ts-' || true)"
if [[ -z "$acc" && "$tsch" == 0 ]]; then ok C13-tailscale0-input "không chain ts-*, tailscale0 chỉ accept 55000,9200"; else bad C13-tailscale0-input "ts-* chains=$tsch; accept khác: $(head -c 200 <<<"$acc")"; fi
# C19 (T009): tailscale0 KHÔNG phải DNS mặc định của hệ thống — chỉ tên tailnet đi tới 100.100.100.100. Nếu bật
# "Override local DNS"/global nameservers trên Admin console, tailscale0 nhận +DefaultRoute hoặc domain "~." → mọi tên
# ngoài đi qua tailscaled (kênh DNS, trái constitution I) và lấn át DNS tạm của cửa sổ egress.
ts0="$(resolvectl status tailscale0 --no-pager 2>/dev/null)"
if [[ -z "$ts0" ]]; then ok C19-tailscale0-dns "tailscale0 chưa có cấu hình DNS (tailscaled chưa lên)"
elif grep -q -- '-DefaultRoute' <<<"$ts0" && ! grep -qE 'DNS Domain:.*(^| )~\.( |$)' <<<"$ts0"; then ok C19-tailscale0-dns "tailscale0 -DefaultRoute, không có domain ~. (chỉ tên tailnet)"
else bad C19-tailscale0-dns "tailscale0 là DNS mặc định ($(grep -oE '[+-]DefaultRoute' <<<"$ts0"); $(grep 'DNS Domain' <<<"$ts0" | xargs)) — tắt Override local DNS"; fi
chk C14-antispoof          "[T0] 100.64/10 ! tailscale0 DROP"   iptables -w -C ufw-before-input -s 100.64.0.0/10 ! -i tailscale0 -j DROP

listen="$(ss -ltnH 'sport = :22' | awk '{print $4}' | sort -u | tr '\n' ' ')"
if [[ "$listen" == "$MGMT_IP:22 " ]]; then ok C15-sshd-listen "sshd chỉ nghe $MGMT_IP:22"; else bad C15-sshd-listen "sshd nghe: $listen"; fi
# C20 (T014): SSH chỉ khoá — drop-in == repo VÀ cấu hình HIỆU LỰC của sshd (sshd -T) tắt mật khẩu + keyboard-interactive
eff="$(sshd -T 2>/dev/null | grep -E '^(passwordauthentication|kbdinteractiveauthentication) ' | sort | tr '\n' ' ')"
if same "$CFG/ssh/sshd_config.d/10-soc-nopass.conf" /etc/ssh/sshd_config.d/10-soc-nopass.conf \
   && [[ "$eff" == "kbdinteractiveauthentication no passwordauthentication no " ]]; then
  ok C20-sshd-keyonly "10-soc-nopass.conf == repo; sshd -T: $eff"
else bad C20-sshd-keyonly "sshd -T: ${eff:-không đọc được} (cần 10-soc-nopass.conf + reload ssh)"; fi

# C16/C17: có --require-online thì CHỜ trước rồi mới đánh giá (T009: tailscaled boot khi NIC NAT ngắt ở NoState
# "logged out" cho tới khi tới được control; vừa cắm NIC thì cần vài giây để đăng ký lại → kiểm ngay sẽ FAIL oan).
ts_state() { tailscale status --json 2>/dev/null | python3 -c 'import json,sys; s=json.load(sys.stdin); print(s.get("BackendState"), s["Self"].get("Online"))' 2>/dev/null || echo "unknown False"; }
t=0; state="$(ts_state)"
if (( REQ_ONLINE > 0 )); then
  while (( t < REQ_ONLINE )) && [[ "$state" != "Running True" ]]; do sleep 5; t=$((t+5)); state="$(ts_state)"; done
fi
# C16 KHÔNG có --require-online (NIC NAT có thể đang ngắt — trạng thái bình thường ngoài giờ chạy lab): chỉ cần tailscaled
# active, prefs WantRunning=true, chưa logout. Sau boot khi NIC ngắt, BackendState là NoState (chờ control) HOẶC
# Running/offline (còn netmap cache) — không xác định trước (T013: boot 17:47Z → Running, boot 18:10Z → NoState).
# Có --require-online: phải Running (C17: Online=True).
bs="${state%% *}"
if (( REQ_ONLINE > 0 )); then
  if [[ "$bs" == Running ]]; then ok C16-tailscale-running "BackendState=Running sau ${t}s"; else bad C16-tailscale-running "BackendState=$bs sau ${t}s chờ"; fi
else
  wr="$(python3 -c 'import json,sys; p=json.loads(sys.argv[1]); print(p.get("WantRunning"), p.get("LoggedOut"))' "$prefs" 2>/dev/null || echo "? ?")"
  if systemctl is-active --quiet tailscaled && [[ "$wr" == "True False" && "$bs" =~ ^(NoState|Starting|Running)$ ]]; then
    ok C16-tailscale-running "active, WantRunning, chưa logout; BackendState=$bs Online=${state##* } (NIC NAT ngắt: bình thường)"
  else bad C16-tailscale-running "tailscaled $(systemctl is-active tailscaled 2>/dev/null); WantRunning/LoggedOut=$wr; BackendState=$bs"; fi
fi
if (( REQ_ONLINE > 0 )); then
  if [[ "${state##* }" == True ]]; then ok C17-tailscale-online "online sau ${t}s"; else bad C17-tailscale-online "chưa online sau ${REQ_ONLINE}s (state: $state)"; fi
fi

echo "### KẾT QUẢ: $([[ $fails -eq 0 ]] && echo PASS || echo "FAIL ($fails mục)")"
exit $(( fails > 0 ))
