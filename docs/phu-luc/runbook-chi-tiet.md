# Phụ lục G — Runbook Chi tiết theo Task

> Tài liệu này gộp nội dung từ 5 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/phu-luc/runbook-chi-tiet.md -->

# Runbook T004 — Tạo tailnet, policy, auth key (làm tay trên Admin console)

Làm **đúng thứ tự** dưới đây. Bước (b) phải xong trước (d): ô chọn tag khi tạo auth key chỉ hiện
`tag:wazuh`/`tag:soar` sau khi policy có `tagOwners` cho hai tag đó.

📷 = cần chụp ảnh làm bằng chứng → lưu `evidence/T004/<YYYYMMDD-HHMM>/<tên>.png`.
Trước khi lưu ảnh: che email thật (hoặc để nguyên nếu repo private — quyết định một lần, ghi vào evidence),
**không bao giờ** chụp màn hình đang hiện giá trị auth key / API token.

| Bước | Việc | 📷 | Tên ảnh |
|---|---|---|---|
| (a) | Tạo tailnet riêng cho đồ án: đăng nhập `https://login.tailscale.com` bằng tài khoản quản trị (nên là tài khoản riêng cho đồ án, không phải tailnet cá nhân đang dùng). Ghi tên tailnet (Settings → General, dạng `tailXXXX.ts.net`) | không bắt buộc | — |
| (b) | Trên host: điền `INFRA_ADMIN_LOGIN` (email quản trị) và `SOAR_WEBHOOK_PORT` (tạm 8443 *(bản nháp cũ, đã đổi sang 443/HTTPS — 2026-11-28, xem `docs/phu-luc/interface-tich-hop-soar.md`)*) trong `.env` → `.\scripts\host\tailscale-policy-render.ps1 \| Set-Clipboard` → Admin console → **Access controls** → chế độ JSON editor → xoá hết, dán → **Save**. Server tự chạy khối `tests`; lỗi thì không lưu được — chụp lỗi, báo lại, không sửa tay trên console | 📷 **bắt buộc** (trang Access controls sau khi Save thành công, thấy phần `tests`) | `acl-saved.png` |
| (c) | **DNS** → bật MagicDNS (không thêm global nameserver). **Settings → Device management**: đặt *Key expiry* (ghi giá trị), bật *Device approval* (duyệt thiết bị mới). | 📷 **bắt buộc** (trang DNS; trang Device management) | `dns.png`, `device-mgmt.png` |
| (d) | **Settings → Keys**: (1) *Generate API access token* — hết hạn ngắn nhất đủ dùng (≤ 7–30 ngày); (2) *Generate auth key* ×2: **không** Reusable, **không** Ephemeral, **Pre-approved** bật, **Expiration 7 ngày**, **Tags**: key 1 = `tag:wazuh`, key 2 = `tag:soar`. Mỗi giá trị chỉ hiện một lần → chép thẳng vào `.env` ở bước (e) | 📷 **bắt buộc** — chỉ chụp **danh sách** key sau khi tạo (thấy tag, hết hạn, ID), KHÔNG chụp hộp thoại hiện khoá | `keys.png` |
| (e) | Ghi vào `.env` (local): `TS_TAILNET`, `TS_API_TOKEN`, `TS_WAZUH_AUTHKEY`, `TS_SOAR_AUTHKEY`. **Không dán vào chat, không commit.** Kiểm: `git status --short` không có `.env`; `git check-ignore -v .env` in ra rule `.gitignore` | không chụp (chỉ chép output 2 lệnh git vào `evidence/T004/<ts>/git-status.txt`) | — |
| (f) | Điền `configs/tailscale/tailnet-settings.md`: 4 mục (MagicDNS, key expiry, device approval, thiết lập khác đã đổi) + bảng metadata key (KHÔNG ghi giá trị) + khối JSON đọc qua API | không (đã có ảnh ở c, d) | — |
| (g) | Mở `https://tailscale.com/pricing`, ghi giới hạn gói miễn phí (số user, số thiết bị, thiết bị gắn tag có tính không, node sharing, ACL/tests có trong gói không) vào `docs/phu-luc/nghien-cuu-kha-thi.md` kèm ngày đọc | 📷 **bắt buộc** (trang giá, thấy ngày trên đồng hồ/URL) | `evidence/SPIKE-SP4/<ts>/pricing.png` |

Nghiệm thu T004 (tasks.md): policy lưu thành công (tests PASS) + `acl-saved.png`; `tailnet-settings.md` đủ 4 mục;
`git status` không thấy `.env`.

Ghi chú:
- Đổi `SOAR_WEBHOOK_PORT` sau này → render lại và Save lại policy, ghi `docs/phu-luc/interface-tich-hop-soar.md` (contract).
- Auth key hết hạn sau 7 ngày: nếu T005 làm muộn hơn, tạo key mới theo đúng (d).


---

<!-- Nguồn gốc: docs/phu-luc/runbook-chi-tiet.md -->

# Runbook T022 — Dựng `fw01` (OPNsense 26.7)

📷 = chụp ảnh → `evidence/T022/<YYYYMMDD-HHMM>/`. 🖐 = thao tác tay của chủ dự án; 🤖 = Claude làm từ host (báo khi tới bước).
Thông số: data-model §2 — 1 vCPU, 2048 MB, 20 GB, 4 NIC (VMnet2/3/4/5), **không** NIC NAT/bridged.

## Dữ kiện đã xác minh (2026-11-24)

| Câu hỏi | Kết luận | Căn cứ |
|---|---|---|
| OPNsense 26.7 dựa trên FreeBSD bản nào? | **FreeBSD 15.1-RELEASE-p1** | quét chuỗi phiên bản kernel trong `OPNsense-26.7-dvd-amd64.iso` (SHA-256 ở `evidence/ISO/20261124-0440/`) |
| Kiểu guest OS trong VMware | **FreeBSD 15 64-bit** (`guestOS = "freebsd15-64"`) — Workstation 17.6.4 có sẵn kiểu này. Nếu sau khi cài `uname -r` khác 15.x thì đổi kiểu (VM tắt); kiểu guest chỉ ảnh hưởng giá trị mặc định | danh sách kiểu guest trong thư viện của bản VMware đang cài: FreeBSD 11…15 64-bit |
| Loại card mạng | **e1000** → driver `em(4)` → tên `em0..em3`, có sẵn trong mọi kernel FreeBSD. (vmxnet3 → `vmx(4)` cũng chạy được trên FreeBSD 15 và nhanh hơn, nhưng lab lưu lượng thấp; chọn e1000 để tên NIC cố định, dễ đối chiếu.) `vmx-nic-map.ps1 -NicType e1000` ép `ethernetN.virtualDev = "e1000"` | — |
| RTC | **cần** `rtc.diffFromUTC = "0"`: FreeBSD coi RTC là UTC (không có `/etc/wall_cmos_clock`) — chốt cho `docs/phu-luc/phien-ban-va-tien-do.md` §1 | — |

## Ép thứ tự card và đối chiếu MAC ↔ emN

1. 🖐 Trong VMware, card đầu tiên trong wizard là `ethernet0`; mỗi lần **Add → Network Adapter** tạo `ethernet1`, `ethernet2`,
   `ethernet3` theo thứ tự. Đặt lần lượt **Custom → VMnet2, VMnet3, VMnet4, VMnet5**.
