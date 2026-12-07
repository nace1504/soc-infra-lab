# SP4 — Tailnet, tag, auth key, ACL deny-all

**Task**: T004–T006 · **Trạng thái**: ⏳ T004, T005 xong (thiết bị thử `tag:soar` chưa nối); T006 chưa làm → chưa kết luận SP4

## Giới hạn gói miễn phí

Nguồn: Admin console → **Billing → Usage** của tailnet `<TS_TAILNET>` (không phải trang giá công khai)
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

- Tailnet `<TS_TAILNET>` **dùng lại từ dự án cũ**, đã dọn: thành viên cũ Suspended (nhãn "Suspended" thấy rõ
  trong `users-suspended.png`, chụp lại 2026-11-24), auth key Reusable cũ revoke, Machines trống
  (`evidence/T004/20261124-0943/{users-suspended,keys-clean,machines-empty}.png`).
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
| D1 | Hạn auth key `tag:wazuh` | ≤ 7 ngày | 90 ngày | ✅ đóng: key không được tạo lại, nhưng đã tiêu thụ lúc join T005 (API `invalid: true`) → không còn dùng được |
| D2 | Auth key `tag:soar` | tạo ở T004 | chưa tạo | Tạo khi nhóm SOAR sẵn sàng (theo runbook T004 bước d, 7 ngày, single-use, pre-approved) |
| D3 | `SOAR_WEBHOOK_PORT` | nhóm SOAR cung cấp | **8443 tạm thời** | ⏳ chờ nhóm SOAR xác nhận; đổi thì render lại + Save policy + ghi `docs/01-ky-thuat/interface/CHANGELOG.md` |
| D4 | Tailnet | tạo mới riêng cho đồ án | dùng lại tailnet cũ đã dọn | chấp nhận; 1/6 seat, Machines trống lúc bắt đầu |

## Rủi ro tồn đọng (chủ dự án chấp nhận 2026-11-24)

Auth key `tag:wazuh` và API token **từng lộ trong chat** khi chụp màn hình.

| ID | Rủi ro | Hành động xoay vòng | Hạn |
|---|---|---|---|
| R-T004-1 | API token 90 ngày bị lộ | Revoke token `k2gK8ZBuNg11CNTRL` → tạo mới → cập nhật `TS_API_TOKEN` trong `.env` + `tailnet-settings.md` | **Trước khi** chia sẻ repo hoặc nộp báo cáo |
| R-T004-2 | Auth key `tag:wazuh` pre-approved bị lộ: tới khi dùng, người có key thêm được thiết bị `tag:wazuh` không qua duyệt (tới được `tag:soar:8443`) | ✅ **Đóng 2026-11-24**: key single-use đã tiêu thụ lúc `wazuh01` join (API: `invalid: true`, `revoked: 2026-11-24T10:09:28Z`); API devices: tailnet chỉ có **1** thiết bị `wazuh01` mang `tag:wazuh` (`machines-wazuh01.png`). Trong khoảng tạo key (09:55:58Z) → tiêu thụ (10:09:28Z) không có thiết bị lạ | đã xong |

## Kết quả T005 (2026-11-24)

Chạy bằng `scripts/host/wazuh01-tailscale-window.ps1` → trong VM `scripts/wazuh01/tailscale-join.sh`
(auth key qua biến `LC_TSKEY` của SSH → stdin → `tailscale up --auth-key=file:/dev/stdin`; không in, không ghi đĩa,
không trên dòng lệnh). Bằng chứng: `evidence/T005/20261124-1008/{window.txt,t005-verify.txt,machines-wazuh01.png}`.

**Cửa sổ provisioning**: mở 10:08:47Z → đóng 10:09:42Z (**55 s**), join exit 0. ⚠️ Cửa sổ **không có egress
filter** (`ufw`/`harden-egress.sh` chưa có — T014): trong 55 s đó `wazuh01` ra Internet tự do qua VMnet8; DNS tạm
qua gateway VMnet8 (`resolvectl`, tự revert). Đóng cửa sổ kiểm bằng SSH qua NIC1: carrier `ens33` = 0, không
default route (không dùng `vmrun readVariable` — SP5).

| Tiêu chí | Kết quả | Dòng bằng chứng (`t005-verify.txt` trừ khi ghi khác) |
|---|---|---|
| Tag `tag:wazuh` | ✅ ĐẠT | `AdvertiseTags: ["tag:wazuh"]`; `Self.Tags: ['tag:wazuh']`; API devices: `tags: ['tag:wazuh']`, `authorized: True` |
| `ip_forward = 0` | ✅ ĐẠT | `net.ipv4.ip_forward = 0`; `net.ipv6.conf.all.forwarding = 0` |
| Không quảng bá route / exit node | ✅ ĐẠT | `AdvertiseRoutes: null`; `PrimaryRoutes: None`; API: `advertisedRoutes: None`, `enabledRoutes: None` |
| Không nhận route / không dùng exit node | ✅ ĐẠT | `RouteAll: false`; `ExitNodeID: ""`; `ExitNodeIP: ""`; bảng 52 chỉ có `100.100.100.100` và `fd7a:115c:a1e0::53` (DNS), không subnet |
| Không Tailscale SSH | ✅ ĐẠT | `RunSSH: false` |
| MagicDNS / accept-dns | ✅ ĐẠT | `CorpDNS: true`; `MagicDNSSuffix: <TS_TAILNET>`; `resolvectl query <WAZUH_TAILNET_FQDN>` → `<WAZUH_TAILNET_IP> -- link: tailscale0`; `tailscale0` DNS `100.100.100.100` |
| `tailscale status` | ✅ ĐẠT | `BackendState: Running`, `Self.Online: True`, `Peers: 0`; `<WAZUH_TAILNET_IP>  wazuh01  <WAZUH_TAILNET_FQDN>  linux` |
| Phiên bản | 1.104.7, `apt-mark hold` | `tailscale 1.104.7 hold ok installed` → `docs/01-ky-thuat/versions.md` |
| Không chạy như operator | ✅ | `OperatorUser: null` |
| Auth key không còn trên VM | ✅ | đếm chuỗi `tskey-`: `~/.bash_history` 0, `ps` 0, `/proc/*/environ` 0, `/etc` (đọc được) 0, `journalctl -b` 0, `/var/log` 0, `/opt/soc-lab` 0 chuỗi dạng khoá; `/var/lib/tailscale` root-only không đọc được — `tailscaled` không lưu auth key và key đã `invalid` nên không còn giá trị |

