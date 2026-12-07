# Kiểm tra trước khi Quang kết nối lại EDR (Wazuh API :55000) — 2026-12-07

- **Chỉ KIỂM TRA, không sửa gì.** Chạy trên wazuh01 (profile lab hiện tại = `web`: fw01, wazuh01, web01, kali01 bật; **dc01 TẮT**).
- Lệnh đọc: `agent_control -l`; Wazuh API `:55000` (admin `wazuh` + `soar_response`, `--cacert root-ca.pem`, mật khẩu qua
  curl-config 600 đã shred); guard `safe-restart-manager.sh --check-only` (không restart).

---

## 1. Trạng thái Wazuh agent dc01 — **KHÔNG (Disconnected)**
`/var/ossec/bin/agent_control -l`:
```
ID: 000, Name: wazuh01 (server), IP: 127.0.0.1, Active/Local
ID: 001, Name: web01,  IP: any, Active
ID: 002, Name: dc01,   IP: any, Disconnected
```
→ **dc01 (agent 002) = Disconnected** (web01 Active). Phù hợp: profile `web` đang bật, **VM dc01 đang tắt**.
**S7 chưa chạy được** cho tới khi dc01 bật lại và agent 002 connected (Quang/đội lab kết nối lại).

## 2. soar_response còn quyền xem agent web01 và dc01? — **CÓ**
RBAC (admin đọc):
- User `soar_response` có role `soar_response` (id 100) → policies **[100, 101]**.
- policy 100 `soar_response_ar_command`: `{"actions":["active-response:command"],"resources":["agent:id:001","agent:id:002"],"effect":"allow"}`
- policy 101 `soar_response_agent_read`: `{"actions":["agent:read"],"resources":["agent:id:001","agent:id:002"],"effect":"allow"}`

Kiểm thực nghiệm (đăng nhập **bằng chính `soar_response`**, gọi `GET /agents?agents_list=001,002`):
```
total_affected = 2
  agent 001 web01 active
  agent 002 dc01  disconnected
  error = 0  (All selected agents information was returned)
```
→ **CÓ**: `soar_response` đọc được cả web01 (001) và dc01 (002). Quyền `agent:read` trên 001/002 còn nguyên.
(dc01 hiện disconnected là trạng thái agent — không phải mất quyền; quyền xem vẫn còn.)

## 3. Đường gửi AR 651/652 qua integratord — **THÔNG (không kẹt)**
Guard `safe-restart-manager.sh --check-only` (đọc hàng đợi hiện tại, không restart):
```
2026-12-07T10:15:14Z safe-restart: trạng thái đầu: lag_bytes=3970 inflight=0 (margin=4096)
2026-12-07T10:15:14Z safe-restart: ĐÃ RỖNG — an toàn để restart.
guard_exit=0
```
- `lag_bytes = 3970` (< margin 4096) = integratord đọc gần kịp đuôi `alerts.json` (chỉ còn phần ghi dở nhỏ).
- `inflight custom-socwebhook = 0` = không có tiến trình gửi nào đang treo.
- Guard kết luận **ĐÃ RỖNG / exit 0**.
→ **THÔNG**: hàng đợi integratord đang rỗng, không tồn đọng → AR 651/652 giao được ngay. **Không kẹt**.
(Đây là đo thực tế hiện tại, không giả định "đã fix nên chắc ổn".)

---

## Tóm tắt Có/Không
| # | Mục | Kết quả |
|---|---|---|
| 1 | dc01 agent connected? | **KHÔNG** — Disconnected (VM dc01 đang tắt). S7 chờ kết nối lại. |
| 2 | soar_response còn xem được web01 + dc01? | **CÓ** — agent:read trên 001/002 còn; đọc được cả 2. |
| 3 | Đường AR qua integratord thông? | **CÓ, THÔNG** — hàng đợi rỗng (lag 3970<4096, inflight 0). Không kẹt. |

*Không commit — chờ chủ dự án xem trước.*
