#!/usr/bin/env bash
# safe-restart-manager.sh — restart wazuh-manager chỉ KHI hàng đợi giao webhook của integratord đã rỗng,
# để không làm mất alert mà integratord chưa kịp đẩy (nguyên nhân sự cố mất 4 alert Active Response S4
# ngày 2026-12-03 — xem docs/phu-luc/nhat-ky-quyet-dinh.md 2026-12-04).
#
# NGUYÊN NHÂN (đo thực tế, không suy đoán): wazuh-integratord đọc /var/ossec/logs/alerts/alerts.json theo kiểu
# tail (một fd mở sẵn) và fork custom-socwebhook TUẦN TỰ cho mỗi alert cần đẩy. Khi SOAR chậm (mỗi alert ~12,5 s),
# vị trí đọc của integratord TỤT lại sau cuối file → tồn đọng. Lúc restart wazuh-manager, integratord bị giết và
# khởi động lại ở CUỐI file → toàn bộ alert chưa đọc/chưa gửi trong khoảng tồn đọng bị MẤT (03/12: ngưng ở 18:18:32Z,
# dòng kế tiếp trong integrations.log là ngày hôm sau).
#
# TÍN HIỆU "đã rỗng" (quan sát trực tiếp, không phụ thuộc nội dung alert):
#   lag_bytes = kích thước alerts.json − vị trí đọc (pos) của integratord trong /proc/<pid>/fdinfo/<fd>
#   inflight  = số tiến trình custom-socwebhook đang chạy (một lần gửi đang treo)
#   RỖNG := lag_bytes <= MARGIN  VÀ  inflight == 0, ổn định qua 2 lần đo liên tiếp.
#
# Dùng: safe-restart-manager.sh [--wait-timeout S] [--margin BYTES] [--poll S] [--force] [--check-only] [--no-restart]
#   --check-only : chỉ in trạng thái, exit 0 nếu đã rỗng / 2 nếu còn tồn đọng (không restart).
#   --force      : nếu hết --wait-timeout mà vẫn tồn đọng thì VẪN restart (ghi rõ cảnh báo + rủi ro mất alert).
#   --no-restart : đợi tới khi rỗng rồi DỪNG (không restart) — để script khác tự restart.
# Mặc định (không --force): hết thời gian chờ mà còn tồn đọng → KHÔNG restart, exit 3.
# Phải chạy bằng root (đọc fdinfo của integratord + restart dịch vụ).
set -euo pipefail

ALERTS=/var/ossec/logs/alerts/alerts.json
WAIT=900; MARGIN=4096; POLL=3; FORCE=0; CHECK=0; NORESTART=0
while [ $# -gt 0 ]; do
  case "$1" in
    --wait-timeout) WAIT=$2; shift 2;;
    --margin) MARGIN=$2; shift 2;;
    --poll) POLL=$2; shift 2;;
    --force) FORCE=1; shift;;
    --check-only) CHECK=1; shift;;
    --no-restart) NORESTART=1; shift;;
    *) echo "tham số lạ: $1" >&2; exit 64;;
  esac
done
[ "$(id -u)" -eq 0 ] || { echo "cần root" >&2; exit 1; }
log() { echo "$(date -u +%FT%TZ) safe-restart: $*"; }

integ_pid() { pgrep -f '/var/ossec/bin/wazuh-integratord' | head -1 || true; }

# vị trí đọc alerts.json của integratord; in "lag_bytes inflight" (lag=-1 nếu integratord không chạy)
qstate() {
  local pid fd pos size inflt tgt
  pid=$(integ_pid)
  inflt=$(pgrep -fc '/var/ossec/integrations/custom-socwebhook' 2>/dev/null || echo 0)
  if [ -z "$pid" ]; then echo "-1 $inflt"; return; fi
  fd=""
  for f in /proc/"$pid"/fd/*; do
    tgt=$(readlink "$f" 2>/dev/null || true)
    tgt=${tgt% (deleted)}   # sau restart Wazuh tạo lại alerts.json → fd cũ hiện "… (deleted)"
    case "$tgt" in */alerts/alerts.json) fd=${f##*/}; break;; esac
  done
  if [ -z "$fd" ]; then echo "-1 $inflt"; return; fi
  pos=$(awk '/^pos:/{print $2}' /proc/"$pid"/fdinfo/"$fd" 2>/dev/null || echo 0)
  size=$(stat -c %s "$ALERTS" 2>/dev/null || echo 0)
  echo "$((size - pos)) $inflt"
}

drained_once() {  # dùng biến LAG/INFLT toàn cục
  read -r LAG INFLT <<<"$(qstate)"
  # lag = -1 nghĩa là không đo được (integratord không chạy / không thấy fd) → coi như không có tồn đọng để chặn restart
  if [ "$LAG" -lt 0 ]; then return 0; fi
  [ "$LAG" -le "$MARGIN" ] && [ "$INFLT" -eq 0 ]
}

read -r LAG INFLT <<<"$(qstate)"
log "trạng thái đầu: lag_bytes=$LAG inflight=$INFLT (margin=$MARGIN)"

if [ "$CHECK" -eq 1 ]; then
  if drained_once && drained_once; then log "ĐÃ RỖNG — an toàn để restart."; exit 0
  else log "CÒN TỒN ĐỌNG (lag_bytes=$LAG inflight=$INFLT)."; exit 2; fi
fi

# Đợi rỗng (hai lần đo liên tiếp) tối đa WAIT giây
deadline=$(( $(date +%s) + WAIT ))
stable=0
while :; do
  if drained_once; then
    stable=$((stable+1))
    [ "$stable" -ge 2 ] && break
  else
    stable=0
    log "đợi hàng đợi rỗng… lag_bytes=$LAG inflight=$INFLT"
  fi
  if [ "$(date +%s)" -ge "$deadline" ]; then
    read -r LAG INFLT <<<"$(qstate)"
    if [ "$FORCE" -eq 1 ]; then
      log "CẢNH BÁO: hết $WAIT s mà còn tồn đọng (lag_bytes=$LAG inflight=$INFLT) — restart do --force; CHẤP NHẬN RỦI RO mất alert chưa gửi."
      break
    fi
    log "TỪ CHỐI restart: hết $WAIT s mà hàng đợi còn tồn đọng (lag_bytes=$LAG inflight=$INFLT). Đợi thêm hoặc dùng --force."
    exit 3
  fi
  sleep "$POLL"
done
log "hàng đợi đã rỗng (lag_bytes=$LAG inflight=$INFLT)."

if [ "$NORESTART" -eq 1 ]; then log "--no-restart: dừng, không restart."; exit 0; fi

log "restart wazuh-manager…"
systemctl restart wazuh-manager
sleep 5
log "wazuh-manager: $(systemctl is-active wazuh-manager)"
