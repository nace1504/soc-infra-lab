# CHANGELOG — interface lab ↔ SOAR/AI

Thay đổi của contract (`docs/01-ky-thuat/interface/README.md`, `specs/001-soc-infra-lab/contracts/`). Mới nhất ở trên.

## 2026-12-01 — W-05: sender ký thêm `X-SOC-Signature-V2` (song song V1)

- **Header mới** `X-SOC-Signature-V2: <hex>` = HMAC-SHA256(`SOAR_WEBHOOK_SECRET`, `"<X-SOC-Timestamp>" + "." + body`), giá trị là
  **hex TRẦN** (64 ký tự, **không** có tiền tố `sha256=`, khác V1). `<X-SOC-Timestamp>` = đúng chuỗi header đang gửi
  (Unix epoch **giây**, số nguyên); body = đúng bytes gửi đi. Cùng khoá với V1. Timestamp tính một lần → mọi lần retry
  gửi cùng cặp (timestamp, V2).
- **V1 không đổi**: `X-SOC-Signature: sha256=<hex HMAC-SHA256(secret, body)>` (cùng alert → cùng giá trị V1 trước/sau đổi).
  `X-SOC-Webhook-Key`, `X-SOC-Timestamp`, `X-SOC-Alert-Id`, `X-SOC-Rule-Id`, body, retry giữ nguyên.
- **Đã triển khai trên wazuh01 2026-12-01 13:23:50Z**; kiểm: `tests/host/test_socwebhook_tls.py` 11/11 (thêm ca 12: V2 đúng
  công thức, hex trần, V1 không đổi, retry giữ timestamp); bắt request thật (alert 60159) → V1 và V2 tự tính lại đều khớp;
  S7 → SOAR **HTTP 202** lần 1.
- **Sự cố khi triển khai (13:19:43–13:23:50Z)**: bản đầu gửi V2 dạng `sha256=<hex>` → SOAR trả **401**
  `{"status":"REJECTED","detail":"invalid webhook HMAC v2 signature"}` cho 1 alert (S7, 100301 `1796131264.1295105`) —
  **SOAR kiểm V2 mỗi khi header có mặt, kể cả khi `SOAR_WEBHOOK_HMAC_V2_REQUIRED=false`**. Thử trực tiếp: hex trần → 202
  `ACCEPTED` (alert đó đã giao bù), chỉ V1 → 200 `DUPLICATE`. Đã sửa sang hex trần.
- **CHƯA đề nghị SOAR bật `SOAR_WEBHOOK_HMAC_V2_REQUIRED`** — nhóm SOAR tự quyết thời điểm; V1 vẫn gửi song song nên bật
  hay chưa đều tương thích.

## 2026-12-01 — Active Response `netsh` cho dc01 (agent 002) + rule kết quả 100151/100152, 100150 dùng chung

- **Khối `<active-response>` thứ hai**: `command=netsh` (`netsh.exe`, có sẵn trong ossec.conf mặc định), `defined-agent`,
  `agent_id=002`, `timeout=900`; `ar.conf` có `netsh900 - netsh.exe - 900`. Gọi:
  `PUT /active-response?agents_list=002` body `{"command":"netsh","arguments":[],"alert":{"data":{"srcip":"<IP>"}}}`.
- **Rule mới (level 3, `configs/wazuh/rules/100150-active-response.xml`)**: **100151** "Host Blocked by netsh Active Response",
  **100152** "Host Unblocked by netsh Active Response" (con của 657). Wazuh không có rule riêng cho netsh: **651/652
  KHÔNG bắn cho dc01**, chỉ 657 chung (657 cũng bắn cho `restart-wazuh.exe` → không đưa vào bộ lọc).
- **100150 đổi thành dùng chung** cho mọi script AR (khớp `: Cannot read 'srcip'`; bản cũ khớp cứng `firewall-drop` nên
  không bắn cho dc01). **Mô tả đổi** thành "Active Response thất bại — không đọc được srcip (không chặn IP nào)"; group
  `soc_lab,active_response,ar_failed` (trước: `soc_lab,web,active_response,ar_failed`). ID không đổi. Rule chuyển từ
  `100100-web.xml` sang `100150-active-response.xml`.
- **Khối `<integration>` thứ hai** lọc `<rule_id>651,652,100150,100151,100152</rule_id>` (thêm 100151, 100152). Khối level ≥ 10
  không đổi.
- **Hành vi dc01** (đo 2026-11-30 UTC): chặn → 2 rule Windows Firewall `WAZUH ACTIVE RESPONSE BLOCKED IP` (**In + Out**,
  `RemoteIP <IP>/32`) + 100151; gọi trùng → `abort`, không rule trùng, 100151 vẫn bắn, đồng hồ 900 s đặt lại; hết hạn →
  xoá cả 2 rule + 100152; lỗi srcip → 100150 + 100151 không có `data.srcip`. Mọi alert → SOAR HTTP 202.
