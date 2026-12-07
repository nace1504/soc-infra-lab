# Contract: Pull — Wazuh API & Wazuh Indexer

**Phiên bản contract**: 0.3.0 (draft) · Truy cập qua [integration-channel.md](./integration-channel.md)

> **Thay đổi (2026-11-26) — contract ĐANG CHẠY = `docs/phu-luc/interface-tich-hop-soar.md` §2**: pull **chỉ** qua Wazuh Indexer
> `https://${WAZUH_TAILNET_FQDN}:9200`, index **`wazuh-alerts-*`**, **một** tài khoản dùng chung **`soar`**
> (`${SOAR_API_PASSWORD}`), role `soar_read` (đọc/search 200, ghi 403). Pull dùng để **đối soát**; push là luồng chính.
> Không có tài khoản Wazuh API `soar_ro`, không RBAC (T081 DEFERRED); không có `soar_reader`. Rule 100403/100404/100407/
> 100409 DEFERRED (T082, T083). Mục §1 bên dưới giữ làm thiết kế.
>
> **Thay đổi (2026-11-30)**: đã có một tài khoản Wazuh API cho SOAR, nhưng **chỉ để gọi Active Response**:
> `soar_response`, xem [active-response-api.md](./active-response-api.md). `soar_ro` (§1) vẫn DEFERRED.
(tailnet, gọi thẳng `wazuh01` bằng tên MagicDNS `${WAZUH_TAILNET_FQDN}`). Phía lab ghi nhận **tài khoản và
IP tailnet** của thiết bị gọi; tài khoản SOAR dùng từ nguồn ngoài tailnet, hoặc tài khoản khác dùng từ
tailnet, đều sinh alert (rule 100407, 100409).

TLS dùng chứng chỉ tự ký có SAN cho `${WAZUH_TAILNET_FQDN}` và `${WAZUH_TAILNET_IP}`; nhóm SOAR nhận
`root-ca.pem` cùng gói bí mật và **phải** kiểm chứng chứng chỉ (`--cacert`), không dùng `-k`.

## 1. Wazuh API — `https://${WAZUH_TAILNET_FQDN}:55000`

> **DEFERRED (không làm trong phạm vi này)**: toàn mục — không cấp tài khoản API cho SOAR (T081). Cổng 55000 vẫn mở trên `tailscale0` (ACL), chỉ dùng được với tài khoản quản trị.

- **Tài khoản**: `soar_ro` / `${WAZUH_API_SOAR_PASSWORD}`.
- **Quyền**: chỉ đọc (`agent:read`, `rules:read`, `decoders:read`, `manager:read`, `cluster:read`). Mọi
  thao tác ghi (PUT/POST/DELETE ngoài xác thực) trả `403`.
- **Lưu ý**: Wazuh API **không** trả về alert. Dùng API để tra thông tin agent/rule; alert lấy từ Indexer.

Xác thực (JWT, hết hạn mặc định 900 s):

```bash
TOKEN=$(curl -s --cacert root-ca.pem -u "soar_ro:$WAZUH_API_SOAR_PASSWORD" \
  -X POST "https://$WAZUH_TAILNET_FQDN:55000/security/user/authenticate?raw=true")
curl -s --cacert root-ca.pem -H "Authorization: Bearer $TOKEN" \
  "https://$WAZUH_TAILNET_FQDN:55000/agents?select=id,name,ip,status"
curl -s --cacert root-ca.pem -H "Authorization: Bearer $TOKEN" \
  "https://$WAZUH_TAILNET_FQDN:55000/rules?rule_ids=100101,100302"
```

| Kết quả | Mã |
|---|---|
| Thành công | 200 |
| Sai mật khẩu | 401 (ghi log → rule 100403) |
| Ngoài quyền | 403 |

## 2. Wazuh Indexer — `https://${WAZUH_TAILNET_FQDN}:9200`

- **Tài khoản**: `soar_reader` / `${INDEXER_SOAR_PASSWORD}`.
  > **Thay đổi (2026-11-26)**: tài khoản `soar` / `${SOAR_API_PASSWORD}`, role `soar_read`; index pattern `wazuh-alerts-*`.
- **Quyền**: `read`, `search` trên `wazuh-alerts-4.x-*`. Không đọc `wazuh-archives-*`, không ghi, không
  quản trị index.
- **Index pattern**: `wazuh-alerts-4.x-YYYY.MM.DD` (theo ngày, UTC). Giữ 30 ngày.

Lấy alert mới (con trỏ theo `timestamp` + `id` để không trùng/không sót):

```bash
curl -s --cacert root-ca.pem -u "soar_reader:$INDEXER_SOAR_PASSWORD" \
  -H 'Content-Type: application/json' \
  "https://$WAZUH_TAILNET_FQDN:9200/wazuh-alerts-4.x-*/_search" -d '{
    "size": 100,
    "sort": [{"timestamp": "asc"}, {"id": "asc"}],
    "query": {"bool": {"filter": [
      {"range": {"timestamp": {"gt": "2026-12-01T00:00:00.000Z"}}},
      {"range": {"rule.level": {"gte": 8}}}
    ]}},
    "search_after": ["<timestamp cuối>", "<id cuối>"]
  }'
```

- Bỏ `search_after` ở lần gọi đầu.
- Lọc theo kịch bản: `{"terms": {"rule.id": ["100101","100102"]}}`; theo nguồn: `agent.name`.
- Mỗi `_source` tuân theo [alert.schema.json](./alert.schema.json).

| Kết quả | Mã |
|---|---|
| Thành công | 200 |
| Sai mật khẩu | 401 (ghi log → rule 100404) |
| Index không được phép | 403 |

## Bảo đảm

- Alert sinh trong lúc kênh tắt vẫn còn trong Indexer (30 ngày) → nhóm SOAR pull bù khi kênh bật lại.
- Thay đổi tên index, trường, quyền → báo trước + changelog.
