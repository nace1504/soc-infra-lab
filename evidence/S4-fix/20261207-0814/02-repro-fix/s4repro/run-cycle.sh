#!/bin/bash
# run-cycle.sh LABEL TRACK_IP MODE BACKLOG_N   (runs on wazuh01 as root)
#   MODE = unguarded | guarded
# One reproduction cycle: build a backlog of forwardable AR alerts, fire the tracked S4 AR (firewall-drop),
# confirm its 651 is GENERATED but NOT YET DELIVERED (still queued), then restart wazuh-manager either
# unguarded (reproduces 2026-12-03 loss) or via safe-restart-manager.sh (the fix). Then report whether the
# tracked 651 was DELIVERED to the (slow, simulated-SOAR) mock.
set -u
LABEL=$1; TRACK_IP=$2; MODE=$3; BACKLOG_N=$4
API=https://127.0.0.1:55000
TOKEN=$(cat /tmp/s4repro/token)
MOCK=/tmp/s4repro/slow-mock-recv.jsonl
ALERTS=/var/ossec/logs/alerts/alerts.json
OUT=/tmp/s4repro/$LABEL; mkdir -p "$OUT"
exec > >(tee "$OUT/cycle.log") 2>&1
echo "######## CYCLE $LABEL  track_ip=$TRACK_IP mode=$MODE backlog_n=$BACKLOG_N  $(date -u +%FT%TZ) ########"

ar() { curl -sk -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -X PUT "$API/active-response?agents_list=001" \
  -d "{\"command\":\"firewall-drop\",\"arguments\":[],\"alert\":{\"data\":{\"srcip\":\"$1\"}}}" >/dev/null; }

qstate() { # echo "lag_bytes inflight"
  local pid fd pos size inflt tgt
  pid=$(pgrep -f '/var/ossec/bin/wazuh-integratord' | head -1)
  inflt=$(pgrep -fc '/var/ossec/integrations/custom-socwebhook' 2>/dev/null || echo 0)
  [ -z "$pid" ] && { echo "-1 $inflt"; return; }
  fd=""
  for f in /proc/$pid/fd/*; do tgt=$(readlink "$f" 2>/dev/null); tgt=${tgt% (deleted)}; case "$tgt" in */alerts/alerts.json) fd=${f##*/}; break;; esac; done
  [ -z "$fd" ] && { echo "-1 $inflt"; return; }
  pos=$(awk '/^pos:/{print $2}' /proc/$pid/fdinfo/$fd 2>/dev/null); size=$(stat -c %s "$ALERTS")
  echo "$((size-pos)) $inflt"
}
delivered() { local c; c=$(grep -c "\"alert_id\": \"$1\"" "$MOCK" 2>/dev/null); echo "${c:-0}"; }

# 1. backlog of forwardable AR alerts (repeat on one dummy IP -> each 'add' line still raises a 651)
echo "-- firing $BACKLOG_N backlog AR blocks (dummy 10.10.10.240) --"
for i in $(seq 1 "$BACKLOG_N"); do ar 10.10.10.240; sleep 0.3; done

# 2. tracked S4 AR block (distinct IP so its 651 is identifiable)
echo "-- firing tracked AR block ($TRACK_IP) --"; ar "$TRACK_IP"
sleep 3

# 3. identify the tracked 651 alert id (newest 651 bearing this srcip)
TID=$(grep -F "\"srcip\":\"$TRACK_IP\"" "$ALERTS" | grep -F '"id":"651"' | grep -oE '"id":"[0-9]+\.[0-9]+"' | tail -1 | cut -d'"' -f4)
read LAG INFLT <<<"$(qstate)"
DNOW=$(delivered "$TID")
echo "TRACKED alert_id=$TID"
echo "PRECHECK: generated=$([ -n "$TID" ] && echo YES || echo NO)  delivered_now=$DNOW  lag_bytes=$LAG  inflight=$INFLT"
if [ -z "$TID" ]; then echo "ABORT: tracked 651 not generated"; exit 10; fi
if [ "$DNOW" -ne 0 ]; then echo "WARN: tracked already delivered before restart (backlog too small for a clean repro)"; fi

# 4. restart
if [ "$MODE" = unguarded ]; then
  echo ">>> UNGUARDED: systemctl restart wazuh-manager (reproduces 2026-12-03)"
  systemctl restart wazuh-manager
else
  echo ">>> GUARDED: safe-restart-manager.sh"
  /opt/soc-lab/scripts/wazuh01/safe-restart-manager.sh --wait-timeout 300 --poll 3 --margin 4096
  echo "guard exit=$?"
fi

# 5. settle, then re-check delivery of the tracked alert
sleep 15
DAFTER=$(delivered "$TID")
read LAG2 INFLT2 <<<"$(qstate)"
VERDICT=$([ "$DAFTER" -gt 0 ] && echo DELIVERED || echo LOST)
echo "RESULT $LABEL: tracked=$TID generated=YES delivered_after=$DAFTER => $VERDICT  (post lag_bytes=$LAG2 inflight=$INFLT2)"
echo "$LABEL mode=$MODE track_ip=$TRACK_IP alert_id=$TID generated=YES delivered=$DAFTER verdict=$VERDICT" > "$OUT/result.txt"
echo "######## END CYCLE $LABEL ########"
