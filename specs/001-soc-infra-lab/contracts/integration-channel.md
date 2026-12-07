# Contract: Kênh tích hợp SOAR/AI (Tailscale trên `wazuh01`)

**Phiên bản contract**: 0.4.0 (draft) · **Bên cung cấp**: nhóm hạ tầng · **Bên dùng**: nhóm SOAR/AI

> **Thay đổi (2026-11-26/27)** (bản xuất bản: `docs/phu-luc/interface-tich-hop-soar.md` §1):
> - ACL tailnet quản lý **tay** trong admin console; `tailscale-policy-apply.ps1` (T078) và drift check (T079)
>   **DEFERRED**. `configs/tailscale/policy.hujson` là bản tham chiếu. T006 (kiểm ACL thực tế) **chưa chạy**.
> - Thiết bị nhóm SOAR (`soar-virtual-machine`) vào tailnet bằng auth key gắn `tag:soar`. Không ghi IP thật / auth key
>   vào tài liệu.
> - NIC NAT `wazuh01` **tự nối khi bật** (`ethernet1.startConnected = "TRUE"`, 2026-11-27 — ngoại lệ có chủ đích cho chế
>   độ ổn định); bù bằng ufw chặn chiều ra (chỉ `tailscaled`), `ip_forward=0`, cgroup `tailscaled`. `lab-up.ps1` không dùng
>   (T044 DEFERRED); kiểm bằng `egress-check.sh`.
> - T01 (55000) mở ở ACL nhưng nhóm SOAR không có tài khoản API; luồng dùng thật: T02 (pull Indexer) và T03 (push).
> - `docs/phu-luc/interface-tich-hop-soar.md` chưa có (thay đổi ghi `docs/phu-luc/nhat-ky-quyet-dinh.md`) *(đã có từ 2026-11-28)*; log/alert 100401–100412 DEFERRED.
> - **Thay đổi (2026-11-28)**: `SOAR_WEBHOOK_PORT=443` (HTTPS, path `/api/webhook/wazuh`; cổng cũ 8443). T03 = TCP 443.
>   ufw [T2] trên `wazuh01`: ra `tailscale0` chỉ tcp 443 tới dải tailnet `100.64.0.0/10` (v4) / `fd7a:115c:a1e0::/48` (v6).
>   `policy.hujson` sửa cho khớp bản đang lưu trên admin console (đối chiếu qua API, chỉ đọc, 2026-11-28): acls dst
>   `tag:soar:${SOAR_WEBHOOK_PORT}`; tests accept `tag:soar:${SOAR_WEBHOOK_PORT}`, deny cổng cũ `tag:soar:8443` và
>   `tag:wazuh:8443`, bỏ deny `tag:soar:443` (mâu thuẫn với accept). Ví dụ ACL bên dưới là bản nháp cũ.

Kênh là đường **duy nhất** nối lab với bên ngoài host (constitution v4.0.0, nguyên tắc I). Tailscale chạy
ngay trong VM `wazuh01` (`tag:wazuh`); không có subnet router, không relay, không route nào được quảng bá.
Thiết bị SOAR nói chuyện trực tiếp với `wazuh01` qua IP/tên tailnet. **Kênh bật bất cứ khi nào lab chạy, ở
mọi profile** (`web`, `ad`, `integration`), kể cả lúc đang chạy kịch bản tấn công — nhóm SOAR/AI nhận alert
của mọi kịch bản theo thời gian thực. Kênh chỉ tạm ngắt trong cửa sổ provisioning hoặc khi lab tắt.

```text
 Thiết bị SOAR (tag:soar)                         wazuh01 (tag:wazuh)
 ┌───────────────────────┐   tailnet (mã hoá)    ┌─────────────────────────────────────────────────┐
 │ pull client           │ ── TCP 55000, 9200 ─▶ │ tailscale0   (ufw: in 55000,9200 only)          │
 │ webhook :${PORT}      │ ◀── TCP ${PORT} ───── │ tailscale0   (ufw: out ${PORT} only)            │
 └───────────────────────┘                       │ NAT IFACE    (ufw: out chỉ cgroup tailscaled)   │
                                                 │ MGMT IFACE   SOC 10.10.40.10 (lab), ip_forward=0│
                                                 └─────────────────────────────────────────────────┘
```

`NAT IFACE` = `${WAZUH_NAT_IFACE}`, `MGMT IFACE` = `${WAZUH_MGMT_IFACE}` (tên NIC thật lấy từ `.env`).

## Tham số

| Tham số | Giá trị | Ai cung cấp |
|---|---|---|
| Tailnet | `${TS_TAILNET}` | hạ tầng |
| Auth key cho thiết bị SOAR (có `tag:soar`, dùng một lần, hết hạn ngắn) | `${TS_SOAR_AUTHKEY}` — gửi riêng, không qua repo | hạ tầng |
| Tên/IP tailnet của `wazuh01` | `${WAZUH_TAILNET_FQDN}` (vd. `wazuh01.<tailnet>.ts.net`) / `${WAZUH_TAILNET_IP}` | hạ tầng |
| Tên MagicDNS của thiết bị SOAR | `${SOAR_TAILNET_FQDN}` | nhóm SOAR |
| Cổng webhook phía SOAR | `${SOAR_WEBHOOK_PORT}` (nghe trên IP tailnet của thiết bị SOAR) — **443, HTTPS** từ 2026-11-28 (cổng cũ 8443) | nhóm SOAR |
| CA ký chứng chỉ webhook của SOAR | file PEM (công khai) → `SOAR_WEBHOOK_CA` trong `.env` | nhóm SOAR |

