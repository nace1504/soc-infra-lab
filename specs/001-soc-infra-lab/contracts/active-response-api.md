# Contract: Active Response qua Wazuh API (SOAR → wazuh01)

**Phiên bản contract**: 1.1.0 (2026-12-01, đang chạy; 1.0.0 = 2026-11-30 chỉ web01) · Kênh: [integration-channel.md](./integration-channel.md) (T01, `tag:soar → tag:wazuh:55000`)
· Kết quả chặn/gỡ báo về qua webhook: [webhook.md](./webhook.md) + `docs/01-ky-thuat/interface/CHANGELOG.md` (2026-11-29, 2026-12-01)

SOAR gọi Wazuh API trên `wazuh01` để chặn một IP trên agent. Endpoint giống nhau cho cả 2 agent, chỉ khác `agents_list`
và `command`:

| Agent | Hệ điều hành | `agents_list` | `command` (→ `ar.conf`) | Cơ chế chặn | Alert chặn / gỡ / lỗi |
|---|---|---|---|---|---|
| web01 | Ubuntu | `001` | `firewall-drop` (→ `firewall-drop900`) | iptables `INPUT` + `FORWARD` `-s <IP>/32 -j DROP` (chiều vào) | **651** / **652** / **100150** |
| dc01 | Windows Server 2022 | `002` | `netsh` (→ `netsh900`, `netsh.exe`) | Windows Firewall: 2 rule `WAZUH ACTIVE RESPONSE BLOCKED IP` (**In** + **Out**), `RemoteIP <IP>/32`, Block, mọi profile | **100151** / **100152** / **100150** |

Wazuh tự gỡ sau 900 s. Cấu hình: `scripts/wazuh01/configure.sh` bước 3b (`<active-response>` không có
`<level>/<rules_id>/<rules_group>` → chỉ chạy khi gọi API). Rule: `configs/wazuh/rules/100150-active-response.xml`.

## 1. Tài khoản và quyền (RBAC thật, đã tạo 2026-11-30)

| Thành phần | Giá trị |
|---|---|
| User Wazuh API | `soar_response` (id 100), `allow_run_as=false` |
| Mật khẩu | `${SOAR_RESPONSE_API_PASSWORD}` (`.env` host; giao cho SOAR qua kênh riêng, không ghi trong repo; đổi 2026-12-01) |
| Role | `soar_response` (id 100): chỉ gắn 2 policy dưới đây; user chỉ có role này |
| Policy `soar_response_ar_command` (id 100) | `{"actions":["active-response:command"],"resources":["agent:id:001","agent:id:002"],"effect":"allow"}` |
| Policy `soar_response_agent_read` (id 101) | `{"actions":["agent:read"],"resources":["agent:id:001","agent:id:002"],"effect":"allow"}` |
| Chế độ RBAC | `rbac_mode=white`: mọi thứ không cấp đều bị cấm |

Tạo hoặc cập nhật (idempotent) bằng `scripts/wazuh01/soar-response-rbac.sh`. Script chạy trên wazuh01, các mật khẩu
đưa vào qua stdin, không qua tham số dòng lệnh.

**Giới hạn của RBAC Wazuh 4.14.11**: `active-response:command` chỉ định danh được theo `agent:id` / `agent:group`,
**không** theo tên lệnh. Vì vậy `soar_response` chạy được mọi lệnh AR có trong `ar.conf` (hiện có `firewall-drop900`,
`netsh900`, `restart-wazuh0`, `restart-ossec0`) và mọi script `!<tên>` trong `active-response/bin` của agent 001/002.
Nếu cần khoá theo lệnh thì phải làm ở tầng khác (proxy/API Manager). Phạm vi agent đã khoá đúng (xem §5).

## 2. Kết nối

- URL: `https://${WAZUH_TAILNET_FQDN}:55000` (SAN của chứng chỉ có FQDN và IP tailnet). Kiểm chứng chỉ bằng `root-ca.pem`
  (SHA-256 `1C:48:2D:F7:1F:2B:B2:5D:2B:88:05:8F:FF:31:97:E2:CC:52:EA:A3:FC:97:6A:3A:6D:0E:EF:FB:AE:72:B9:65`, `docs/01-ky-thuat/interface/root-ca.pem`). **Không dùng `-k`.**