2. 🤖 VM còn tắt: kiểm thứ tự + đặt MAC tĩnh theo VMnet (cố định, tái lập được khi dựng lại):

   ```powershell
   .\scripts\host\vmx-nic-map.ps1 -Vm fw01 -ExpectVnets VMnet2,VMnet3,VMnet4,VMnet5 -SetStaticMac -NicType e1000
   ```

   Quy ước MAC: `00:50:56:0A:01:<VMnet>` (dải MAC tĩnh VMware; byte `01` = fw01):

   | .vmx | VMnet | Vùng / IP | MAC tĩnh | Vai trò OPNsense |
   |---|---|---|---|---|
   | ethernet0 | VMnet2 | WAN-sim `10.10.10.254/24` | `00:50:56:0A:01:02` | **WAN** |
   | ethernet1 | VMnet3 | DMZ `10.10.20.254/24` | `00:50:56:0A:01:03` | OPT1 → đổi tên `DMZ` |
   | ethernet2 | VMnet4 | Internal `10.10.30.254/24` | `00:50:56:0A:01:04` | OPT2 → đổi tên `INTERNAL` |
   | ethernet3 | VMnet5 | SOC/Mgmt `10.10.40.254/24` | `00:50:56:0A:01:05` | **LAN** (GUI/SSH chỉ ở SOC — data-model §2) |

3. Trong guest, **không** giả định `em0 = ethernet0` (FreeBSD đánh số theo thứ tự PCI; VMware đặt `ethernet0` khe 32, các card
   sau vào khe/bridge khác). Màn hình console **1) Assign interfaces** in danh sách `emN` kèm MAC → chọn theo **byte cuối MAC**
   (`…:02` = WAN, `…:05` = LAN, `…:03` = OPT1, `…:04` = OPT2). Kiểm lại: shell (option 8) `ifconfig em0 | grep ether` … `em3`.

## Các bước

| # | Ai | Việc | 📷 |
|---|---|---|---|
| 1 | 🖐 | VMware → New VM (Custom): **Other → FreeBSD 15 64-bit**; tên `fw01`, thư mục `D:\VMs\soc-lab\fw01` (file `fw01.vmx`); 1 CPU / 1 core; 2048 MB; mạng Custom **VMnet2**; đĩa 20 GB, một file; CD = `OPNsense-26.7-dvd-amd64.iso`. Xoá USB controller, sound, printer. **Chưa bật VM** | — |
| 2 | 🖐 | VM Settings → Add → Network Adapter ×3: Custom **VMnet3**, **VMnet4**, **VMnet5** (đúng thứ tự). Không thêm NAT/bridged | — |
| 3 | 🤖 | `vmx-set-rtc-utc.ps1 -Vm fw01` (không `-Start`) + `vmx-nic-map.ps1 … -SetStaticMac -NicType e1000` (bảng trên); lưu output vào evidence | — |
| 4 | 🖐 | Bật VM, boot DVD → đăng nhập `installer` / `opnsense` → Install (**UFS**, đủ cho 2 GB RAM) → đĩa 20 GB → **đặt mật khẩu root mới** ngay trong installer (lưu trong trình quản lý mật khẩu + `.env` `OPNSENSE_ROOT_PASSWORD`, KHÔNG gửi chat) → Reboot, gỡ ISO (VM Settings → CD → bỏ "Connect at power on") | — |
| 5 | 🖐 | Console **1) Assign interfaces**: không VLAN, không LAGG; gán theo MAC (mục trên): WAN = `…:02`, LAN = `…:05`, OPT1 = `…:03`, OPT2 = `…:04` | 📷 `assign-interfaces.png` (danh sách emN + MAC) |
| 6 | 🖐 | Console **2) Set interface IP**: LAN `10.10.40.254/24`, **không** gateway, **không** DHCP server, không IPv6, GUI HTTPS. WAN `10.10.10.254/24` tĩnh, **không upstream gateway**, không IPv6, không DHCP | — |
| 7 | 🖐 | Host: trình duyệt `https://10.10.40.254` (cảnh báo cert tự ký — chấp nhận) → đăng nhập root + mật khẩu mới; bỏ qua wizard hoặc chỉ đặt hostname `fw01`, domain `lab.local`, timezone **Etc/UTC**, **không** DNS upstream | 📷 `dashboard.png` |
| 8 | 🖐 | Interfaces → OPT1: Enable, mô tả `DMZ`, IPv4 tĩnh `10.10.20.254/24`; OPT2: Enable, `INTERNAL`, `10.10.30.254/24`. **WAN: bỏ tick "Block private networks" và "Block bogon networks"** (WAN-sim là `10.10.10.0/24` RFC1918 — nếu để tick, mọi lưu lượng từ `kali01` bị chặn trước khi tới rule) | 📷 `interfaces-overview.png`, `wan-block-private-off.png` |
| 9 | 🖐 | Console shell (8): `uname -r` (kỳ vọng 15.1), `date -u`, `ifconfig -l` | — |
| 10 | 🤖 | Kiểm từ host: `ping 10.10.40.254`, GUI 443 mở; `root/opnsense` **không** đăng nhập được (thử một lần qua GUI — chủ dự án làm); lệch giờ ≤ 2 s (so `date -u` bước 9); tắt VM → snapshot `00-os-installed` → `docs/phu-luc/snapshot-he-thong.md`; cập nhật `docs/phu-luc/phien-ban-va-tien-do.md` | — |

## Chưa làm ở T022 (để task sau)

- Rule firewall theo data-model §4.1, syslog tới `wazuh01:514`, NTP/DNS (Unbound) cho các vùng, `config.xml` đã che bí mật (T027–T029).
- **Đường SSH từ host tới VM vùng khác** (cần cho `lab-netcheck` đọc carrier của `web01`/`kali01` — SP5): host chỉ có adapter
  VMnet5 → cần route `10.10.20.0/24`, `10.10.10.0/24` qua `10.10.40.254` trên host (`route add`, quyền admin) **và** rule `fw01`
  cho `10.10.40.1` → cổng 22 các VM đó. Quyết định khi viết rule (T027).
- SP6 (T011): plugin `os-wazuh-agent` — sau khi `fw01` ở `00-os-installed`.


---

<!-- Nguồn gốc: docs/phu-luc/runbook-chi-tiet.md -->

# Runbook T023 — Dựng `web01` (Ubuntu Server 22.04.5)

📷 = chụp ảnh → `evidence/T023/<YYYYMMDD-HHMM>/`. 🖐 = chủ dự án; 🤖 = Claude (báo khi tới bước).
Thông số (data-model §2): 1 vCPU, 2048 MB, 20 GB; `ethernet0` VMnet3 (DMZ) `10.10.20.10/24` gw `10.10.20.254`;
`ethernet1` NAT (VMnet8) **chỉ cho cửa sổ provisioning**, `startConnected = FALSE`.

## Trạng thái `.vmx` sau bước chuẩn bị (🤖 2026-11-24 17:27Z — `evidence/T023/20261124-1727/vmx-prep.txt`)

| .vmx | Mạng | MAC tĩnh | startConnected | Tên NIC dự kiến trong guest* | Vai trò |
|---|---|---|---|---|---|
| ethernet0 | VMnet3 (custom) | `00:50:56:0A:03:03` | TRUE | `ens32` | DMZ `10.10.20.10/24` |
| ethernet1 | NAT (VMnet8) | `00:50:56:0A:03:08` | **FALSE** | `ens33` | provisioning (apt) — ngắt mặc định |

\* VMware đặt e1000 đầu tiên ở khe PCI 32 → `ens32`, card thứ hai khe 33 → `ens33` (giống `wazuh01`). **Phải xác nhận**
trong guest bằng MAC (bước 7) — không giả định. `rtc.diffFromUTC = "0"`, `guestOS = ubuntu-64`, card **e1000**.
Quy ước MAC: `00:50:56:0A:<VM>:<VMnet>`, web01 = `03` (`docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`).

## fw01 bật hay tắt khi cài?

- **Lúc cài Ubuntu (bước 2–6): không cần fw01** — bộ cài chạy offline (không có Internet, bỏ qua mirror). Khuyến nghị
  **tắt fw01** trong lúc này: vừa để chụp snapshot `fw01 00-os-installed` (đang chờ), vừa đỡ RAM.
