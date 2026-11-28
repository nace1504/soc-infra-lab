#!/usr/bin/env bash
# soar-latency.sh — đo độ trễ webhook lab → SOAR (2026-11-28). Chạy trên host (Git Bash), từ gốc repo.
#   bash tests/host/soar-latency.sh run s1|s5        bắn 1 kịch bản từ kali01, chờ mọi alert của nó gửi xong (≤ 10 phút)
#   bash tests/host/soar-latency.sh analyze <từ UTC> [đến UTC]   chỉ đọc log (vd. 2026-11-27T17:45:35Z), không bắn gì
# Đo cho mỗi alert level ≥ 10 sinh sau mốc tấn công: alert tạo (alerts.json) → từng lần gửi (integrations.log, HTTP +
# ms nếu custom-socwebhook.py đã có log thời lượng) → độ trễ "lệnh tấn công → SOAR trả 2xx". Mốc "SOAR nhận" phía lab =
# lúc nhận 2xx; muốn mốc phía SOAR thì đối chiếu X-SOC-Alert-Id với log server của SOAR.
# Không in secret: mật khẩu sudo wazuh01 đọc từ .env, đưa qua stdin cho sudo -S; log không có body/chữ ký.
set -uo pipefail
MODE="${1:?run|analyze}"
g() { grep -E "^$1=" .env | cut -d= -f2- | tr -d '\r"'; }
K="$(g WAZUH_SSH_KEY)"; K="${K//%USERPROFILE%/$USERPROFILE}"
O=(-o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=yes -o IdentitiesOnly=yes -i "$K")
W="$(g WAZUH_SSH_TARGET)"

remote() {  # $1 từ, $2 đến (rỗng = bây giờ), $3 = chờ tới khi mọi alert có kết quả cuối (giây, 0 = không chờ)
  # stdin của ssh dành cho mật khẩu sudo → mã python scp lên file riêng (KHÔNG heredoc vào ssh: sudo sẽ đọc nhầm làm mật khẩu)
  local py; py="$(mktemp)"; sed -n '/^# ---PY---$/,/^# ---END---$/p' "$0" | sed '1d;$d' > "$py"
  scp -q "${O[@]}" "$py" "$W:soar-latency.py"; rm -f "$py"
  g WAZUH01_SUDO_PASSWORD | ssh "${O[@]}" "$W" "sudo -S -p '' python3 ~/soar-latency.py '$1' '$2' '$3'; rm -f ~/soar-latency.py"
}
: <<'# ---END---'
# ---PY---
import sys, json, re, time, datetime as dt
since, until, wait = sys.argv[1], sys.argv[2], int(sys.argv[3])
P = lambda s: dt.datetime.strptime(s[:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=dt.timezone.utc)
t_since = P(since); t_until = P(until) if until else None
rx = re.compile(r'^(\d{4}/\d\d/\d\d \d\d:\d\d:\d\d) custom-socwebhook: rule=(\d+) alert=([0-9.]+) lần (\d+): (HTTP (\d+)|lỗi \S+)(?: \((\d+) ms\))?')
def load():
    al = {}
    for l in open("/var/ossec/logs/alerts/alerts.json", encoding="utf-8", errors="replace"):
        try: d = json.loads(l)
        except ValueError: continue
        if d["rule"]["level"] < 10: continue
        t = dt.datetime.strptime(d["timestamp"][:23], "%Y-%m-%dT%H:%M:%S.%f").replace(tzinfo=dt.timezone.utc)
        if t >= t_since and (not t_until or t <= t_until): al[d["id"]] = (t, d["rule"]["id"], d["rule"]["level"])
    tr = {}
    for l in open("/var/ossec/logs/integrations.log", encoding="utf-8", errors="replace"):
        m = rx.match(l)
        if m and m[3] in al:
            t = dt.datetime.strptime(m[1], "%Y/%m/%d %H:%M:%S").replace(tzinfo=dt.timezone.utc)
            tr.setdefault(m[3], []).append((int(m[4]), t, int(m[6]) if m[6] else None, m[7]))
    return al, tr
done = lambda tries: tries and (tries[-1][2] is not None and (200 <= tries[-1][2] < 300 or (tries[-1][2] < 500 and tries[-1][2] != 429)) or len(tries) >= 4)
end = time.time() + wait
while True:
    al, tr = load()
    pending = [a for a in al if not done(tr.get(a))]
    if not pending or time.time() >= end: break
    time.sleep(10)
print(f"alert level ≥ 10 từ {since}: {len(al)}; chưa có kết quả cuối: {len(pending)}")
print(f"{'X-SOC-Alert-Id':22} {'rule':6} lv  {'alert tạo':12} các lần gửi (giờ log, HTTP, ms)                      trễ tấn công→2xx")
first, lat, ok = {}, [], 0
for a, (t, r, lv) in sorted(al.items(), key=lambda x: x[1][0]):
    tries = tr.get(a, [])
    s = "; ".join(f"#{n} {tt:%H:%M:%S} {c if c else '-'}{'' if ms is None else f' {ms}ms'}" for n, tt, c, ms in tries) or "CHƯA GỬI"
    if tries: first[tries[0][2]] = first.get(tries[0][2], 0) + 1
    two = [tt for n, tt, c, ms in tries if c and 200 <= c < 300]
    d = f"{(two[0] - t_since).total_seconds():.0f} s" if two else "-"
    if two: ok += 1; lat.append((two[0] - t_since).total_seconds())
    print(f"{a:22} {r:6} {lv:<3} {t:%H:%M:%S.%f}"[:-3] + f" {s:52} {d}")
print("lần gửi đầu theo HTTP:", ", ".join(f"{k}: {v}" for k, v in sorted(first.items(), key=lambda x: str(x[0]))) or "-")
if lat:
    lat.sort()
    print(f"tới SOAR 2xx: {ok}/{len(al)}; trễ tấn công→2xx: min {lat[0]:.0f} s, trung vị {lat[len(lat)//2]:.0f} s, max {lat[-1]:.0f} s (giây log, ±1 s)")
print("KẾT LUẬN lần đầu:", "KHÔNG còn 500" if al and not any(k and k >= 500 for k in first) else "CÒN 5xx ở lần đầu" if al else "không có alert")
# ---END---

case "$MODE" in
  analyze) remote "${2:?từ UTC}" "${3:-}" 0 ;;
  run)
    S="${2:?s1|s5}"
    out="$(ssh "${O[@]}" "$(g SSH_TARGET_KALI01)" "bash ~/scenarios.sh $S" 2>&1)"; echo "$out" | grep -E '^###'
    start="$(grep -oE '^### [a-z0-9]+ bắt đầu [0-9TZ:-]+' <<<"$out" | awk '{print $NF}')"
    [[ -n "$start" ]] || { echo "không đọc được mốc bắt đầu từ kali01"; exit 1; }
    echo "mốc lệnh tấn công (kali01, UTC): $start — chờ alert gửi xong (≤ 600 s)…"
    sleep 20; remote "$start" "" 600 ;;
  *) echo "run|analyze"; exit 2 ;;
esac