- ACL tailnet: `tag:soar → tag:wazuh:55000,9200` accept. Policy đang chạy khớp `configs/tailscale/policy.hujson`,
  `POST /acl/validate` → `{}` (mọi test pass, 2026-11-30). Trên wazuh01, ufw `before.rules` [T1] cho
  `-i tailscale0 --dports 55000,9200`.
- Token JWT hết hạn sau 900 s (`auth_token_exp_timeout`).
- dc01 (002) chỉ chạy ở profile `ad`, web01 (001) chỉ ở profile `web` (host không đủ RAM cho cả hai). Gọi tới agent
  đang tắt → `error:1`, `failed_items` mã **1707** (§4).

## 3. Gọi chặn

```bash
TOKEN=$(curl -s --cacert root-ca.pem -u "soar_response:$SOAR_RESPONSE_API_PASSWORD" \
  -X POST "https://$WAZUH_TAILNET_FQDN:55000/security/user/authenticate?raw=true")
# web01
curl -s --cacert root-ca.pem -X PUT "https://$WAZUH_TAILNET_FQDN:55000/active-response?agents_list=001" \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"command":"firewall-drop","arguments":[],"alert":{"data":{"srcip":"<IP>"}}}'
# dc01
curl -s --cacert root-ca.pem -X PUT "https://$WAZUH_TAILNET_FQDN:55000/active-response?agents_list=002" \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"command":"netsh","arguments":[],"alert":{"data":{"srcip":"<IP>"}}}'
```

Bắt buộc:
- **Luôn truyền `agents_list`** (`001` = web01, `002` = dc01). Nếu bỏ, Wazuh hiểu là *mọi agent được phép* và gửi lệnh
  tới cả 001 lẫn 002 (đã thấy khi test N4). **Mỗi lần gọi chỉ một agent**: `command` khác nhau theo agent.
- IP **phải** nằm ở `alert.data.srcip`. Đặt ở `arguments` thì không chặn được gì và sinh alert 100150.
- `command` là `firewall-drop` (001) hoặc `netsh` (002). Không dùng `!firewall-drop` / `!netsh.exe`: dạng `!` không có
  timeout → không tự gỡ, và với firewall-drop gọi lặp thì rule iptables bị nhân đôi.

## 4. Phản hồi và hành vi (đo thật: web01 2026-11-29/30, dc01 2026-12-01)

| Tình huống | HTTP / body | Trên agent | Alert → webhook (001 / 002) |
|---|---|---|---|
| Chặn lần đầu | 200, `error:0`, `affected_items:["<agent>"]`, "AR command was sent to all agents" | `check_keys` → `continue`; 001: iptables thêm DROP; 002: thêm 2 rule netsh (In + Out) | 651 / 100151 (`data.srcip`) |
| Gọi lặp khi đang chặn | 200, y hệt lần đầu | `check_keys` → `abort` (`Aborted`), **không** thêm rule trùng (cả iptables lẫn netsh); **đồng hồ 900 s đặt lại** | 651 / 100151 (vẫn bắn) |
| Hết 900 s | (không gọi) | execd `delete`; 001: iptables gỡ; 002: xoá cả 2 rule netsh | 652 / 100152 (`data.srcip`) |
| IP sai chỗ hoặc thiếu | 200, `error:0` | `Cannot read 'srcip'…`, không chặn, không có lệnh gỡ muộn | 100150 (không có `data`) + 651 / 100151 (không có `data.srcip`) |
| Agent offline | 200, `error:1`, `failed_items:[{code:1707,id:["<agent>"]}]` | — | — |
| Agent ngoài phạm vi (000, 003…) | **403**, `error:4000` "Permission denied: Resource type: agent:id" | — | — |

`error:0` chỉ có nghĩa là **đã gửi** tới agent. Để xác nhận đã chặn, SOAR phải thấy 651 (001) hoặc 100151 (002) **có**
`data.srcip`, và không có 100150 cùng agent cùng giây. Trường: IP = `alert.data.srcip`; agent = `alert.agent.name` /
`alert.agent.id`; script = `alert.data.parameters.program`.

