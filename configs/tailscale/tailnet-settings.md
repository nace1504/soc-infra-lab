# Thiết lập tailnet (làm trên Admin console) — T004

**Không chứa bí mật** (không token, không auth key, không email thật — dùng `<INFRA_ADMIN_LOGIN>`). Ghi mọi
thiết lập đã đổi so với mặc định. Ảnh: `evidence/T004/20261124-0943/` (email trên ảnh đã che).

**Ngày cấu hình**: 2026-11-24 · **Tailnet**: `tailXXXXXX.ts.net` · **Gói**: Personal (Free) ·
**Đăng nhập quản trị**: qua Google (`<INFRA_ADMIN_LOGIN>`)

Tailnet **dùng lại từ dự án cũ** (không tạo mới), đã dọn trước khi cấu hình: thành viên cũ chuyển Suspended,
auth key Reusable cũ đã revoke, Machines trống (`machines-empty.png`, `keys-clean.png`, `users-suspended.png`
— ảnh chụp lại 2026-11-24 thấy nhãn "Suspended" cạnh thành viên đã che email).

## 1. MagicDNS

| Thiết lập | Giá trị | Mặc định? | Ảnh |
|---|---|---|---|
| MagicDNS | **bật** (nameserver `100.100.100.100`) | có | `dns.png` |
| Tên miền tailnet | `tailXXXXXX.ts.net` (cũng là search domain đầu tiên) | — | `dns.png` |
| Global nameservers / Override DNS servers | không đặt / tắt (dùng DNS cục bộ của thiết bị) | có | `dns.png` |

## 2. Hạn khoá thiết bị (key expiry)

| Thiết lập | Giá trị | Mặc định? | Ảnh |
|---|---|---|---|
| Key expiry (tailnet) | **180 ngày** (tối đa cho phép 1–180) | có | `device-mgmt.png` |
| Thiết bị gắn tag | Tailscale mặc định tắt key expiry cho thiết bị tag — ghi trạng thái thật của `wazuh01` ở T005 | — | — |

## 3. Duyệt thiết bị mới (device approval)

| Thiết lập | Giá trị | Mặc định? | Ảnh |
|---|---|---|---|
| Manually approve new devices | **bật** | **không** (đã đổi) | `device-mgmt.png` |
| Tailnet Lock | **không dùng được**: console báo "Tailnet Lock can't be used while device approval is enabled" | — | `device-mgmt.png` |
| Auth key Pre-approved | có → thiết bị join bằng key này **bỏ qua** bước duyệt (xem Rủi ro R-T004-2) | — | `keys-list-before-rotate.png` |

## 4. Thiết lập khác đã đổi / ghi nhận

| Trang | Thiết lập | Giá trị cũ → mới | Lý do |
|---|---|---|---|
| Access controls | Policy | mặc định allow-all → `configs/tailscale/policy.hujson` (render từ `.env` bằng `scripts/host/tailscale-policy-render.ps1`) | constitution I; 3 khối `tests` PASS khi Save (`acl-saved.png`, `acl-tests.png`) |
| Users | Thành viên của dự án cũ | Member → Suspended | dọn tailnet dùng lại |
| Keys | Auth key Reusable cũ | revoke | dọn tailnet dùng lại |
| Device management | Auto-update new devices | bật (ghi nhận, không đổi) | — |
| Access controls → SSH tests | không có | — | `ssh: []` |

## Auth key / API token (chỉ metadata — KHÔNG ghi giá trị khoá)

| Tên | Loại | Tag | Reusable | Ephemeral | Pre-approved | Hết hạn | Key ID (không phải bí mật) | Trạng thái |
|---|---|---|---|---|---|---|---|---|
| wazuh01 | auth key | `tag:wazuh` | không (single-use) | không | có | 90 ngày (2027-02-22) — lệch thiết kế 7 ngày | `kaQ1RNnmCD11CNTRL` | **đã tiêu thụ** lúc join T005 (API `invalid: true`, `revoked` 2026-11-24T10:09:28Z) |
| soar | auth key | `tag:soar` | — | — | — | — | — | **chưa tạo** — đợi nhóm SOAR sẵn sàng |
| api | API access token | — | — | — | — | 90 ngày (≈ 2027-02-22) | `k2gK8ZBuNg11CNTRL` | còn hiệu lực — **phải xoay vòng** (R-T004-1) |

