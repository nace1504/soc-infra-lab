#!/usr/bin/env bash
# t015-t016.sh — chạy TRÊN wazuh01 trong phiên `ssh -t` (nhập mật khẩu sudo MỘT lần mỗi pha). Không cần cài vào /opt.
#   bash ~/t015-t016.sh online    NIC NAT ĐÃ NỐI (host làm trước): T015 egress-check --require-online → pass.txt;
#                                 T014 phần còn lại: --open-apt → apt-get update THÀNH CÔNG; --close → THẤT BẠI; log cửa sổ
#   bash ~/t015-t016.sh window    chỉ phần cửa sổ T014 (NIC NAT nối), bỏ T015
#   bash ~/t015-t016.sh negative  NIC NAT ĐÃ NGẮT (host làm trước): T016 4 trường hợp kiểm âm, mỗi trường hợp
#                                 gây lỗi → egress-check phải FAIL đúng mục → khôi phục → egress-check PASS
# Kết quả: ~/soc-lab-run2/*.txt (host scp về evidence/P1-egress-check/<ts>/). Mọi lệnh sudo có timeout, stdin=/dev/null.
set -uo pipefail
PHASE="${1:-}"; [[ "$PHASE" =~ ^(online|window|negative)$ ]] || { echo "dùng: $0 online|window|negative"; exit 2; }
OUT="$HOME/soc-lab-run2"; mkdir -p "$OUT"; chmod 700 "$OUT"
HE=/opt/soc-lab/scripts/wazuh01/harden-egress.sh; EC=/opt/soc-lab/tests/wazuh01/egress-check.sh
NAT_IF="$(ip -br link | awk '$1 ~ /^ens33$/ {print $1}')"; NAT_IF="${NAT_IF:-ens33}"
say() { local m; m="$(date -u +%FT%TZ) $*"; echo "$m" | tee -a "$OUT/$PHASE.log"; }
S() { local secs="$1"; shift; sudo timeout --kill-after=10 "$secs" "$@" < /dev/null; }
rc=0
sudo -v || { say "sudo -v thất bại"; exit 1; }

if [[ "$PHASE" == online ]]; then
  say "== T015: carrier $NAT_IF=$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null) (kỳ vọng 1)"
  S 200 "$EC" --require-online 120 > "$OUT/pass.txt" 2>&1; e=$?
  cat "$OUT/pass.txt"
  if (( e == 0 )) && grep -q '^PASS C17-tailscale-online' "$OUT/pass.txt"; then say "T015 PASS (egress-check --require-online, C17 online)"
  else say "T015 FAIL (exit $e) — DỪNG, không mở cửa sổ"; exit 1; fi

fi

if [[ "$PHASE" == online || "$PHASE" == window ]]; then
  say "== T014: cửa sổ provisioning (carrier $NAT_IF=$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null), kỳ vọng 1)"
  [[ "$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null)" == 1 ]] || { say "NIC NAT chưa nối — DỪNG"; exit 1; }
  # Tiêu chí theo NỘI DUNG, không theo exit code: apt-get update trả 0 khi chỉ có cảnh báo "W: Failed to fetch …
  # Temporary failure resolving" (lần chạy 2026-11-25). Error-Mode=any (apt mới) làm exit != 0; apt không biết khoá này
  # thì bỏ qua — tiêu chí nội dung vẫn quyết định. Đếm trên output ĐẦY ĐỦ (apt-open.txt / apt-closed.txt).
  APT=(apt-get -o Acquire::Retries=0 -o Acquire::http::Timeout=15 -o Acquire::https::Timeout=15 -o APT::Update::Error-Mode=any update)
  aptrun() {  # $1 = file
    S "$2" "${APT[@]}" > "$OUT/$1" 2>&1; local e=$?
    local ok fail; ok="$(grep -cE '^(Get|Hit):' "$OUT/$1")"; fail="$(grep -cE 'Failed to fetch|Temporary failure resolving|Could not resolve|Unable to connect' "$OUT/$1")"
    echo "$e $ok $fail"; }
  { echo "### --open-apt --minutes 10"; S 60 "$HE" --open-apt --minutes 10 --reason T014-acceptance 2>&1; } | tee "$OUT/apt-window.txt"
  read -r oe ook ofail < <(aptrun apt-open.txt 300)
  echo "### apt-get update khi cửa sổ MỞ: exit=$oe, Get/Hit=$ook, lỗi tải=$ofail (kỳ vọng Get/Hit > 0, lỗi tải = 0)" | tee -a "$OUT/apt-window.txt"
  tail -3 "$OUT/apt-open.txt" | tee -a "$OUT/apt-window.txt"
  { echo "### --close"; S 60 "$HE" --close --reason T014-acceptance 2>&1; } | tee -a "$OUT/apt-window.txt"
  read -r ce cok cfail < <(aptrun apt-closed.txt 180)
  echo "### apt-get update khi cửa sổ ĐÓNG: exit=$ce, Get/Hit=$cok, lỗi tải=$cfail (kỳ vọng Get/Hit = 0, lỗi tải > 0)" | tee -a "$OUT/apt-window.txt"
  grep -m4 -E 'Failed to fetch|Temporary failure resolving' "$OUT/apt-closed.txt" | tee -a "$OUT/apt-window.txt"
  { echo "### egress-window.log (2 dòng cuối: OPEN + CLOSE)"; tail -2 /var/log/soc-lab/egress-window.log; } | tee -a "$OUT/apt-window.txt"
  w_open="$(tail -2 /var/log/soc-lab/egress-window.log | grep -c 'OPEN window.*reason=T014-acceptance')"
  w_close="$(tail -2 /var/log/soc-lab/egress-window.log | grep -c 'CLOSE window reason=T014-acceptance')"
  if (( ook > 0 && ofail == 0 && cok == 0 && cfail > 0 && w_open == 1 && w_close == 1 )); then
    say "T014 cửa sổ PASS (mở: $ook Get/Hit, 0 lỗi; đóng: 0 Get/Hit, $cfail lỗi tải [exit $ce]; log OPEN+CLOSE)"
  else say "T014 cửa sổ FAIL (mở: Get/Hit=$ook lỗi=$ofail; đóng: Get/Hit=$cok lỗi=$cfail exit=$ce; log OPEN=$w_open CLOSE=$w_close)"; rc=1; fi
  S 200 "$EC" --require-online 120 > "$OUT/after-window.txt" 2>&1 && say "egress-check sau khi đóng cửa sổ: PASS" || { say "egress-check sau khi đóng cửa sổ: FAIL"; cat "$OUT/after-window.txt"; rc=1; }