Khác biệt dc01 (Windows) cần biết khi parse:
- Không có rule mặc định của Wazuh cho netsh (chỉ có 657 chung cho mọi script AR, kể cả `restart-wazuh.exe`), nên lab
  thêm **100151/100152**; 651/652 **không** bắn cho dc01.
- `full_log` mang giờ **địa phương của dc01 (UTC+7)**, còn `alert.timestamp` là UTC.
- `location` = `active-response\\active-responses.log` (web01: `/var/ossec/logs/active-responses.log`).
- Dòng lỗi: dc01 `…/netsh.exe: Cannot read 'srcip' from data`; web01 `…/firewall-drop: Cannot read 'srcip' from data or
  invalid IP format`. Rule 100150 khớp chung `: Cannot read 'srcip'`.
- netsh chặn **cả hai chiều** (In + Out); firewall-drop chỉ chiều vào.

## 5. Kiểm âm tính bằng `soar_response` (2026-11-30)

| # | Gọi | Kết quả |
|---|---|---|
| N1 | `GET /agents` (không lọc) | 200, **chỉ trả 001, 002** (RBAC lọc; không thấy 000) |
| N2 | `GET /agents?agents_list=000` | 403 / 4000 |
| N3 | `PUT /active-response?agents_list=000` | 403 / 4000 |
| N4 | `PUT /active-response` (không `agents_list`) | 200, gửi tới 001 (002 offline → 1707). Vẫn trong phạm vi, nhưng **cấm dùng**, xem §3 |
| N5 | `PUT /active-response?agents_list=003` | 403 / 4000 |
| N6, N7 | `GET /security/users`, `GET /security/roles` | 200, **danh sách rỗng** (RBAC lọc) |
| N8 | `PUT /security/users/100` (đổi mật khẩu chính mình) | 403 / 4000 |
| N9 | `POST /agents` | 403 / 4000 |
| N10 | `DELETE /agents?agents_list=999…` | 403 / 4000 |
| N11 | `PUT /agents/001/restart` | 403 / 4000 |
| N12–N14 | `GET /manager/info`, `/manager/configuration`, `/cluster/status` | 403 / 4000 |
| N15 | `POST /security/user/authenticate/run_as` | 401 |
| N16, N17 | `GET /rules`, `PUT /logtest` | 403 / 4000 |
| P1 | `GET /agents?agents_list=001,002` | 200 (001, 002) |

Các endpoint liệt kê (N1, N6, N7) của Wazuh trả 200 kèm danh sách đã lọc theo RBAC, không trả 403. Không có dữ liệu
hay thao tác nào ngoài agent 001/002 lọt ra.

## 6. Mẫu thật dc01 / netsh (2026-11-30 UTC, tài khoản `soar_response`, IP test `10.10.30.250` / `10.10.30.251`)

Body webhook dựng lại từ `alerts.json` bằng đúng cách `custom-socwebhook.py` tạo body (bọc `source`/`source_mode`,
`json.dumps` gọn, `ensure_ascii=False`); id khớp các lần gửi HTTP 202 trong `integrations.log`. Response API lược bớt header
bảo mật chung (`strict-transport-security`, `x-frame-options`, …).

### 6a. Chặn lần đầu (17:14:53Z)