- **Parse dc01**: `full_log` mang giờ địa phương dc01 (UTC+7), `alert.timestamp` là UTC; `location`
  `active-response\active-responses.log`. Mẫu thật: `specs/001-soc-infra-lab/contracts/active-response-api.md` §6.

## 2026-11-30 — tài khoản Wazuh API `soar_response` (RBAC) cho Active Response

- **User** `soar_response` (`allow_run_as=false`), mật khẩu `${SOAR_RESPONSE_API_PASSWORD}` (giao qua kênh riêng).
  **Role** `soar_response` gồm đúng 2 policy: `active-response:command` và `agent:read`, cả hai trên
  `agent:id:001`, `agent:id:002`. `rbac_mode=white`. Script: `scripts/wazuh01/soar-response-rbac.sh` (idempotent).
- **Contract mới**: `specs/001-soc-infra-lab/contracts/active-response-api.md` (cách gọi, phản hồi, kiểm âm tính).
- **Kiểm âm tính**: agent ngoài 001/002, tạo/xoá/restart agent, đổi user, manager/cluster/rules/logtest → **403**
  (run_as → 401). Endpoint liệt kê (`GET /agents`, `/security/users`, `/security/roles`) trả **200 kèm danh sách đã
  lọc** (chỉ 001/002; user/role rỗng), không trả 403.
- **Bắt buộc truyền `agents_list`**: thiếu thì lệnh được gửi tới *mọi agent được phép* (001 và 002).
- RBAC không khoá được theo tên lệnh AR (giới hạn của Wazuh). Phạm vi agent đã khoá đúng.
- ACL tailnet không đổi: `tag:soar → tag:wazuh:55000` accept; policy đang chạy khớp repo, `acl/validate` → `{}`.

## 2026-11-29 — Active Response `firewall-drop` cho web01 + webhook kết quả AR

- **Khối `<active-response>`** (manager): `command=firewall-drop`, `location=defined-agent`, `agent_id=001`, `timeout=900`.
  Không có `<level>/<rules_id>/<rules_group>` → không tự kích hoạt theo alert; chỉ chạy khi SOAR gọi API.
  `ar.conf` có `firewall-drop900 - firewall-drop - 900` (đã đồng bộ xuống web01).
- **Gọi chặn**: `PUT /active-response?agents_list=001`
  body `{"command":"firewall-drop","arguments":[],"alert":{"data":{"srcip":"<IP>"}}}`.
  - IP **phải** ở `alert.data.srcip`. `arguments` chỉ vào `parameters.extra_args`, firewall-drop bỏ qua.
  - Không dùng `"!firewall-drop"` nữa (dạng đó không có timeout: không tự gỡ, gọi lại thì rule iptables bị nhân đôi).
  - Chưa có khối này thì `"firewall-drop"` → lỗi 1652.
  - API trả `error:0` chỉ có nghĩa là **đã gửi** tới agent, không có nghĩa là đã chặn.
- **Vòng đời** (đo 2026-11-29): chặn → iptables `INPUT`/`FORWARD -s <IP>/32 -j DROP` + rule **651**. Gọi lại khi đang chặn →
  execd `abort` (không nhân đôi) nhưng **651 vẫn bắn** và **đồng hồ 900 s đặt lại từ lần gọi sau**.
  Hết hạn → execd tự gỡ + rule **652**.
- **Rule mới 100150** (level 3, `configs/wazuh/rules/100100-web.xml`, cha 650 / decoder `ar_log_json`):
  "firewall-drop thất bại — không đọc được srcip". Bắn khi message không có `alert.data.srcip`. Đi kèm (cùng giây) là
  một alert 651 **không có `data.srcip`** (vì 651 khớp dòng JSON `"command":"add"` trước khi script kiểm IP).
- **Khối `<integration>` thứ hai** của `custom-socwebhook`: cùng URL/khoá/HMAC, lọc `<rule_id>651,652,100150</rule_id>`,
  không có `<level>`. Khối cũ `<level>10</level>` giữ nguyên. Body/header không đổi.
- **Trường cho SOAR**: IP = `alert.data.srcip` (651/652 khi chặn/gỡ thật; còn có ở
  `alert.data.parameters.alert.data.srcip`). Agent = `alert.agent.name` / `alert.agent.id`.
  Alert 100150 **không có** `data`; alert 651 đi kèm chỉ có `data.parameters.extra_args`.
- RBAC Wazuh không lọc được theo tên lệnh (chỉ `agent:id`/`agent:group`). Chưa tạo user/role cho SOAR.