fi

if [[ "$PHASE" == negative ]]; then
  say "== T016 kiểm âm (carrier $NAT_IF=$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null), kỳ vọng 0: không có đường ra khi ufw tắt)"
  [[ "$(cat /sys/class/net/$NAT_IF/carrier 2>/dev/null)" == 0 ]] || { say "NIC NAT đang nối — DỪNG (ngắt trước khi kiểm âm)"; exit 1; }
  N="$OUT/negative.txt"; : > "$N"
  check() {  # $1 nhãn, $2 mục phải FAIL ('' = phải PASS)
    local o e; o="$(S 120 "$EC" 2>&1)"; e=$?
    echo "--- [$1] egress-check exit=$e" >> "$N"; grep -E '^(FAIL|### KẾT QUẢ)' <<<"$o" >> "$N"
    if [[ -z "$2" ]]; then
      if (( e == 0 )); then say "  [$1] PASS như kỳ vọng"; else say "  [$1] KỲ VỌNG PASS nhưng FAIL"; grep '^FAIL' <<<"$o"; rc=1; return 1; fi
    else
      if (( e != 0 )) && grep -q "^FAIL $2" <<<"$o"; then say "  [$1] FAIL đúng mục $2"; else say "  [$1] KHÔNG FAIL mục $2 (exit $e)"; rc=1; fi
    fi; }
  check "trước" "" || exit 1
  say "(a) ufw disable";                    S 60 ufw --force disable >/dev/null;                  check "a ufw disable" C01
  say "    khôi phục: harden --apply --no-deadman (cấu hình y hệt bản đã qua dead-man 18:51Z; phiên SSH giữ bằng ESTABLISHED)"
  S 300 "$HE" --apply --no-deadman > "$OUT/neg-a-restore.txt" 2>&1 || { say "KHÔI PHỤC (a) LỖI — xem neg-a-restore.txt, dùng console"; exit 1; }
  check "a khôi phục" "" || exit 1
  say "(b) ip_forward=1";                   S 20 sysctl -qw net.ipv4.ip_forward=1;               check "b ip_forward" C11
  S 20 sysctl -qw net.ipv4.ip_forward=0;    check "b khôi phục" "" || exit 1
  say "(c) advertise-routes 10.10.40.0/24"
  if S 30 tailscale set --advertise-routes=10.10.40.0/24; then check "c advertise-routes" C12
  else say "  [c] tailscale set lỗi khi offline — ghi lại, KHÔNG tính PASS"; echo "--- [c] tailscale set lỗi (offline)" >> "$N"; rc=1; fi
  S 30 tailscale set --advertise-routes=;   check "c khôi phục" "" || exit 1
  say "(d) --open-apt";                     S 60 "$HE" --open-apt --minutes 5 --reason T016-negative >/dev/null; check "d open-apt" C09
  S 60 "$HE" --close --reason T016-negative >/dev/null; check "d khôi phục (cuối)" "" || exit 1
fi
say "KẾT THÚC $PHASE rc=$rc"
exit $rc