```
PUT /active-response?agents_list=002
{"command":"netsh","arguments":[],"alert":{"data":{"srcip":"10.10.30.250"}}}
→ HTTP/1.1 200 OK
{"data": {"affected_items": ["002"], "total_affected_items": 1, "total_failed_items": 0, "failed_items": []}, "message": "AR command was sent to all agents", "error": 0}
```
AR log dc01 (giờ dc01):
```
2026/12/01 00:14:54 active-response/bin/netsh.exe: Starting
2026/12/01 00:14:54 active-response/bin/netsh.exe: {"version":1,"origin":{"name":null,"module":"wazuh-execd"},"command":"add","parameters":{"extra_args":[],"alert":{"data":{"srcip":"10.10.30.250"}},"program":"active-response/bin/netsh.exe"}}
2026/12/01 00:14:54 active-response/bin/netsh.exe: {"version":1,"origin":{"name":"netsh.exe","module":"active-response"},"command":"check_keys","parameters":{"keys":["10.10.30.250"]}}
2026/12/01 00:14:54 active-response/bin/netsh.exe: {"version":1,"origin":{"name":null,"module":"wazuh-execd"},"command":"continue","parameters":{"extra_args":[],"alert":{"data":{"srcip":"10.10.30.250"}},"program":"active-response/bin/netsh.exe"}}
2026/12/01 00:14:55 active-response/bin/netsh.exe: Ended
```
`netsh advfirewall firewall show rule name=all verbose` (lọc): 2 rule `WAZUH ACTIVE RESPONSE BLOCKED IP` — `Direction: Out`
và `Direction: In`; `Enabled: Yes`, `Profiles: Domain,Private,Public`, `RemoteIP: 10.10.30.250/32`, `Protocol: Any`,
`Action: Block`. Webhook `rule=100151 alert=1796058894.4935907 lần 1: HTTP 202`:
```json
{"source":"wazuh","source_mode":"live","alert":{"timestamp":"2026-11-30T17:14:54.204+0000","rule":{"level":3,"description":"Host Blocked by netsh Active Response","id":"100151","firedtimes":2,"mail":false,"groups":["soc_lab","active_response"],"pci_dss":["11.4"],"nist_800_53":["SI.4"]},"agent":{"id":"002","name":"dc01","ip":"10.10.30.10"},"manager":{"name":"wazuh01"},"id":"1796058894.4935907","full_log":"2026/12/01 00:14:54 active-response/bin/netsh.exe: {\"version\":1,\"origin\":{\"name\":null,\"module\":\"wazuh-execd\"},\"command\":\"add\",\"parameters\":{\"extra_args\":[],\"alert\":{\"data\":{\"srcip\":\"10.10.30.250\"}},\"program\":\"active-response/bin/netsh.exe\"}}","decoder":{"parent":"ar_log_json","name":"ar_log_json"},"data":{"srcip":"10.10.30.250","version":"1","origin":{"name":"null","module":"wazuh-execd"},"command":"add","parameters":{"extra_args":[],"alert":{"data":{"srcip":"10.10.30.250"}},"program":"active-response/bin/netsh.exe"}},"location":"active-response\\active-responses.log"}}
```

### 6b. Gọi trùng khi đang chặn (17:15:49Z)

Request giống 6a; response giống hệt 6a (HTTP 200, `error:0`). AR log dc01:
```
2026/12/01 00:15:50 active-response/bin/netsh.exe: Starting
2026/12/01 00:15:50 active-response/bin/netsh.exe: {"version":1,"origin":{"name":null,"module":"wazuh-execd"},"command":"add","parameters":{"extra_args":[],"alert":{"data":{"srcip":"10.10.30.250"}},"program":"active-response/bin/netsh.exe"}}
2026/12/01 00:15:50 active-response/bin/netsh.exe: {"version":1,"origin":{"name":"netsh.exe","module":"active-response"},"command":"check_keys","parameters":{"keys":["10.10.30.250"]}}
2026/12/01 00:15:50 active-response/bin/netsh.exe: {"version":1,"origin":{"name":null,"module":"wazuh-execd"},"command":"abort","parameters":{"extra_args":[],"alert":{"data":{"srcip":"10.10.30.250"}},"program":"active-response/bin/netsh.exe"}}
2026/12/01 00:15:50 active-response/bin/netsh.exe: Aborted
```
Rule netsh vẫn đúng **2** (không trùng). 100151 vẫn bắn: `alert=1796058950.5344721`, webhook HTTP 202.

### 6c. Hết 900 s, tự gỡ (17:30:51Z = 900 s sau 6b)