Sau khi đóng cửa sổ: `Self.Online: False`, journal `tailscaled` chỉ còn các lần dial control thất bại → không
còn đường ra. API `lastSeen: 10:13:13Z` (sau giờ đóng) là lúc server ghi nhận phiên long-poll hết hạn, không phải
kết nối mới (carrier 0 suốt từ 10:09:42Z).

**Chưa làm của T005**: nối thiết bị thử `tag:soar` (chờ nhóm SOAR / auth key `tag:soar`, D2) → nghiệm thu
"`tailscale status` trên cả hai đầu" làm cùng T006.

## T006 — việc còn lại trước khi chạy được (cập nhật 2026-11-24, sau T007)

| # | Việc | Ai | Chặn T006? | Ghi chú |
|---|---|---|---|---|
| B1 | Tạo auth key `tag:soar` (single-use, pre-approved, 7 ngày) | chủ dự án (console) | **CHẶN** | runbook T004 bước (d); chỉ tạo khi thiết bị sẵn sàng để key không nằm chờ |
| B2 | Thiết bị thử `tag:soar` (máy nhóm SOAR hoặc laptop riêng) cài Tailscale, join bằng B1, online cùng lúc với `wazuh01` | nhóm SOAR / chủ dự án | **CHẶN** | cũng là phần còn thiếu của T005 ("`tailscale status` cả hai đầu") |
| B3 | Quyết định thứ tự: `wazuh01` phải online suốt T006 (NIC NAT kết nối 15–30 phút). Trước T008 = cửa sổ **không có egress filter** dài; sau T008 = có bộ lọc | chủ dự án | **quyết định** | khuyến nghị: làm T006 **sau T008** (đổi thứ tự SP4 → SP1 trong tasks.md) |
| B4 | Listener tạm trên `wazuh01`: 55000/9200 (python, không cần root), 22 (sshd sẵn có), 443/1514 (cần root) | chủ dự án (sudo) | có | nếu ufw đã bật: [T1] chỉ cho 55000/9200 vào → deny 22/443/1514 bị chặn ở **cả** ACL lẫn ufw (và K2: ts-input có thể bỏ qua ufw) — ghi cả hai lớp vào kết quả |
| B5 | Listener webhook `${SOAR_WEBHOOK_PORT}` (8443 **tạm** *(bản nháp cũ, đã đổi sang 443/HTTPS — 2026-11-28, xem `docs/01-ky-thuat/interface/CHANGELOG.md`)*) trên thiết bị `tag:soar` để thử luồng `tag:wazuh → tag:soar` | nhóm SOAR | có | xác nhận cổng (D3) trước; đổi cổng → render + Save policy |
| B6 | Script dò: `tests/wazuh01/acl-probe.sh` (phía wazuh01) + lệnh phía SOAR, ghi `evidence/SPIKE-SP4/<ts>/acl-probe.txt` | Claude | không (viết được ngay) | chưa viết |
| B7 | Giới hạn gói từ **trang giá công khai** (node sharing, tagged device có tính seat không) | chủ dự án | không | T006 yêu cầu; hiện chỉ có trang Billing |
| B8 | R-T004-1 xoay vòng API token | chủ dự án | không | trước khi chia sẻ repo/nộp báo cáo |

| B9 | Đo độ trễ + đường đi `tag:soar` ↔ `wazuh01`: `tailscale ping <peer>` (≥ 10 lần, ghi "via DERP(...)" hay "via <ip:port>" trực tiếp), `tailscale status` cột relay/direct, thời gian phản hồi API 55000 qua tailnet | Claude (script) + nhóm SOAR | không | T010 (SP1 §8.6): STUN **hoạt động** (`udp=true`, endpoint STUN tìm được, R1 cho qua 80 gói) → kỳ vọng có đường trực tiếp; DERP (TCP 443) là dự phòng. Con số "25 lần UDP is blocked" từng ghi là logtail phát lại của tiến trình trước (lúc NIC NAT ngắt), không phải trạng thái thật |

**T006 đang chặn ở B1 + B2** (cần thiết bị/khoá `tag:soar` — phụ thuộc bên ngoài), sau đó là quyết định B3.

## Kết quả T006

(chưa làm)

## Kết luận

(chưa kết luận — sau T006)
