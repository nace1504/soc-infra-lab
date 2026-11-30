# Contract: Active Response qua Wazuh API (SOAR → wazuh01)

**Phiên bản contract**: 1.0.0 (2026-11-30, đang chạy) · Kênh: [integration-channel.md](./integration-channel.md) (T01, `tag:soar → tag:wazuh:55000`)
· Kết quả chặn/gỡ báo về qua webhook: [webhook.md](./webhook.md) + `docs/interface/CHANGELOG.md` (2026-11-29)

SOAR gọi Wazuh API trên `wazuh01` để chặn một IP nguồn trên agent bằng `firewall-drop` (iptables `INPUT`/`FORWARD DROP`).
Wazuh tự gỡ sau 900 s. Kết quả được báo về SOAR bằng alert 651 / 652 / 100150 qua webhook.

## 1. Tài khoản và quyền (RBAC thật, đã tạo 2026-11-30)

| Thành phần | Giá trị |
|---|---|
| User Wazuh API | `soar_response` (id 100), `allow_run_as=false` |
| Mật khẩu | `${SOAR_RESPONSE_API_PASSWORD}` (`.env` host; giao cho SOAR qua kênh riêng, không ghi trong repo) |
| Role | `soar_response` (id 100): chỉ gắn 2 policy dưới đây; user chỉ có role này |
| Policy `soar_response_ar_command` (id 100) | `{"actions":["active-response:command"],"resources":["agent:id:001","agent:id:002"],"effect":"allow"}` |
| Policy `soar_response_agent_read` (id 101) | `{"actions":["agent:read"],"resources":["agent:id:001","agent:id:002"],"effect":"allow"}` |
| Chế độ RBAC | `rbac_mode=white`: mọi thứ không cấp đều bị cấm |

Tạo hoặc cập nhật (idempotent) bằng `scripts/wazuh01/soar-response-rbac.sh`. Script chạy trên wazuh01, các mật khẩu
đưa vào qua stdin, không qua tham số dòng lệnh.

**Giới hạn của RBAC Wazuh 4.14.11**: `active-response:command` chỉ định danh được theo `agent:id` / `agent:group`,
**không** theo tên lệnh. Vì vậy `soar_response` chạy được mọi lệnh AR có trong `ar.conf` (hiện có `firewall-drop900`,
`restart-wazuh0`, `restart-ossec0`) và mọi script `!<tên>` trong `active-response/bin` của agent 001/002.
Nếu cần khoá theo lệnh thì phải làm ở tầng khác (proxy/API Manager). Phạm vi agent đã khoá đúng (xem §4).

## 2. Kết nối

- URL: `https://${WAZUH_TAILNET_FQDN}:55000` (SAN của chứng chỉ có FQDN và IP tailnet). Kiểm chứng chỉ bằng `root-ca.pem`
  (SHA-256 `c0ad3448…6e44016`, `docs/interface/root-ca.pem`). **Không dùng `-k`.**
- ACL tailnet: `tag:soar → tag:wazuh:55000,9200` accept. Policy đang chạy khớp `configs/tailscale/policy.hujson`,
  `POST /acl/validate` → `{}` (mọi test pass, 2026-11-30). Trên wazuh01, ufw `before.rules` [T1] cho
  `-i tailscale0 --dports 55000,9200`.
- Token JWT hết hạn sau 900 s (`auth_token_exp_timeout`).

## 3. Gọi chặn

```bash
TOKEN=$(curl -s --cacert root-ca.pem -u "soar_response:$SOAR_RESPONSE_API_PASSWORD" \
  -X POST "https://$WAZUH_TAILNET_FQDN:55000/security/user/authenticate?raw=true")
curl -s --cacert root-ca.pem -X PUT "https://$WAZUH_TAILNET_FQDN:55000/active-response?agents_list=001" \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"command":"firewall-drop","arguments":[],"alert":{"data":{"srcip":"<IP>"}}}'
```

Bắt buộc:
- **Luôn truyền `agents_list`** (`001` = web01, `002` = dc01). Nếu bỏ, Wazuh hiểu là *mọi agent được phép* và gửi lệnh
  tới cả 001 lẫn 002 (đã thấy khi test N4).
- IP **phải** nằm ở `alert.data.srcip`. Đặt ở `arguments` thì không chặn được gì và sinh alert 100150.
- `command` là `firewall-drop` (ánh xạ `firewall-drop900`). Không dùng `!firewall-drop`, vì dạng đó không có timeout:
  không tự gỡ, và gọi lặp thì rule iptables bị nhân đôi.

## 4. Phản hồi và hành vi (đo thật 2026-11-29/30)

| Tình huống | HTTP / body | Trên agent | Alert → webhook |
|---|---|---|---|
| Chặn lần đầu | 200, `error:0`, `affected_items:["001"]`, "AR command was sent to all agents" | `check_keys` → `continue`, iptables thêm DROP | 651 (`data.srcip`) |
| Gọi lặp khi đang chặn | 200, y hệt lần đầu | `check_keys` → `abort`, không nhân đôi; **đồng hồ 900 s đặt lại** | 651 (vẫn bắn) |
| Hết 900 s | (không gọi) | execd `delete`, iptables gỡ | 652 (`data.srcip`) |
| IP sai chỗ hoặc thiếu | 200, `error:0` | `Cannot read 'srcip'…`, không chặn | 100150 (không có `data`) + 651 (không có `data.srcip`) |
| Agent offline (vd. 002) | 200, `error:1`, `failed_items:[{code:1707,id:["002"]}]` | — | — |
| Agent ngoài phạm vi (000, 003…) | **403**, `error:4000` "Permission denied: Resource type: agent:id" | — | — |

`error:0` chỉ có nghĩa là **đã gửi** tới agent. Để xác nhận đã chặn, SOAR phải thấy 651 **có** `data.srcip`, và không có
100150 cùng agent cùng giây. Trường: IP = `alert.data.srcip`; agent = `alert.agent.name` / `alert.agent.id`.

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
