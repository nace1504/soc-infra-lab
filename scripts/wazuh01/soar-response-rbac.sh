#!/usr/bin/env bash
# soar-response-rbac.sh — tạo tài khoản Wazuh API "soar_response" cho SOAR gọi Active Response (2026-11-30).
# Chạy TRÊN wazuh01, idempotent. Bí mật KHÔNG qua tham số dòng lệnh: script đọc biến môi trường
#   ADMIN_PW  — mật khẩu user API admin "wazuh" (WAZUH_API_PASSWORD trong .env host)
#   SR_PW     — mật khẩu cho "soar_response"   (SOAR_RESPONSE_API_PASSWORD trong .env host)
# (host đẩy hai biến này qua stdin của `ssh … bash -s`, xem docs/01-ky-thuat/interface/README.md / contract active-response-api.md).
#
# Quyền cấp (rbac_mode=white → mọi thứ không cấp đều bị cấm):
#   policy soar_response_ar_command : active-response:command  trên agent:id:001, agent:id:002
#   policy soar_response_agent_read : agent:read               trên agent:id:001, agent:id:002
#   role   soar_response            : đúng 2 policy trên; user soar_response chỉ có role này, allow_run_as=false.
set -euo pipefail
API=https://127.0.0.1:55000
: "${ADMIN_PW:?thiếu ADMIN_PW}"; : "${SR_PW:?thiếu SR_PW}"
U=soar_response; ROLE=soar_response
AGENTS='"agent:id:001","agent:id:002"'
TOKEN=$(curl -sk -u "wazuh:$ADMIN_PW" -X POST "$API/security/user/authenticate?raw=true"); unset ADMIN_PW
[[ ${#TOKEN} -gt 50 ]] || { echo "đăng nhập admin thất bại"; exit 1; }
api() { curl -sk -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' "$@"; }
jget() { python3 -c "import sys,json; d=json.load(sys.stdin); print($1)"; }
ok() { python3 -c 'import sys,json; d=json.load(sys.stdin); sys.exit(0 if d.get("error")==0 else 1)'; }

# 1. user
uid=$(api "$API/security/users?search=$U" | jget "next((str(x['id']) for x in d['data']['affected_items'] if x['username']=='$U'),'')")
if [[ -z "$uid" ]]; then
  body=$(U="$U" P="$SR_PW" python3 -c 'import json,os; print(json.dumps({"username":os.environ["U"],"password":os.environ["P"]}))')
  r=$(api -X POST "$API/security/users" -d "$body"); unset body
  echo "$r" | ok || { echo "tạo user lỗi: $(echo "$r" | jget "d.get('data',{}).get('failed_items') or d.get('detail')")"; exit 1; }
  uid=$(echo "$r" | jget "d['data']['affected_items'][0]['id']"); echo "tạo user $U id=$uid"
else
  body=$(P="$SR_PW" python3 -c 'import json,os; print(json.dumps({"password":os.environ["P"]}))')
  api -X PUT "$API/security/users/$uid" -d "$body" | ok && echo "user $U id=$uid đã có — đặt lại mật khẩu theo .env"; unset body
fi
unset SR_PW
api -X PUT "$API/security/users/$uid/run_as?allow_run_as=false" | ok

# 2. policy (tạo nếu thiếu; nếu có thì ghi đè nội dung cho khớp)
pol() {  # pol <name> <action>
  local name=$1 action=$2 pid body
  body="{\"name\":\"$name\",\"policy\":{\"actions\":[\"$action\"],\"resources\":[$AGENTS],\"effect\":\"allow\"}}"
  pid=$(api "$API/security/policies?search=$name" | jget "next((str(x['id']) for x in d['data']['affected_items'] if x['name']=='$name'),'')")
  if [[ -z "$pid" ]]; then
    pid=$(api -X POST "$API/security/policies" -d "$body" | jget "d['data']['affected_items'][0]['id']")
  else
    api -X PUT "$API/security/policies/$pid" -d "$body" >/dev/null
  fi
  echo "$pid"
}
p1=$(pol soar_response_ar_command active-response:command); p2=$(pol soar_response_agent_read agent:read)
echo "policy soar_response_ar_command id=$p1, soar_response_agent_read id=$p2"

# 3. role: đúng 2 policy trên
rid=$(api "$API/security/roles?search=$ROLE" | jget "next((str(x['id']) for x in d['data']['affected_items'] if x['name']=='$ROLE'),'')")
[[ -n "$rid" ]] || rid=$(api -X POST "$API/security/roles" -d "{\"name\":\"$ROLE\"}" | jget "d['data']['affected_items'][0]['id']")
extra=$(api "$API/security/roles?role_ids=$rid" | jget "','.join(str(p) for p in d['data']['affected_items'][0]['policies'] if p not in ($p1,$p2))")
[[ -z "$extra" ]] || api -X DELETE "$API/security/roles/$rid/policies?policy_ids=$extra" >/dev/null
api -X POST "$API/security/roles/$rid/policies?policy_ids=$p1,$p2" >/dev/null || true   # đã gắn → lỗi trùng, bỏ qua
echo "role $ROLE id=$rid"

# 4. user chỉ có role soar_response
extra=$(api "$API/security/users?user_ids=$uid" | jget "','.join(str(r) for r in d['data']['affected_items'][0]['roles'] if r!=$rid)")
[[ -z "$extra" ]] || { api -X DELETE "$API/security/users/$uid/roles?role_ids=$extra" >/dev/null; echo "gỡ role thừa: $extra"; }
api -X POST "$API/security/users/$uid/roles?role_ids=$rid" >/dev/null || true

# 5. in trạng thái cuối (không có bí mật)
echo "== user";   api "$API/security/users?user_ids=$uid&select=username,roles,allow_run_as" | jget "d['data']['affected_items']"
echo "== role";   api "$API/security/roles?role_ids=$rid" | jget "d['data']['affected_items']"
echo "== policy"; api "$API/security/policies?policy_ids=$p1,$p2" | jget "d['data']['affected_items']"