```
2026/12/01 00:30:51 active-response/bin/netsh.exe: Starting
2026/12/01 00:30:51 active-response/bin/netsh.exe: {"version":1,"origin":{"name":null,"module":"wazuh-execd"},"command":"delete","parameters":{"extra_args":[],"alert":{"data":{"srcip":"10.10.30.250"}},"program":"active-response/bin/netsh.exe"}}
2026/12/01 00:30:51 active-response/bin/netsh.exe: Ended
```
Rule netsh khớp `WAZUH`/`10.10.30.250`: **0**. Webhook `rule=100152 alert=1796059851.8832815 lần 1: HTTP 202`:
```json
{"source":"wazuh","source_mode":"live","alert":{"timestamp":"2026-11-30T17:30:51.552+0000","rule":{"level":3,"description":"Host Unblocked by netsh Active Response","id":"100152","firedtimes":1,"mail":false,"groups":["soc_lab","active_response"],"pci_dss":["11.4"],"nist_800_53":["SI.4"]},"agent":{"id":"002","name":"dc01","ip":"10.10.30.10"},"manager":{"name":"wazuh01"},"id":"1796059851.8832815","full_log":"2026/12/01 00:30:51 active-response/bin/netsh.exe: {\"version\":1,\"origin\":{\"name\":null,\"module\":\"wazuh-execd\"},\"command\":\"delete\",\"parameters\":{\"extra_args\":[],\"alert\":{\"data\":{\"srcip\":\"10.10.30.250\"}},\"program\":\"active-response/bin/netsh.exe\"}}","decoder":{"parent":"ar_log_json","name":"ar_log_json"},"data":{"srcip":"10.10.30.250","version":"1","origin":{"name":"null","module":"wazuh-execd"},"command":"delete","parameters":{"extra_args":[],"alert":{"data":{"srcip":"10.10.30.250"}},"program":"active-response/bin/netsh.exe"}},"location":"active-response\\active-responses.log"}}
```

### 6d. Lỗi srcip (17:14:03Z)

```
PUT /active-response?agents_list=002
{"command":"netsh","arguments":["10.10.30.251"]}
→ HTTP/1.1 200 OK
{"data": {"affected_items": ["002"], "total_affected_items": 1, "total_failed_items": 0, "failed_items": []}, "message": "AR command was sent to all agents", "error": 0}
```
```
2026/12/01 00:14:04 active-response/bin/netsh.exe: Starting
2026/12/01 00:14:04 active-response/bin/netsh.exe: {"version":1,"origin":{"name":null,"module":"wazuh-execd"},"command":"add","parameters":{"extra_args":["10.10.30.251"],"alert":{},"program":"active-response/bin/netsh.exe"}}
2026/12/01 00:14:04 active-response/bin/netsh.exe: Cannot read 'srcip' from data
```
Không có rule netsh nào được tạo; không có lệnh gỡ muộn. Hai alert cùng giây, cả hai webhook HTTP 202:
```json
{"source":"wazuh","source_mode":"live","alert":{"timestamp":"2026-11-30T17:14:03.719+0000","rule":{"level":3,"description":"Active Response thất bại — không đọc được srcip (không chặn IP nào)","id":"100150","firedtimes":1,"mail":false,"groups":["soc_lab","active_response","ar_failed"]},"agent":{"id":"002","name":"dc01","ip":"10.10.30.10"},"manager":{"name":"wazuh01"},"id":"1796058843.4678439","full_log":"2026/12/01 00:14:04 active-response/bin/netsh.exe: Cannot read 'srcip' from data","decoder":{"parent":"ar_log_json","name":"ar_log_json"},"location":"active-response\\active-responses.log"}}
```
```json
{"source":"wazuh","source_mode":"live","alert":{"timestamp":"2026-11-30T17:14:03.719+0000","rule":{"level":3,"description":"Host Blocked by netsh Active Response","id":"100151","firedtimes":1,"mail":false,"groups":["soc_lab","active_response"],"pci_dss":["11.4"],"nist_800_53":["SI.4"]},"agent":{"id":"002","name":"dc01","ip":"10.10.30.10"},"manager":{"name":"wazuh01"},"id":"1796058843.4677832","full_log":"2026/12/01 00:14:04 active-response/bin/netsh.exe: {\"version\":1,\"origin\":{\"name\":null,\"module\":\"wazuh-execd\"},\"command\":\"add\",\"parameters\":{\"extra_args\":[\"10.10.30.251\"],\"alert\":{},\"program\":\"active-response/bin/netsh.exe\"}}","decoder":{"parent":"ar_log_json","name":"ar_log_json"},"data":{"version":"1","origin":{"name":"null","module":"wazuh-execd"},"command":"add","parameters":{"extra_args":["10.10.30.251"],"program":"active-response/bin/netsh.exe"}},"location":"active-response\\active-responses.log"}}
```