Phía SOAR: `tailscale up --authkey=<TS_SOAR_AUTHKEY>`. **Không cần** `--accept-routes` (lab không quảng bá
route nào).

## Luồng được phép (mọi thứ khác bị từ chối ở cả ACL tailnet lẫn `ufw` của `wazuh01`)

| # | Chiều | Nguồn → Đích | Cổng | Mục đích | Contract |
|---|---|---|---|---|---|
| T01 | SOAR → lab | `tag:soar` → `tag:wazuh` | TCP 55000 (HTTPS) | Wazuh API | [pull-api.md](./pull-api.md) |
| T02 | SOAR → lab | `tag:soar` → `tag:wazuh` | TCP 9200 (HTTPS) | Wazuh Indexer read-only | [pull-api.md](./pull-api.md) |
| T03 | lab → SOAR | `tag:wazuh` → `tag:soar` | TCP `${SOAR_WEBHOOK_PORT}` | Webhook push | [webhook.md](./webhook.md) |

## Chính sách ACL (`configs/tailscale/policy.hujson`)

```jsonc
{
  "groups":    { "group:infra": ["${INFRA_ADMIN_LOGIN}"] },
  "tagOwners": { "tag:wazuh": ["group:infra"], "tag:soar": ["group:infra"] },

  // Thay hoàn toàn policy mặc định "allow all". Chỉ 2 rule accept.
  "acls": [
    { "action": "accept", "src": ["tag:soar"],  "dst": ["tag:wazuh:55000,9200"] },
    { "action": "accept", "src": ["tag:wazuh"], "dst": ["tag:soar:${SOAR_WEBHOOK_PORT}"] }
  ],

  "ssh": [],

  // Server từ chối lưu policy nếu một assertion sai.
  "tests": [
    { "src": "tag:soar",
      "accept": ["tag:wazuh:55000", "tag:wazuh:9200"],
      "deny":   ["tag:wazuh:22", "tag:wazuh:443", "tag:wazuh:1514", "tag:wazuh:1515",
                 "tag:wazuh:514", "tag:soar:22"] },
    { "src": "tag:wazuh",
      "accept": ["tag:soar:${SOAR_WEBHOOK_PORT}"],
      "deny":   ["tag:soar:22", "tag:soar:443", "tag:wazuh:22"] }   // Thay đổi 2026-11-28: bỏ tag:soar:443, thêm tag:soar:8443 (cổng cũ)
  ]
}
```

Bản dùng thật: `configs/tailscale/policy.hujson` (khối `tests` đầy đủ hơn ví dụ trên: thêm deny hướng ngược
`tag:wazuh → tag:soar:55000,9200`, `tag:soar → tag:wazuh:${SOAR_WEBHOOK_PORT}` và thiết bị chưa gắn tag của quản trị viên).
`${…}` được thay bằng giá trị thật từ `.env` khi `tailscale-policy-apply.ps1` đẩy policy; file trong repo

> **DEFERRED (không làm trong phạm vi này)**: T078 — thay `${…}` và dán tay vào admin console.
không chứa bí mật. Không có `autoApprovers` vì không có route nào.

## Cam kết của bên hạ tầng

- `wazuh01` không định tuyến (`ip_forward=0`), không subnet router, không exit node, không nhận route,
  không Tailscale SSH. Thiết bị SOAR chỉ thấy đúng 2 cổng của `wazuh01`, không thấy gì khác trong lab.
- Thông báo trước khi đổi bất kỳ tham số/ACL nào; ghi `docs/phu-luc/interface-tich-hop-soar.md`.
- Mỗi lần bật lab (`lab-up.ps1`), kiểm tra tự động: egress của `wazuh01` chỉ cho `tailscaled`, `ip_forward=0`,
  `wazuh01` là VM duy nhất trên mạng NAT; FAIL thì kênh bị ngắt ngay. Drift check ACL chạy trước khi áp
  dụng thay đổi và định kỳ.
- Thông báo trước (nhóm chat) mỗi cửa sổ provisioning, vì kênh sẽ ngắt trong thời gian đó.
- Ghi log về Wazuh mọi truy cập API/Indexer kèm **tài khoản và IP tailnet nguồn** (rule 100403, 100404,
  100406, 100407, 100409), mọi lần gửi webhook (100401, 100405), log `tailscaled`, lưu lượng bị `ufw` chặn
  (100410, 100412).

## Giới hạn đã biết (cần nhóm SOAR/AI nắm)

- Lưu lượng bị **ACL tailnet** chặn không tới được `wazuh01`, nên chỉ thấy được qua dòng `Drop:` của
  `tailscaled` khi có (giới hạn tần suất, rule 100408 best-effort). Bảo đảm chính là khối `tests` của ACL.
- **Phụ thuộc Tailscale**: cần Internet ở hai đầu cho dịch vụ điều phối; khi gián đoạn, khi lab tắt hoặc
  trong cửa sổ provisioning, alert vẫn còn trong Indexer (30 ngày) để pull bù.
- Alert do kịch bản tấn công sinh ra (S1–S8) được đẩy qua webhook ngay khi chạy, ở cả profile `ad`. Nếu nhóm
  SOAR/AI có playbook tự động, hãy lọc theo `rule.groups`/`agent.name` để không phản ứng nhầm với dữ liệu demo.
- Dashboard Wazuh (443) **không** mở qua tailnet.