- **Lúc đưa khoá SSH lên (bước 8–9): cần fw01 BẬT.** Host (`10.10.40.1`, mạng LAN/SOC của fw01) tới `10.10.20.10` đi qua
  fw01: luật mặc định của OPNsense trên LAN là **"Default allow LAN to any"** (chưa bị thay — T028 mới thay bằng
  P01–P15), phía DMZ trả về theo trạng thái kết nối. Chỉ cần thêm **route trên host** — không mở cửa sổ NAT, không sửa
  luật fw01.

## Các bước

| # | Ai | Việc | 📷 |
|---|---|---|---|
| 1 | 🖐 | (Nếu chưa) tắt `fw01` (console 5) + đặt Guest OS FreeBSD 15 64-bit → báo Claude chụp `fw01 00-os-installed`. Đóng rồi mở lại tab `web01` trong VMware để GUI nạp `.vmx` mới; VM Settings → Network Adapter → Advanced: MAC `00:50:56:0A:03:03` và `…:03:08` | — |
| 2 | 🖐 | Bật `web01`, boot ISO → **Try or Install Ubuntu Server** → ngôn ngữ English, bàn phím theo máy → loại cài **Ubuntu Server** (không chọn *minimized*: thiếu công cụ chẩn đoán; không thêm "search for third-party drivers") | — |
| 3 | 🖐 | **Network**: card MAC `…:03:03` (thường `ens32`) → *Edit IPv4* → **Manual**: Subnet `10.10.20.0/24`, Address `10.10.20.10`, Gateway `10.10.20.254`, Name servers `10.10.20.254`, Search domains để trống. Card `…:03:08` (thường `ens33`, *not connected*) → **Disabled**. Không proxy. Mirror: bộ cài báo không kiểm được mirror (không có Internet) → **Continue without network/ offline** | 📷 `installer-network.png` |
| 4 | 🖐 | **Storage**: *Use an entire disk* (20 GB) + LVM (mặc định). Ở màn tóm tắt, sửa `ubuntu-lv` → **Max** (bộ cài 22.04 mặc định chỉ cấp ~10 GB cho LV) | 📷 `installer-storage.png` |
| 5 | 🖐 | **Profile**: Your name tuỳ ý; **Server name `web01`**; username (nên giống `wazuh01`, vd. `nguyen`); mật khẩu mạnh **mới** (lưu trình quản lý mật khẩu; **không** gửi chat, không ghi repo). Ubuntu Pro: **Skip** | — |
| 6 | 🖐 | **SSH**: tick **Install OpenSSH server**; **Allow password authentication over SSH: BẬT tạm** (để đưa khoá ở bước 9, tắt ở bước 10); **không** Import SSH identity (cần Internet). **Featured Server Snaps: không chọn gì**. Cài xong → *Reboot Now* → khi được nhắc gỡ CD, nhấn Enter; sau đó VM Settings → CD/DVD bỏ tick *Connected* + *Connect at power on* | — |
| 7 | 🖐 | Đăng nhập console, ghi lại (bảng "Thông tin cần ghi" dưới đây): `ip -br link`, `ip -br addr`, `ip route`, `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`, `date -u`, `uname -r`, `lsblk`, `snap list` | 📷 `console-facts.png` |
| 8 | 🖐 | Bật `fw01`. Trên host, **PowerShell (Run as administrator)**: `route -p add 10.10.20.0 mask 255.255.255.0 10.10.40.254` (route lâu dài; cùng mục T027). Kiểm: `ping 10.10.20.10` | — |
| 9 | 🖐 | Host, PowerShell thường — SSH lần đầu, **so fingerprint** với bước 7 trước khi gõ `yes`, nhập mật khẩu; đưa khoá `soc-lab_ed25519` lên (bỏ CR như T003): `Get-Content $env:USERPROFILE\.ssh\soc-lab_ed25519.pub \| ssh <user>@10.10.20.10 "umask 077; mkdir -p ~/.ssh; tr -d '\r' >> ~/.ssh/authorized_keys"` | — |
| 10 | 🤖 | Kiểm SSH bằng khoá (BatchMode); (cần sudo — chủ dự án nhập mật khẩu một lần) tắt `PasswordAuthentication` bằng drop-in `/etc/ssh/sshd_config.d/10-soc-nopass.conf` + `sshd -t` + reload; điền `.env` (`SSH_TARGET_WEB01`, `NAT_IFACE_WEB01`); kiểm `lab-netcheck -Vms wazuh01,web01`; lệch giờ ≤ 2 s; tắt VM → snapshot `00-os-installed` → `docs/phu-luc/snapshot-he-thong.md` | — |

## Thông tin cần ghi lại (bước 7) — không có bí mật

| Mục | Lệnh | Dùng để |
|---|---|---|
| Tên NIC DMZ + MAC | `ip -br link` (dòng MAC `00:50:56:0a:03:03`) | xác nhận NIC DMZ (kỳ vọng `ens32`) |
| **Tên NIC NAT** + MAC | `ip -br link` (dòng MAC `00:50:56:0a:03:08`) | **`NAT_IFACE_WEB01`** trong `.env`/`.env.example` (kỳ vọng `ens33`) |
| IP / route | `ip -br addr`, `ip route` | `10.10.20.10/24` trên NIC DMZ; `default via 10.10.20.254`; NIC NAT DOWN, không địa chỉ |
| **Fingerprint host key** | `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` | so khi SSH lần đầu từ host (bước 9) — chống nhầm máy; ghi vào `docs/phu-luc/snapshot-he-thong.md` |
| Username | — | **`SSH_TARGET_WEB01=<user>@10.10.20.10`** (khoá: `WAZUH_SSH_KEY` dùng chung, hoặc đặt `SSH_KEY_WEB01`) |
| Giờ | `date -u` | lệch so với host ≤ 2 s (`docs/phu-luc/phien-ban-va-tien-do.md` §1) |
| Kernel / đĩa / snap | `uname -r`, `lsblk`, `snap list` | `docs/phu-luc/phien-ban-va-tien-do.md`; LV ~ 19 GB; snap rỗng hoặc chỉ snap nền |

Mật khẩu user **không** ghi đâu cả ngoài trình quản lý mật khẩu (nếu cần dùng trong script thì đặt `.env` biến riêng).

## Sau T023 (không thuộc runbook này)

- Netplan cho NIC NAT phục vụ cửa sổ provisioning (`lab-provision.ps1 -Open -Vm web01`): `ens33` `dhcp4: true`,
  `optional: true`, `dhcp4-overrides: {route-metric: 50}` để apt đi NAT khi NIC cắm, tự mất route khi ngắt; render từ
  template giống `wazuh01` — làm cùng task provisioning web01 (T045/US1), cần sudo.
- Tuỳ chọn: gỡ `snapd` nếu không dùng (bớt dịch vụ chạy nền) — quyết định ở task hardening web01.


---

<!-- Nguồn gốc: docs/phu-luc/runbook-chi-tiet.md -->

# Runbook T024 — Dựng `dc01` (Windows Server 2022 Evaluation, Desktop Experience)

📷 = chụp ảnh → `evidence/T024/<YYYYMMDD-HHMM>/<tên file>`. 🖐 = chủ dự án; 🤖 = Claude (báo khi tới bước).
Thông số (data-model §2, tasks T024): 2 vCPU, **3072 MB**, **50 GB thin**; `ethernet0` **VMnet4** (Internal)
`10.10.30.10/24` gw `10.10.30.254`; **không có NIC NAT**; RDP 3389 + WinRM 5985 sẽ nghe (data-model §2).
AD DS/DNS **không** thuộc T024 (cài ở task AD sau).

