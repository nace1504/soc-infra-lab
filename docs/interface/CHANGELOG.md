# CHANGELOG — interface lab ↔ SOAR/AI

Thay đổi của contract (`docs/interface/README.md`, `specs/001-soc-infra-lab/contracts/`). Mới nhất ở trên.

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