## 2026-11-28 — body webhook bọc `source_mode: "live"` (SOAR yêu cầu)

- **Body đổi** từ alert trần sang
  `{"source":"wazuh","source_mode":"live","alert":{<alert Wazuh gốc: id, rule.id, rule.level, rule.description…>}}`.
  Lý do: SOAR đang gán `source_mode="simulation"` cho alert không ghi rõ nguồn, nhưng S1/S5… là sự kiện thật do agent Wazuh phát hiện.
- **Chữ ký**: `X-SOC-Signature` = HMAC-SHA256 trên **đúng bytes của body đã bọc** (serialize một lần, gửi nguyên chuỗi đã ký).
- **Không đổi**: `X-SOC-Webhook-Key`, `X-SOC-Timestamp` (epoch giây), `X-SOC-Alert-Id`, `X-SOC-Rule-Id` (vẫn lấy từ alert bên trong), retry.
- Pull từ Indexer (§2) không đổi: vẫn là alert trần.
- Kiểm: `tests/host/test_socwebhook_tls.py` 10/10 (thêm ca body `live` + ký trên bytes thực gửi). Mock `webhook-mock.py` gỡ lớp `alert`.

## 2026-11-28 — header `X-SOC-Webhook-Key` (SOAR yêu cầu)

- **Thêm header** `X-SOC-Webhook-Key: <SOAR_WEBHOOK_SECRET>` — cùng khoá dùng ký HMAC. SOAR kiểm cả header này và
  `X-SOC-Signature`; thiếu → **401**. Giá trị không bao giờ ghi vào `integrations.log`.
- **Không đổi chữ ký**: `X-SOC-Signature: sha256=<hex HMAC-SHA256(secret, đúng bytes body đã gửi)>`; timestamp **không**
  nằm trong chuỗi ký. `X-SOC-Timestamp` = Unix epoch giây (số nguyên).
- **Retry**: thử lại khi lỗi mạng, **429**, 5xx (2/4/8 s); 4xx khác (gồm 401) **không** thử lại.
- Kiểm: `tests/host/test_socwebhook_tls.py` 9/9 (header có mặt, 401/400 một lần, 429 thử lại 4 lần, secret không lọt log).

## 2026-11-28 — webhook chuyển sang HTTPS cổng 443

- **Cổng webhook** `SOAR_WEBHOOK_PORT`: **8443 → 443** (8443 là cổng tạm, nay là "cổng cũ" — bị deny trong tests ACL).
- **Giao thức**: **HTTP → HTTPS**. Path phía SOAR: **`/api/webhook/wazuh`** (thay đề xuất `/wazuh`).
  `SOAR_WEBHOOK_URL=https://<IP/FQDN tailnet SOAR>/api/webhook/wazuh`.
- **TLS**: `wazuh01` kiểm chứng chỉ của SOAR **chỉ** bằng CA nhóm SOAR giao (`SOAR_WEBHOOK_CA`), kiểm SAN theo host trong
  URL (dùng IP thì SAN phải có IP đó), TLS ≥ 1.2, không tắt verify. Chứng chỉ sai → không gửi, không thử lại.
- **Egress `wazuh01`** (ufw [T2], `before.rules`/`before6.rules`): ra `tailscale0` chỉ **tcp 443** tới dải tailnet
  **`100.64.0.0/10`** và **`fd7a:115c:a1e0::/48`** (+ DNS 53 tới MagicDNS). Đã áp 2026-11-28 (`harden-egress.sh --apply`,
  dead-man 240 s), `egress-check.sh` PASS; từ `wazuh01` POST thử tới SOAR → HTTP 400 (kết nối được).
- **ACL tailnet** (`configs/tailscale/policy.hujson`, khớp bản đang lưu trên admin console): `tag:wazuh` → `tag:soar:443`;
  tests deny `tag:soar:8443`, `tag:wazuh:8443`; bỏ deny `tag:soar:443`.
- Không đổi: header `X-SOC-*`, HMAC-SHA256 raw body, level ≥ 10, retry 2/4/8 s, body = alert JSON.
- ~~**Chưa áp**: `SOAR_WEBHOOK_URL` vẫn trỏ mock; bản `custom-socwebhook.py` kiểm TLS chưa đồng bộ lên `wazuh01`.~~
  **Đã áp 2026-11-28**: URL thật `https://<SOAR_TAILNET_IP>/api/webhook/wazuh`, `SOAR_WEBHOOK_MOCK=0`, CA `SOC-AIsoar-Lab-CA`
  (`configs/wazuh/soar-ca.pem`), script mới đã cài; curl `--cacert` → 400 (verify OK); S1/S2/S5 → 200 (lần đầu 500, retry 200).
