# Runbook T004 — Tạo tailnet, policy, auth key (làm tay trên Admin console)

Làm **đúng thứ tự** dưới đây. Bước (b) phải xong trước (d): ô chọn tag khi tạo auth key chỉ hiện
`tag:wazuh`/`tag:soar` sau khi policy có `tagOwners` cho hai tag đó.

📷 = cần chụp ảnh làm bằng chứng → lưu `evidence/T004/<YYYYMMDD-HHMM>/<tên>.png`.
Trước khi lưu ảnh: che email thật (hoặc để nguyên nếu repo private — quyết định một lần, ghi vào evidence),
**không bao giờ** chụp màn hình đang hiện giá trị auth key / API token.

| Bước | Việc | 📷 | Tên ảnh |
|---|---|---|---|
| (a) | Tạo tailnet riêng cho đồ án: đăng nhập `https://login.tailscale.com` bằng tài khoản quản trị (nên là tài khoản riêng cho đồ án, không phải tailnet cá nhân đang dùng). Ghi tên tailnet (Settings → General, dạng `tailXXXX.ts.net`) | không bắt buộc | — |
| (b) | Trên host: điền `INFRA_ADMIN_LOGIN` (email quản trị) và `SOAR_WEBHOOK_PORT` (tạm 8443 *(bản nháp cũ, đã đổi sang 443/HTTPS — 2026-11-28, xem `docs/01-ky-thuat/interface/CHANGELOG.md`)*) trong `.env` → `.\scripts\host\tailscale-policy-render.ps1 \| Set-Clipboard` → Admin console → **Access controls** → chế độ JSON editor → xoá hết, dán → **Save**. Server tự chạy khối `tests`; lỗi thì không lưu được — chụp lỗi, báo lại, không sửa tay trên console | 📷 **bắt buộc** (trang Access controls sau khi Save thành công, thấy phần `tests`) | `acl-saved.png` |
| (c) | **DNS** → bật MagicDNS (không thêm global nameserver). **Settings → Device management**: đặt *Key expiry* (ghi giá trị), bật *Device approval* (duyệt thiết bị mới). | 📷 **bắt buộc** (trang DNS; trang Device management) | `dns.png`, `device-mgmt.png` |
| (d) | **Settings → Keys**: (1) *Generate API access token* — hết hạn ngắn nhất đủ dùng (≤ 7–30 ngày); (2) *Generate auth key* ×2: **không** Reusable, **không** Ephemeral, **Pre-approved** bật, **Expiration 7 ngày**, **Tags**: key 1 = `tag:wazuh`, key 2 = `tag:soar`. Mỗi giá trị chỉ hiện một lần → chép thẳng vào `.env` ở bước (e) | 📷 **bắt buộc** — chỉ chụp **danh sách** key sau khi tạo (thấy tag, hết hạn, ID), KHÔNG chụp hộp thoại hiện khoá | `keys.png` |
| (e) | Ghi vào `.env` (local): `TS_TAILNET`, `TS_API_TOKEN`, `TS_WAZUH_AUTHKEY`, `TS_SOAR_AUTHKEY`. **Không dán vào chat, không commit.** Kiểm: `git status --short` không có `.env`; `git check-ignore -v .env` in ra rule `.gitignore` | không chụp (chỉ chép output 2 lệnh git vào `evidence/T004/<ts>/git-status.txt`) | — |
| (f) | Điền `configs/tailscale/tailnet-settings.md`: 4 mục (MagicDNS, key expiry, device approval, thiết lập khác đã đổi) + bảng metadata key (KHÔNG ghi giá trị) + khối JSON đọc qua API | không (đã có ảnh ở c, d) | — |
| (g) | Mở `https://tailscale.com/pricing`, ghi giới hạn gói miễn phí (số user, số thiết bị, thiết bị gắn tag có tính không, node sharing, ACL/tests có trong gói không) vào `docs/01-ky-thuat/spikes/SP4-tailnet.md` kèm ngày đọc | 📷 **bắt buộc** (trang giá, thấy ngày trên đồng hồ/URL) | `evidence/SPIKE-SP4/<ts>/pricing.png` |

Nghiệm thu T004 (tasks.md): policy lưu thành công (tests PASS) + `acl-saved.png`; `tailnet-settings.md` đủ 4 mục;
`git status` không thấy `.env`.

Ghi chú:
- Đổi `SOAR_WEBHOOK_PORT` sau này → render lại và Save lại policy, ghi `docs/01-ky-thuat/interface/CHANGELOG.md` (contract).
- Auth key hết hạn sau 7 ngày: nếu T005 làm muộn hơn, tạo key mới theo đúng (d).