> **Thay đổi (2026-11-26/27)**: thiết bị nhóm SOAR (`soar-virtual-machine`) đã vào tailnet bằng auth key gắn `tag:soar` (`tailscale ping` từ wazuh01 OK 2026-11-27). ACL quản lý **tay** trong admin console; `tailscale-policy-apply`/drift (T078/T079) DEFERRED; T006 (kiểm ACL) chưa chạy. Không ghi IP / auth key vào repo.

Trong `.env` (kiểm 2026-11-24, chỉ độ dài/tiền tố): `TS_TAILNET` có (`*.ts.net`), `TS_API_TOKEN` có
(`tskey-api-…`), `TS_WAZUH_AUTHKEY` có (`tskey-auth-…`), `TS_SOAR_AUTHKEY` trống.

## Rủi ro tồn đọng

| ID | Rủi ro | Chấp nhận bởi | Hành động xoay vòng | Hạn |
|---|---|---|---|---|
| R-T004-1 | API token (90 ngày) từng lộ trong chat khi chụp màn hình | chủ dự án, 2026-11-24 | Revoke `k2gK8ZBuNg11CNTRL` → tạo token mới (hạn ngắn nhất đủ dùng) → cập nhật `TS_API_TOKEN` trong `.env` → cập nhật bảng trên | **trước khi** chia sẻ repo/thêm thành viên vào repo, hoặc nộp báo cáo — tuỳ việc nào tới trước |
| R-T004-2 | Auth key `tag:wazuh` (single-use, **pre-approved**, 90 ngày) từng lộ trong chat. Tới khi `wazuh01` join, ai có key có thể thêm một thiết bị mang `tag:wazuh` mà không cần duyệt → thiết bị đó tới được `tag:soar:${SOAR_WEBHOOK_PORT}` | chủ dự án, 2026-11-24 | Hết hiệu lực khi `wazuh01` join (T005). Khuyến nghị thêm: revoke `kaQ1RNnmCD11CNTRL` và tạo key mới (7 ngày) ngay trước T005; sau T005 kiểm Machines chỉ có `wazuh01` mang `tag:wazuh` | ✅ **Đóng** 2026-11-24: key đã tiêu thụ lúc `wazuh01` join (API `invalid: true`); tailnet chỉ có 1 thiết bị `tag:wazuh` |
| R-T004-3 | Hạn auth key `tag:wazuh` 90 ngày thay vì ≤ 7 ngày (lệch T004) | chủ dự án | Như R-T004-2; key mới tạo theo đúng 7 ngày | ✅ **Đóng** 2026-11-24: key đã tiêu thụ lúc `wazuh01` join (API `invalid: true`); tailnet chỉ có 1 thiết bị `tag:wazuh` |

## Giá trị đọc qua API (máy đọc được)

Chưa đọc qua API (chưa có script `tailscale-policy-check`/`tailscale-policy-drift.ps1`; token đang chờ xoay vòng).
Giá trị dưới đây lấy từ ảnh console, sẽ thay bằng output `GET /api/v2/tailnet/-/settings` và
`GET /api/v2/tailnet/-/dns/preferences` khi có script:

```json
{
  "captured_utc": "2026-11-24T09:43:00Z",
  "source": "admin-console-screenshots",
  "tailnet": "tailXXXXXX.ts.net",
  "plan": "personal-free",
  "dns_preferences": {"magicDNS": true},
  "settings": {
    "devicesApprovalOn": true,
    "devicesKeyDurationDays": 180,
    "devicesAutoUpdatesOn": true,
    "tailnetLock": false
  },
  "policy_tests_passed": true
}
```
