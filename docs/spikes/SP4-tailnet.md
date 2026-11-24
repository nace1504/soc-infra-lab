# SP4 — Tailnet, tag, auth key, ACL deny-all

**Task**: T004–T006 · **Trạng thái**: ⏳ T004 xong; T005, T006 chưa làm → chưa kết luận SP4

## Giới hạn gói miễn phí

Nguồn: Admin console → **Billing → Usage** của tailnet `tailXXXXXX.ts.net` (không phải trang giá công khai)
· **Ngày đọc**: 2026-11-24 · Ảnh: `evidence/SPIKE-SP4/20261124-1700/pricing.png`

| Mục | Giá trị đọc được | Đủ cho đồ án? |
|---|---|---|
| Gói | Personal plan — Free | — |
| Seats (user) | **1 / 6** | ✅ còn 5 seat. Thành viên SOAR chỉ chiếm 1 seat **nếu** dùng tài khoản riêng trong tailnet này |
| User devices | **Unlimited** | ✅ |
| Tagged resources | **0 / 50** | ✅ cần 2: `wazuh01` (`tag:wazuh`) + máy SOAR (`tag:soar`) |
| ACL / tags / `tests` | dùng được trên gói Free (policy 3 khối `tests` đã Save thành công) | ✅ bắt buộc (constitution I) |
| Node sharing | **chưa ghi** — trang Billing không hiện; xem trang giá công khai `https://tailscale.com/pricing` khi làm T006 nếu cần nhánh dự phòng (a) | — |

Nhận xét: máy SOAR join bằng auth key `tag:soar` là **tagged resource** (không tốn seat của người dùng); chỉ
tốn seat nếu thành viên SOAR đăng nhập bằng tài khoản riêng vào tailnet này. Với 5 seat còn trống, nhánh
"Không đạt (a)" của T006 (thiếu chỗ) khó xảy ra.

## Kết quả T004 (2026-11-24)

- Tailnet `tailXXXXXX.ts.net` **dùng lại từ dự án cũ**, đã dọn: thành viên cũ Suspended, auth key Reusable cũ
  revoke, Machines trống (`evidence/T004/20261124-0943/{users-suspended,keys-clean,machines-empty}.png`).
- Policy `configs/tailscale/policy.hujson` (render từ `.env`) **Save thành công**, server chạy **3 khối `tests`
  PASS** (`acl-saved.png`, `acl-tests.png`). Không có SSH tests (`ssh: []`).
- MagicDNS bật; Manually approve new devices bật (Tailnet Lock vì vậy không bật được); key expiry 180 ngày
  (`dns.png`, `device-mgmt.png`). Chi tiết: `configs/tailscale/tailnet-settings.md`.
- Auth key `tag:wazuh` (single-use, pre-approved) và API token đã tạo, lưu trong `.env`
  (`keys-list-before-rotate.png` — chỉ hiện ID). Auth key `tag:soar` **chưa tạo**.
- Script kiểm policy qua API (`tailscale-policy-check` / `tests/host/tailscale-policy-drift.ps1`) **chưa có**
  → chưa đối chiếu policy đang chạy với repo bằng API; bằng chứng hiện tại là ảnh console. Viết script đó ở
  task drift check, chạy sau khi xoay vòng API token (R-T004-1).

## Sai lệch so với thiết kế và mục chờ

| # | Nội dung | Thiết kế | Thực tế | Xử lý |
|---|---|---|---|---|
| D1 | Hạn auth key `tag:wazuh` | ≤ 7 ngày | 90 ngày | R-T004-3: tạo lại key 7 ngày ngay trước T005 (khuyến nghị) |
| D2 | Auth key `tag:soar` | tạo ở T004 | chưa tạo | Tạo khi nhóm SOAR sẵn sàng (theo runbook T004 bước d, 7 ngày, single-use, pre-approved) |
| D3 | `SOAR_WEBHOOK_PORT` | nhóm SOAR cung cấp | **8443 tạm thời** | ⏳ chờ nhóm SOAR xác nhận; đổi thì render lại + Save policy + ghi `docs/interface/CHANGELOG.md` |
| D4 | Tailnet | tạo mới riêng cho đồ án | dùng lại tailnet cũ đã dọn | chấp nhận; 1/6 seat, Machines trống lúc bắt đầu |

## Rủi ro tồn đọng (chủ dự án chấp nhận 2026-11-24)

Auth key `tag:wazuh` và API token **từng lộ trong chat** khi chụp màn hình.

| ID | Rủi ro | Hành động xoay vòng | Hạn |
|---|---|---|---|
| R-T004-1 | API token 90 ngày bị lộ | Revoke token `k2gK8ZBuNg11CNTRL` → tạo mới → cập nhật `TS_API_TOKEN` trong `.env` + `tailnet-settings.md` | **Trước khi** chia sẻ repo hoặc nộp báo cáo |
| R-T004-2 | Auth key `tag:wazuh` pre-approved bị lộ: tới khi dùng, người có key thêm được thiết bị `tag:wazuh` không qua duyệt (tới được `tag:soar:8443`) | Single-use → hết hiệu lực khi `wazuh01` join (T005). Khuyến nghị: revoke `kaQ1RNnmCD11CNTRL`, tạo key mới 7 ngày ngay trước T005; sau T005 kiểm Machines chỉ có `wazuh01` mang `tag:wazuh` | T005 |

## Kết quả T005, T006

(chưa làm)

## Kết luận

(chưa kết luận — sau T006)