| Mục | Giá trị |
|---|---|
| ISO | `C:\iso\ISO_DIR\SERVER_EVAL_x64FRE_en-us.iso` (nhãn `SSS_X64FREE_EN-US_DV9` = Server 2022 build 20348), SHA-256 `3e4fa6d8…5255325` đã ghi ở `evidence/ISO/20261124-0440/sha256.txt` |
| Thư mục VM | `D:\VMs\soc-lab\dc01\dc01.vmx` |
| MAC `ethernet0` | `00:50:56:0A:04:04` tĩnh (quy ước `00:50:56:0A:<VM>:<VMnet>`, dc01 = `04`) |
| Firmware | **UEFI** (mặc định của VMware cho Windows Server 2022), Secure Boot bật — Server 2022 không cần TPM |
| Card mạng | `e1000e` (mặc định cho guest Windows Server 2022; driver có sẵn trong Windows, không cần chờ VMware Tools) |
| Đồng hồ | **KHÔNG** đặt `rtc.diffFromUTC` (`docs/phu-luc/phien-ban-va-tien-do.md` §1: Windows coi RTC là giờ địa phương). `tools.syncTime = FALSE` |
| Múi giờ Windows | **phải trùng host**: host = `SE Asia Standard Time` (UTC+07:00). VMware cấp RTC theo giờ địa phương host → nếu Windows để mặc định *Pacific Time* (bản en-us) thì giờ UTC lệch 15 giờ |

## RAM — đọc trước

Host có **13.7 GB** RAM. Profile `ad` (fw01 2 + wazuh01 4 + dc01 3 = **9 GB**, cộng kali01 = 11 GB) để lại rất ít cho
Windows host. **Trong lúc cài T024 chỉ bật `dc01`** (3 GB): bộ cài offline, VMware Tools và nghiệm thu
`CopyFileFromHostToGuest` đều không cần mạng → không cần fw01/wazuh01. Đóng trình duyệt/ứng dụng nặng trước khi bật.

## A. Tạo VM trong VMware Workstation 17 (🖐)

*File → New Virtual Machine…*

| # | Màn hình wizard | Chọn |
|---|---|---|
| A1 | Type of configuration | **Custom (advanced)** |
| A2 | Hardware compatibility | **Workstation 17.x** (mới nhất trong danh sách) |
| A3 | Guest OS installation | **I will install the operating system later** — **không** dùng Easy Install (Easy Install ghi khoá/mật khẩu vào file trả lời cạnh VM và tự cài sai edition) |
| A4 | Guest operating system | **Microsoft Windows** → Version **Windows Server 2022** |
| A5 | Name / Location | Name **`dc01`**, Location **`D:\VMs\soc-lab\dc01`** |
| A6 | Firmware type | **UEFI**, tick **Secure Boot** |
| A7 | Processors | Number of processors **1**, cores per processor **2** (= 2 vCPU) |
| A8 | Memory | **3072 MB** |
| A9 | Network type | **Use host-only networking** (tạm — đổi sang VMnet4 ở A15) |
| A10 | I/O controller | mặc định (**LSI Logic SAS**) |
| A11 | Virtual disk type | mặc định (**NVMe**) |
| A12 | Disk | **Create a new virtual disk** |
| A13 | Disk capacity | **50 GB**, **KHÔNG** tick *Allocate all disk space now* (thin); **Store virtual disk as a single file** |
| A14 | Disk file | `dc01.vmdk` (mặc định) |
| A15 | *Customize Hardware…* | **Network Adapter** → **Custom: Specific virtual network → VMnet4**, tick *Connect at power on*. **New CD/DVD** → *Use ISO image file* = ISO ở trên, tick **Connect at power on**. **Sound Card** → Remove. **Printer** → Remove. **USB Controller** giữ (chuột/bàn phím HID). **Không** thêm Network Adapter thứ hai |
| A16 | Finish | **Bỏ tick** *Power on this virtual machine after creation* |

📷 `wizard-summary.png` — màn tóm tắt trước khi Finish (thấy VMnet4, 3072 MB, 2 CPU, 50 GB).
**Xong khi**: có `D:\VMs\soc-lab\dc01\dc01.vmx`, VM **chưa bật** → báo Claude.

## B. Chỉnh `.vmx` (🤖, VM tắt)

1. `vmrun list` không có `dc01`; sao lưu `dc01.vmx.orig` (không commit).
2. `vmx-nic-map.ps1 -Vm dc01 -ExpectVnets VMnet4 -SetStaticMac` → `ethernet0` static `00:50:56:0A:04:04`
   (giữ `virtualDev` mà VMware đặt, kỳ vọng `e1000e`).
3. `tools.syncTime = "FALSE"`, `sound.present = "FALSE"`, `usb.vbluetooth.startConnected = "FALSE"`,
   `isolation.tools.hgfs.disable = "TRUE"`, CD/DVD trỏ ISO + `startConnected = "TRUE"`; **không** ghi `rtc.diffFromUTC`.
4. In bảng NIC → `evidence/T024/<ts>/vmx-prep.txt`. 🖐 sau đó: đóng tab `dc01` trong VMware rồi mở lại để GUI nạp `.vmx`.

## C. Cài và cấu hình Windows (🖐, trên console VMware)

| # | Việc | 📷 | Xong khi |
|---|---|---|---|
| C1 | Bật `dc01`. Màn *Press any key to boot from CD or DVD…* hiện ~5 s — **nhấn phím ngay** (bấm vào cửa sổ VM trước). Lỡ → VM vào EFI/PXE: *VM → Power → Reset* rồi thử lại | — | Thấy Windows Setup |
| C2 | Language/Time/Keyboard: English (United States) / theo máy / US → *Install now* | — | |
| C3 | Edition: **Windows Server 2022 Standard Evaluation (Desktop Experience)** | 📷 `setup-edition.png` | Đúng dòng có *(Desktop Experience)* |
| C4 | Chấp nhận license → **Custom: Install Microsoft Server Operating System only** → chọn *Drive 0 Unallocated Space 50.0 GB* → Next (Setup tự chia phân vùng EFI/MSR/Recovery) | 📷 `setup-disk.png` | Bắt đầu copy file |
| C5 | Sau reboot: đặt mật khẩu **Administrator** — mạnh, **mới** (≥ 16 ký tự, sinh bằng trình quản lý mật khẩu), lưu ngay vào trình quản lý mật khẩu dưới tên `WIN_ADMIN_PASSWORD`. **Không** gửi chat, không ghi repo, không chụp ảnh màn hình này | — | Đăng nhập được (*VM → Send Ctrl+Alt+Del* hoặc Ctrl+Alt+Insert) |
| C6 | Server Manager tự mở: *Manage → Server Manager Properties* → tick **Do not start Server Manager automatically at logon** (đỡ RAM/thời gian đăng nhập; không ảnh hưởng chức năng). Đóng hộp *Try Windows Admin Center* (tick *Don't show*) | — | |
| C7 | **Múi giờ**: Settings → Time & Language → Date & time → Time zone **(UTC+07:00) Bangkok, Hanoi, Jakarta**; tắt *Set time automatically* (không có mạng/NTP; NTP tới fw01 làm ở T037). Kiểm PowerShell: `Get-TimeZone` → `SE Asia Standard Time`; `[DateTime]::UtcNow.ToString('u')` khớp `date -u`/giờ UTC host trong ≤ 2 s | 📷 `timezone-utc.png` (cửa sổ PowerShell có 2 lệnh trên + giờ host) | Lệch UTC ≤ 2 s |
| C8 | **VMware Tools**: menu VMware *VM → Install VMware Tools…* (thay CD bằng tools ISO) → trong guest mở ổ D: → `setup64.exe` → **Typical** → reboot. Kiểm: `Get-Service VMTools` = Running | 📷 `vmware-tools.png` (Programs and Features hoặc `Get-Service VMTools` + phiên bản) | VMTools Running; độ phân giải màn hình tự đổi theo cửa sổ |
| C9 | **Tên máy**: PowerShell admin `Rename-Computer -NewName dc01 -Restart` | — | Sau reboot `hostname` = `dc01` |
| C10 | **IP tĩnh** (PowerShell admin; NIC duy nhất, xác nhận MAC trước): `Get-NetAdapter \| ft Name,MacAddress,Status` → MAC `00-50-56-0A-04-04` (tên thường `Ethernet0`). Rồi: `New-NetIPAddress -InterfaceAlias Ethernet0 -IPAddress 10.10.30.10 -PrefixLength 24 -DefaultGateway 10.10.30.254` ; `Set-DnsClientServerAddress -InterfaceAlias Ethernet0 -ServerAddresses 10.10.30.10,127.0.0.1` (tự trỏ — dc01 sẽ là DNS của AD theo data-model P08; trước khi cài AD DS sẽ chưa phân giải được tên, **bình thường**). Tắt IPv6 **không** cần (AD dùng được ::1) | 📷 `ipconfig-all.png` (`ipconfig /all`: Host Name dc01, MAC, IP, gw, DNS) | `ipconfig /all` đúng 4 giá trị |
| C11 | Mạng hỏi *Allow your PC to be discoverable…* → **No** (profile Public cho tới khi thành DC; sau khi lên domain tự thành *DomainAuthenticated*) | — | |
| C12 | **RDP** (data-model §2 liệt kê 3389): `Set-ItemProperty 'HKLM:\System\CurrentControlSet\Control\Terminal Server' fDenyTSConnections 0` ; `Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'`. **NLA giữ bật** (mặc định). Chưa kiểm được từ host — host không có adapter VMnet4, cần route + rule fw01 (T027/T028) | — | `Get-NetTCPConnection -LocalPort 3389 -State Listen` có kết quả |
| C13 | **Windows Update: KHÔNG chạy** (không có mạng; không cần). *Không* bật lại *Set time automatically* | — | |
| C14 | Ghi thông tin cho tài liệu (không bí mật): `winver` / `(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuild,UBR`, `slmgr /dlv` (ngày hết hạn Evaluation 180 ngày), `Get-Volume C` | 📷 `os-facts.png` | Có build `20348.x`, ngày hết hạn eval |
| C15 | CD/DVD: *VM Settings → CD/DVD* bỏ tick **Connected** và **Connect at power on** (đang là tools ISO/Windows ISO) | — | |

## D. Nghiệm thu + snapshot (🤖 + 🖐)

| # | Ai | Việc | Xong khi |
|---|---|---|---|
| D1 | 🖐 | Host, PowerShell (thường) — **không** ghi mật khẩu vào lịch sử: `$c = Get-Credential Administrator` rồi `& "C:\Program Files (x86)\VMware\VMware Workstation\vmrun.exe" -T ws -gu $c.UserName -gp $c.GetNetworkCredential().Password CopyFileFromHostToGuest D:\VMs\soc-lab\dc01\dc01.vmx <file thử trên host> C:\Users\Administrator\t024-copy-test.txt` ; trong guest `Get-FileHash` file đó | 📷 `copy-test.png` (lệnh + exit 0 + hash hai phía; mật khẩu không hiện) | Hash host = guest |
| D2 | 🤖 | Đọc lại `.vmx` (`vmx-nic-map.ps1 -Vm dc01 -ExpectVnets VMnet4`: 1 NIC, không NAT), `docs/phu-luc/phien-ban-va-tien-do.md` (Server 2022 build), `docs/phu-luc/phien-ban-va-tien-do.md` §dc01 | PASS |
| D3 | 🖐 | Tắt dc01 trong guest (*Shut down*) | `vmrun list` không còn dc01 |
| D4 | 🤖 | `vmrun snapshot dc01.vmx 00-os-installed` (tắt, không RAM); `docs/phu-luc/snapshot-he-thong.md` ghi **đã đặt mật khẩu Administrator (không ghi giá trị)**; đánh dấu T024 | snapshot có trong `listSnapshots` |

## Sau T024 (không thuộc runbook này)

- AD DS + DNS (`Install-WindowsFeature AD-Domain-Services`, promote forest), Sysmon, agent Wazuh — task AD sau.
  > **Thay đổi (2026-11-26)**: AD gọn `corp.internal` + agent Wazuh, **bỏ Sysmon** (T070–T075 bản gọn, `docs/phu-luc/snapshot-he-thong.md`).
- Route host `10.10.30.0/24 via 10.10.40.254` + rule fw01 cho RDP/WinRM từ `HOST_MGMT` — T027/T028.
- Evaluation hết hạn sau 180 ngày (`slmgr /rearm` được tối đa 5 lần) — ghi ngày hết hạn vào `docs/phu-luc/snapshot-he-thong.md`.


---

<!-- Nguồn gốc: docs/phu-luc/runbook-chi-tiet.md -->

# Runbook T027 (+ T028) — Cấu hình `fw01` (OPNsense 26.7)

📷 = chụp ảnh → `evidence/P3-fw01/<YYYYMMDD-HHMM>/<tên>.png`. 🖐 = chủ dự án (GUI); 🤖 = Claude (kiểm bằng lệnh).
Nguồn sự thật: data-model §1 (zone), §2 (VM), **§4.1 (P01–P15)**; tasks T027 (interface, alias, quản trị fw01, 8 mục
"Từ T022"), T028 (rule, syslog, NTP, Unbound), T029 (sanitize config). Runbook gộp T027 + T028 vì thứ tự an toàn đan xen;
mỗi bước ghi thuộc task nào.

**Bí mật**: mật khẩu root chỉ ở `.env` (`OPNSENSE_ROOT_PASSWORD`) / trình quản lý mật khẩu — không gửi chat. File
`config.xml` export chứa hash mật khẩu + khoá TLS của GUI → **lưu ngoài repo** (`D:\VMs\soc-lab\backups\fw01\`); bản vào
repo chỉ là bản đã che (T029).

## 0. Hiện trạng (snapshot `00-os-installed`, `docs/phu-luc/snapshot-he-thong.md`)

| Interface OPNsense | NIC | VMnet | IP | Vùng |
|---|---|---|---|---|
| WAN | `em0` | VMnet2 | `10.10.10.254/24` | WAN-sim |
| OPT1 | `em1` | VMnet3 | `10.10.20.254/24` | DMZ |
| OPT2 | `em2` | VMnet4 | `10.10.30.254/24` | Internal |
| LAN | `em3` | VMnet5 | `10.10.40.254/24` | SOC/Mgmt (host `10.10.40.1`) |

Interface/IP **đã đúng** từ T022 — T027 chỉ đổi mô tả + kiểm. Rule hiện có: mặc định OPNsense (LAN: anti-lockout +
"Default allow LAN to any" IPv4/IPv6; WAN/OPT: không rule → chặn). Dnsmasq DNS/DHCP, Unbound, NTP đang chạy.
Không có gateway, **không** NIC trên VMnet8.

## 1. GUI hay CLI?

| Việc | Cách | Lý do |
|---|---|---|
| Mọi **thay đổi** cấu hình (rule, alias, dịch vụ, quản trị) | **🖐 GUI** | Đường chuẩn, có lịch sử config (System → Configuration → History) để quay lại từng thay đổi. Sửa tay `/conf/config.xml` qua shell dễ hỏng và không ghi lịch sử. API cần tạo API key/secret (thêm một bí mật) — không cần cho lab |
| **Kiểm** (rule đang nạp, cổng đang nghe, bộ đếm rule, log chặn, đọc `config.xml`) | **🤖 SSH** (khoá `soc-lab_ed25519`, chỉ từ host, chỉ LAN) sau bước 2 | Kiểm lặp được, ghi evidence dạng text: `pfctl -sr`, `pfctl -vvsr`, `pfctl -t <alias> -T show`, `sockstat -4l`, `ntpq -pn`, `grep` `config.xml`, `/var/log/filter/latest.log` |
| Kiểm từ phía VM | 🤖 SSH tới web01/kali01, 🖐 console dc01 | `nc -zv -w3`, `curl`, `dig`, `Test-NetConnection` |
| Sao lưu | 🖐 GUI tải `config.xml` lần đầu; 🤖 sau đó `scp` qua SSH | |
| Snapshot VMware | 🤖 `vmrun` (fw01 tắt → không RAM) | |

## 2. Sao lưu và khôi phục

**Trước khi sửa** (bước B):
1. 🤖 fw01 đang **tắt** → `vmrun snapshot fw01.vmx pre-T027` (không RAM, vài giây).
2. 🖐 Bật fw01 → GUI *System → Configuration → Backups* → **Download configuration** (không tick mã hoá, hoặc tick +
   mật khẩu riêng trong trình quản lý mật khẩu) → lưu `D:\VMs\soc-lab\backups\fw01\config-pre-T027-<ts>.xml`.
   🤖 ghi SHA-256 vào `evidence/P3-fw01/<ts>/backup.txt` (chỉ hash + đường dẫn, không nội dung).
3. Sau **mỗi bước** dưới đây, OPNsense tự lưu một bản lịch sử; xong mỗi nhóm lớn 🤖 `scp root@10.10.40.254:/conf/config.xml`
   → cùng thư mục backup (tên theo bước).

**Nếu tự khoá mình khỏi GUI** (thứ tự thử, nhẹ → nặng):

| # | Cách | Ghi chú |
|---|---|---|
| R1 | Anti-lockout rule (LAN → fw01 443/22/80) **giữ bật** cho tới bước 6 PASS | Rule ngầm, đứng trước mọi rule LAN; đổi rule LAN sai cũng không khoá được GUI |
| R2 | Console VMware → **8) Shell** → `pfctl -d` (tắt packet filter tới lần reload kế tiếp) → vào GUI sửa rule → Apply (tự bật lại) | Console luôn vào được, không phụ thuộc mạng. Sau bước 1 console hỏi mật khẩu root |
| R3 | Console → **13) Restore a backup** → chọn bản lịch sử trước thay đổi lỗi | Dùng lịch sử trong `/conf/backup/` |
| R4 | Console → **2) Set interface IP address** / **1) Assign interfaces** | Khi đổi nhầm IP/interface LAN |
| R5 | Console → **3) Reset the root password** | Khi quên mật khẩu (cần vào console — trước khi bật mật khẩu console thì không hỏi gì) |
| R6 | `vmrun revertToSnapshot fw01.vmx pre-T027` | Quay về trạng thái trước T027 hoàn toàn |

## 3. Quyết định cần chủ dự án chốt (trước bước 6)

| # | Vấn đề | Đề xuất |
|---|---|---|
| Q1 | data-model **P10** chỉ cho host → **DMZ net, Internal net** (22/3389/5985). T027 (2) cần host → `kali01` `10.10.10.66:22` (WAN-sim) để `lab-netcheck` đọc carrier qua SSH | Thêm **P10k**: SOC, nguồn `HOST_MGMT`, đích `KALI01=10.10.10.66`, TCP 22, pass, log — cập nhật data-model §4.1 + `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`. (`kali01@Internal 10.10.30.66` đã nằm trong P10) |
| Q2 | Outbound NAT: OPNsense tự sinh NAT cho LAN/OPT ra WAN → kali01/web01 thấy nguồn là `10.10.10.254` thay vì IP thật | **Tắt** (*Disable outbound NAT rule generation*): lab là mạng định tuyến thuần, không cần NAT; giữ IP nguồn thật trong log WAF/Wazuh. Không có Port Forward (kali01 vào thẳng `10.10.20.10` qua P01) |
| Q3 | IPv6 | Tắt *Allow IPv6* (lab chỉ IPv4; bỏ rule "Default allow LAN IPv6") |
| Q4 | HTTP 80 → 301 HTTPS trên GUI | Tắt redirect (P11 chỉ có 443, 22) |
| Q5 | Anti-lockout | Giữ tới khi P11 PASS, rồi **tắt** để P11 là đường duy nhất (P11 có log) — hoặc giữ hẳn nếu muốn an toàn (ghi lệch so với data-model) |

**Đã chốt 2026-11-25**: Q1 **có** (P10k, data-model §4.1 đã sửa); Q2 **tắt** Outbound NAT; Q3 **tắt** IPv6; Q4 **tắt**
redirect HTTP; Q5 giữ anti-lockout tới khi bước 6 PASS rồi **tắt**. Snapshot `pre-T027` đã chụp 2026-11-25 13:27:07Z
(fw01 tắt, không RAM). `.env` `HOST_LAN_CIDR` → `192.168.0.0/24` (Wi-Fi host `192.168.0.103/24`).

**Giờ (chốt 2026-11-25, R-22)**: host vào Modern Standby → VM dừng, đồng hồ guest tụt (fw01 −2400.6 s). Quyết định:
không cho host ngủ khi lab chạy + **resync giờ từ host** trước mỗi phiên test và mỗi khi host vừa ngủ dậy (hiện làm tay
như `evidence/P3-fw01/20261125-1458/timesync.txt`; sau T108 là `scripts/host/lab-timesync.ps1`). Không mở NTP vào host.
**Mỗi phiên làm bước 6–11**: 🤖 đo lệch fw01 (và VM đang chạy) trước khi test rule; > 2 s → resync trước.

## 4. Các bước (thứ tự thực hiện)

RAM: bước B–5 chỉ cần **fw01** (2 GB); bước 6–8 thêm **web01 + kali01** (6 GB); bước 9 + 10 cần **wazuh01** (fw01 + web01
+ wazuh01 = 8 GB); bước 10 phần Internal: **fw01 + dc01 (+ wazuh01)** = 5–9 GB. Không bật cả 5 VM cùng lúc (13 GB > host).

Ký hiệu ô GUI: *Menu → Trang* › **Ô** = giá trị. Sau mỗi trang: **Save** rồi **Apply changes** (nếu có).

### B. Sao lưu (T027) — xem §2

PASS: `vmrun listSnapshots fw01.vmx` có `pre-T027`; file backup tồn tại, SHA-256 ghi trong `backup.txt`.

### 1. Danh tính + quản trị fw01 (T027 mục 1, 4, 5)

| Trang | Ô = giá trị |
|---|---|
| *System → Settings → General* | **Hostname** = `fw01`; **Domain** = `lab.local`; **Time zone** = `Etc/UTC`; **DNS servers**: để trống; bỏ tick **Allow DNS server list to be overridden by DHCP/PPP on WAN** |
| *System → Settings → Administration* › Web GUI | **Protocol** = HTTPS; **TCP port** = 443 (mặc định); tick **Disable web GUI redirect rule** (Q4); **Listen Interfaces** = **LAN** (chỉ LAN); **Disable anti-lockout**: **để trống** (Q5, bước 6 mới quyết) |
| *System → Settings → Administration* › Console | tick **Password protect the console menu** — **chỉ sau khi** chắc mật khẩu root trong trình quản lý mật khẩu đúng (đăng nhập GUI bằng nó vừa xong) |

📷 `general.png`, `administration-webgui.png`.
PASS (🤖 từ host): `curl -k -m5 https://10.10.40.254` → 200; `curl -m5 http://10.10.40.254` → không kết nối (redirect tắt).
(🖐 console) menu hỏi mật khẩu; prompt hiện `root@fw01`.

### 2. SSH chỉ LAN, chỉ khoá (T027 mục 6) — mở đường kiểm CLI cho Claude

| Trang | Ô = giá trị |
|---|---|
| *System → Access → Users* › `root` › edit | **Authorized keys** = nội dung `%USERPROFILE%\.ssh\soc-lab_ed25519.pub` (một dòng `ssh-ed25519 …`) → Save |
| *System → Settings → Administration* › Secure Shell | tick **Enable Secure Shell**; tick **Permit root user login**; **bỏ tick Permit password login**; **Listen Interfaces** = **LAN**; SSH port 22 |

📷 `administration-ssh.png` (không chụp ô khoá đầy đủ cũng được — khoá công khai không phải bí mật).
PASS (🤖): `ssh -i soc-lab_ed25519 -o BatchMode=yes root@10.10.40.254 'hostname; uname -r'` → `fw01.lab.local`,
`15.1-RELEASE-p1`; thử không khoá → `Permission denied (publickey)`; `sockstat -4l | egrep ':(22|80|443) '` → chỉ
`10.10.40.254` (và 127.0.0.1). Ghi fingerprint host key (`ssh-keygen -lf /conf/sshd/ssh_host_ed25519_key.pub`) vào
`docs/phu-luc/snapshot-he-thong.md`. 🤖 `scp` `config.xml` → backup `after-step2`.

### 3. Interface, WAN, IPv6 (T027 mục 8 + mô tả)

| Trang | Ô = giá trị |
|---|---|
| *Interfaces → [OPT1]* | **Description** = `DMZ` (giữ IPv4 Static `10.10.20.254/24`, IPv6 None) |
| *Interfaces → [OPT2]* | **Description** = `INT` |
| *Interfaces → [LAN]* | **Description** = `SOC` (giữ định danh `lan`) |
| *Interfaces → [WAN]* | kiểm: **Block private networks** và **Block bogon networks** **không tick**; IPv4 Static `10.10.10.254/24`; **IPv4 Upstream Gateway** = Auto-detect/none (không gateway); IPv6 None |
| *Interfaces → Settings* | tick **Turn off IPv6** (Q3) — bản 26.7 không còn *Allow IPv6* ở *Firewall → Settings → Advanced* |

📷 `interfaces-overview.png` (nghiệm thu T027: "ảnh Interfaces").
PASS (🤖): `grep` khối `<wan>` trong `/conf/config.xml` không có `<blockpriv>`/`<blockbogons>`; `ifconfig em0..em3` đúng
IP + MAC `00:50:56:0a:01:02..05`; `netstat -rn -f inet` không có `default`.

### 4. Tắt DHCP/Dnsmasq + Outbound NAT (T027 mục 7, Q2)

| Trang | Ô = giá trị |
|---|---|
| *Services → Dnsmasq DNS & DHCP → General* | bỏ tick **Enable** → Save/Apply (Unbound giữ DNS; thiết kế không DHCP) |
| *Firewall → NAT → Outbound* | **Mode** = **Disable outbound NAT rule generation** → Save/Apply |

📷 `dnsmasq-off.png`, `outbound-nat.png`.
PASS (🤖): `sockstat -4l | grep ':67 '` rỗng; `pgrep dnsmasq` rỗng; `pfctl -sn` không có dòng `nat on`.

### 5. Alias (T027 — nghiệm thu "ảnh Aliases") → `configs/opnsense/aliases.md`

*Firewall → Aliases → +* (Type, Content; Description ghi "data-model §1/§2"):

| Name | Type | Content |
|---|---|---|
| `LAB_WAN` | Network(s) | `10.10.10.0/24` |
| `LAB_DMZ` | Network(s) | `10.10.20.0/24` |
| `LAB_INT` | Network(s) | `10.10.30.0/24` |
| `LAB_SOC` | Network(s) | `10.10.40.0/24` |
| `HOST_MGMT` | Host(s) | `10.10.40.1` |
| `WAZUH` | Host(s) | `10.10.40.10` |
| `WEB01` | Host(s) | `10.10.20.10` |
| `DC01` | Host(s) | `10.10.30.10` |
| `KALI01` | Host(s) | `10.10.10.66` (nếu chốt Q1) |
| `TAILNET` | Network(s) | `100.64.0.0/10` |
| `NAT_VMNET` | Network(s) | `192.168.111.0/24` (= `NAT_VMNET_CIDR` trong `.env`) |
| `P_WEB` | Port(s) | `80`, `443` |
| `P_AGENT` | Port(s) | `1514`, `1515` |
| `P_MGMT` | Port(s) | `22`, `3389`, `5985` |
| `P_FWMGMT` | Port(s) | `443`, `22` |

📷 `aliases.png`. PASS (🤖): `pfctl -t <tên> -T show` khớp bảng cho mọi alias kiểu host/network.
🤖 viết `configs/opnsense/aliases.md` từ bảng này.

### 6. Route host + rule SOC (LAN) — P11, P10, P10k, P12, P13 (T027 mục 2–3, T028)

**6a. Route trên host** — 🖐 PowerShell **Run as administrator** (gắn vào adapter VMnet5 để không bị áp lên Wi-Fi):

```powershell
$if = (Get-NetAdapter -Name 'VMware Network Adapter VMnet5').ifIndex
# dọn bản 10.10.20.0/24 đang bị gắn nhầm cả vào Wi-Fi (route -p không chỉ IF)
Get-NetRoute -DestinationPrefix 10.10.20.0/24 -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false
foreach ($n in '10.10.10.0/24','10.10.20.0/24','10.10.30.0/24') {
  New-NetRoute -DestinationPrefix $n -InterfaceIndex $if -NextHop 10.10.40.254 -PolicyStore PersistentStore | Out-Null }
Get-NetRoute -DestinationPrefix 10.10.*.0/24 | ft DestinationPrefix,NextHop,InterfaceAlias,PolicyStore
```

PASS: 3 route, đều `VMware Network Adapter VMnet5`, có trong PersistentStore; không route `10.10.*` trên Wi-Fi.
🤖 ghi vào `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`.

**6b. Rule trên *Firewall → Rules → SOC (LAN)*** — thứ tự từ trên xuống (kéo thả). Mỗi rule: **Action**, **Interface** =
SOC, **Direction** = in, **TCP/IP Version** = IPv4, **Protocol**, **Source**, **Destination**, **Destination port range**,
**Log** = tick theo cột Log, **Description** bắt đầu bằng mã `Pxx` (để grep log).

| Thứ tự | Mã | Action | Proto | Source | Destination | Port | Log |
|---|---|---|---|---|---|---|---|
| 1 | P11 | Pass | TCP | `HOST_MGMT` | **This Firewall** (hoặc `SOC address`) | 443, 22 (2 rule hoặc alias port `P_FWMGMT`) | ✔ |
| 2 | P10 | Pass | TCP | `HOST_MGMT` | `LAB_DMZ` | `P_MGMT` | ✔ |
| 3 | P10 | Pass | TCP | `HOST_MGMT` | `LAB_INT` | `P_MGMT` | ✔ |
| 4 | P10k | Pass | TCP | `HOST_MGMT` | `KALI01` | 22 | ✔ (nếu chốt Q1) |
| 5 | P12 | Pass | UDP | `WAZUH` | **SOC address** | 53, 123 | — |
| 6 | P13 | Block | any | any | any | — | ✔ |

Sau đó **disable** (không xoá) hai rule "Default allow LAN to any rule" (IPv4, IPv6) → Apply.
Lưu ý: lưu lượng fw01 tự gửi đi (P14 syslog) không đi qua rule *in* của SOC — OPNsense cho phép mặc định "traffic
from firewall itself"; không cần rule riêng.

📷 `rules-soc.png`.
PASS:
- 🤖 GUI `https://10.10.40.254` vẫn vào; SSH fw01 vẫn được (P11).
- 🤖 `ssh nguyen@10.10.20.10 hostname` → `web01` (P10, đi qua route mới).
- 🤖 `ssh kali@10.10.10.66 hostname` → kali01 (P10k) — lần đầu đăng nhập mật khẩu (🖐 nhập), đưa khoá
  `soc-lab_ed25519`, tắt SSH mật khẩu trên kali01; `lab-netcheck -Vms kali01` → `nat-state-readable` PASS.
- 🤖 `Test-NetConnection 10.10.20.10 -Port 80` → False **và** `/var/log/filter/latest.log` có dòng block với nhãn P13.
- Q5: nếu chọn tắt anti-lockout → *Administration* › tick **Disable anti-lockout** → kiểm lại GUI/SSH ngay; hỏng → R2.

### 7. Floating P15 (T028) — đặt trước mọi rule interface

*Firewall → Rules → Floating → +*: **Action** = Block; **Quick** = tick; **Interface** = WAN, DMZ, INT (chọn nhiều);
**Direction** = in; IPv4; Protocol any; Source any; **Destination** = `TAILNET` (rule 1) / `NAT_VMNET` (rule 2);
**Log** = tick; Description `P15 …`.

📷 `rules-floating.png`.
PASS (🤖 qua SSH kali01): `nc -zv -w3 192.168.111.10 22` và `nc -zv -w3 100.100.100.100 53` → timeout; log fw01 có
2 dòng block nhãn P15 với nguồn `10.10.10.66`.

### 8. WAN-sim — P01, P02 (T028)

| Thứ tự | Mã | Action | Proto | Source | Destination | Port | Log |
|---|---|---|---|---|---|---|---|
| 1 | P01 | Pass | TCP | any | `WEB01` | `P_WEB` | ✔ |
| 2 | P02 | Block | any | any | any | — | ✔ |

📷 `rules-wan.png`.
PASS (🤖 từ kali01): `nc -zv -w3 10.10.20.10 80` → **"Connection refused"** (gói tới được web01 — nginx chưa cài ở
T023, RST = đã qua firewall; sau khi cài nginx đổi thành `curl` 200) **và** bộ đếm P01 (`pfctl -vvsr | grep -A2 P01`) tăng;
`nc -zv -w3 10.10.20.10 22` → **timeout** + log P02; `nc -zv -w3 10.10.40.10 1514` → timeout + log P02;
`curl -k -m5 https://10.10.10.254` → timeout (GUI không nghe WAN) + log P02.

### 9. DMZ — P03, P04, P05, P06 (T028) + Unbound

| Thứ tự | Mã | Action | Proto | Source | Destination | Port | Log |
|---|---|---|---|---|---|---|---|
| 1 | P03 | Pass | TCP | `WEB01` | `WAZUH` | `P_AGENT` | — |
| 2 | P04 | Pass | UDP | `LAB_DMZ` | **DMZ address** | 53, 123 | — |
| 3 | P05 | Block | any | `LAB_DMZ` | `LAB_INT` | — | ✔ |
| 4 | P06 | Block | any | any | any | — | ✔ |

*Services → Unbound DNS → General*: **Enable** tick; **Network Interfaces** = DMZ, SOC; **Outgoing Network Interfaces** =
(mặc định); bỏ tick **Register DHCP leases / static mappings**; *Query Forwarding*: không có máy chủ nào (không ra
Internet). Host override (`fw01/web01/wazuh01.lab.local`) làm ở T028 cùng bảng policy-matrix.

📷 `rules-dmz.png`, `unbound.png`.
PASS (🤖 từ web01): `dig +short @10.10.20.254 fw01.lab.local` có trả lời (sau override) / `dig @10.10.20.254 .` không
timeout; `nc -zv -w3 10.10.30.10 445` → timeout + log **P05** (sinh alert 100203 sau này); `curl -m5 http://10.10.10.66` *(Thay đổi 2026-11-26: rule thực tế 100204)*
→ timeout + log P06; `nc -zv -w3 10.10.40.10 1514` → bộ đếm **P03** tăng (wazuh01 chưa cài manager — bằng chứng là
`pfctl -vvsr` + `sudo tcpdump -ni ens32 'tcp port 1514' -c 1` trên wazuh01 thấy SYN từ `10.10.20.10`).

### 10. Internal — P07, P08, P09 (T028) — cần dc01

| Thứ tự | Mã | Action | Proto | Source | Destination | Port | Log |
|---|---|---|---|---|---|---|---|
| 1 | P07 | Pass | TCP | `DC01` | `WAZUH` | `P_AGENT` | — |
| 2 | P08 | Pass | UDP | `LAB_INT` | **INT address** | 123 | — |
| 3 | P09 | Block | any | any | any | — | ✔ |

📷 `rules-int.png`.
PASS: 🤖 host `Test-NetConnection 10.10.30.10 -Port 3389` → True (P10); 🖐 console dc01 PowerShell:
`Test-NetConnection 10.10.20.10 -Port 22` → False + log P09; `Test-NetConnection 10.10.40.10 -Port 1514` → bộ đếm P07
tăng / tcpdump trên wazuh01 thấy SYN từ `10.10.30.10`.

### 11. NTP + syslog (T028) — chuẩn bị cho chrony T037, Wazuh T034

| Trang | Ô = giá trị |
|---|---|
| *Services → Network Time → General* | **Interface(s)** = DMZ, INT, SOC; **Time servers**: xoá các `*.opnsense.pool.ntp.org` (không có Internet — để lại thì ntpd chỉ báo unreachable); bảo đảm có **Orphan mode** (stratum, vd. `12`) để fw01 tự phục vụ giờ local clock |
| *System → Settings → Logging → Remote* (26.x có thể là *Logging / targets*) → + | **Enabled** tick; **Transport** = TCP(4); **Applications**: để trống (= tất cả) hoặc `filter` + `system`; **Levels**: info trở lên; **Hostname** = `10.10.40.10`; **Port** = 514; **RFC5424** = **bỏ tick** (= BSD/RFC3164); Description `P14 syslog → wazuh01` |

📷 `ntp.png`, `syslog-remote.png`.
PASS (🤖): `sockstat -4l | grep ':123 '` có `10.10.20.254`, `10.10.30.254`, `10.10.40.254`; `ntpq -pn` không lỗi
(orphan/LOCAL); trên wazuh01 `sudo tcpdump -ni ens32 'tcp port 514 and host 10.10.40.254' -c 3` thấy SYN (wazuh01 có
nhận hay không là việc T034 — ufw của wazuh01 phải cho `10.10.40.254 → 514/tcp`).

### 12. Chốt (T027/T028 → T029) — **XONG 2026-11-25**: `pf-rules.txt`, `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`, snapshot `01-policy` 17:53:33Z; T029 (sanitize) còn mở

- 🤖 `scp` `config.xml` cuối → backup ngoài repo; T029 viết `sanitize-opnsense.ps1` → `configs/opnsense/config.sanitized.xml`.
- 🤖 `pfctl -sr` + `pfctl -vvsr` → `evidence/P3-fw01/<ts>/pf-rules.txt`; bảng P01–P15 ↔ rule thật →
  `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`; cập nhật `docs/phu-luc/snapshot-he-thong.md`, `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`, data-model (Q1).
- 🖐 tắt fw01 (console 5) → 🤖 snapshot `01-policy` (không RAM).

## Lệch đã thấy khi lập kế hoạch (2026-11-25)

- Host có route `10.10.20.0/24 via 10.10.40.254` **trùng trên cả Wi-Fi** (do `route -p` không chỉ IF) — dọn ở 6a.
- `.env` `HOST_LAN_CIDR=192.168.1.0/24` nhưng Wi-Fi host hiện là `192.168.0.103/24` — `lab-netcheck` kiểm chồng lấn
  dựa trên biến này → cập nhật `.env` (🖐) nếu mạng nhà là `192.168.0.0/24`.
