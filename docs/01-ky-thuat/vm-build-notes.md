# Ghi chú dựng VM (áp dụng ngay lúc tạo mỗi VM)

Các phát hiện trong lúc dựng VM mà mọi VM sau phải áp dụng từ đầu. Mỗi mục: phát hiện ở đâu, áp cho VM nào,
cách làm, cách kiểm.

## 1. Đồng hồ RTC của guest phải là UTC — `rtc.diffFromUTC = "0"`

- **Phát hiện**: T003 (`wazuh01`), 2026-11-24. Bằng chứng: `evidence/T003/20261124-0907/netplan-check.txt`
  (trước), `evidence/T003/20261124-0907/after-rtc-reboot.txt` (sau).
- **Triệu chứng**: `date -u` trong guest lệch **+7 giờ** so với UTC của host (đúng bằng múi giờ host UTC+7);
  `timedatectl` báo `RTC in local TZ: no`, `System clock synchronized: no`. VMware Workstation cấp RTC cho guest
  theo giờ địa phương của host, còn guest Linux đọc RTC như UTC. Lab không có NTP ra ngoài (NTP nội bộ ở
  `fw01`, chưa có), nên guest không tự sửa được → sai dấu thời gian log, FAIL V-02 (lệch ≤ 2 s).
- **Cách làm** (VM phải tắt; script kiểm không có VM khác đang chạy, sao lưu `.vmx`, idempotent):

  ```powershell
  .\scripts\host\vmx-set-rtc-utc.ps1 -Vm <vm> -Start
  ```

- **Áp cho**:

  | VM | Áp? | Ghi chú |
  |---|---|---|
  | `wazuh01` | ✅ đã áp (T003) | lệch sau khi sửa: 0 s |
  | `web01` (Ubuntu) | ✅ ngay sau khi tạo VM, **trước** khi cài OS | |
  | `kali01` (Kali) | ✅ ngay sau khi tạo VM | Linux coi RTC là UTC |
  | `fw01` (OPNsense 26.7 = FreeBSD 15.1) | ✅ **áp trước khi cài** (chốt 2026-11-24) | FreeBSD coi RTC là UTC (không có `/etc/wall_cmos_clock`); kiểm `date -u` sau khi cài (runbook T022) |
  | `dc01` (Windows) | ❌ không áp | Windows mặc định coi RTC là giờ địa phương → giữ mặc định của VMware; kiểm `w32tm /stripchart` / giờ UTC sau khi cài |

- **Kiểm** (ghi vào evidence của task tạo VM): so epoch `date -u +%s` trong guest với host, lệch ≤ 2 s;
  `grep rtc.diffFromUTC <vm>.vmx` = `"0"`.
- **Hệ quả phụ**: file tạo khi đồng hồ còn lệch có mtime ở tương lai cho tới khi giờ thật vượt qua; vô hại,
  nhưng nên áp sửa **trước khi cài OS** để tránh hẳn.

- **Bổ sung T027 (2026-11-25) — host ngủ**: `rtc.diffFromUTC=0` chỉ đúng **lúc boot**. Khi host vào Modern Standby,
  VM bị dừng và đồng hồ guest tụt đúng bằng thời gian ngủ (fw01 −2400.6 s sau 40 phút) — không có Tools time sync/NTP
  upstream để bắt kịp. Cách xử lý: không cho host ngủ khi lab chạy; resync giờ từ host (`lab-timesync.ps1`, T108;
  research R-22).

## 2. web01 (T023, 2026-11-24) — ghi chú khi dựng

| Mục | Giá trị / ghi chú |
|---|---|
| Hostname / user | `web01` / `nguyen` (đăng nhập SSH chỉ bằng khoá `soc-lab_ed25519`; mật khẩu user chỉ trong trình quản lý mật khẩu) |
| NIC | `ens32` = ethernet0 VMnet3 (MAC `00:50:56:0a:03:03`) `10.10.20.10/24`, gw `10.10.20.254`; `ens33` = ethernet1 NAT (MAC `00:50:56:0a:03:08`), `startConnected=FALSE` |
| Fingerprint host key ed25519 | `SHA256:b4lg41PvQT8/SKQWm3jsYtKCU0nY3LQu3u05E8nDCTM` (lấy từ máy; ký tự sau `KCU` là số **0**) |
| Kernel / OS | 5.15.0-119-generic / Ubuntu 22.04.5 LTS |
| Snap | `core20`, `lxd`, `snapd` có sẵn trong bản cài mặc định (không chọn thêm ở "Featured Server Snaps"); gỡ hay giữ quyết định ở task hardening web01 |
| Bộ cài báo `apt update` / mirror lỗi | **Bình thường**: cài offline, VM không có Internet (NIC NAT ngắt) — gói cập nhật làm trong cửa sổ provisioning |
| Ổ đĩa | LVM, `ubuntu-lv` 18.2 GB (đã chỉnh Max; mặc định bộ cài chỉ ~10 GB) |
| SSH mật khẩu | **tắt** bằng `/etc/ssh/sshd_config.d/10-soc-nopass.conf` (đứng trước `50-cloud-init.conf` do bộ cài tạo — với sshd, giá trị đầu tiên thắng) — `scripts/web01/t023-finish.sh` |
| `ens33` admin-down | bộ cài chọn *Disabled* → link không UP → không đọc được `carrier` (`Invalid argument`) → lab-netcheck FAIL `nat-state-readable`. Sửa: `/etc/netplan/60-soc-web01-nat.yaml` bật link **không địa chỉ, không DHCP** (giống wazuh01). Áp dụng cho kali01: NIC NAT phải UP-không-địa-chỉ |
| Đường SSH từ host | route host `10.10.20.0/24 via 10.10.40.254` (admin, `-p`) + luật mặc định "LAN → any" của fw01 (T028 sẽ thay bằng luật cụ thể cho `10.10.40.1 → 10.10.20.10:22`) |
| Đồng hồ | `rtc.diffFromUTC=0` trước khi cài; lệch so với host +0.58…+0.71 s (sai số ≤ RTT/2 ≈ 0.27 s); NTP chưa đồng bộ (chặn — chrony tới fw01 ở T037) |
| CD/DVD | `sata0:1.startConnected = FALSE`; đã `vmrun disconnectNamedDevice sata0:1` lúc chạy (`sr0` báo 2097151 sector = giá trị giữ chỗ khi không có đĩa) |

## 3. kali01 (T025, 2026-11-25) — chuẩn bị `.vmx` từ ảnh VMware dựng sẵn

Không cài từ ISO: dùng ảnh chính thức `kali-linux-2024.4-vmware-amd64` (đĩa `twoGbMaxExtentSparse`, 41 extent).
Bằng chứng: `evidence/T025/20261125-1117/vmx-prep.txt`.

| Mục | Giá trị / ghi chú |
|---|---|
| Thư mục / file | `D:\VMs\soc-lab\kali01\kali01.vmx`; **giữ nguyên** tên `kali-linux-2024.4-vmware-amd64.vmdk` + `-s001..-s041.vmdk` (descriptor tham chiếu theo tên, đã kiểm đủ 41 dòng `RW` + 41 file). Bản gốc: `kali01.vmx.orig` cạnh file (không commit) |
| Mở trong VMware | *File > Open* `kali01.vmx`; nếu hỏi *moved or copied* → chọn **I copied it** (sinh UUID mới) |
| Phần cứng | 2 vCPU (`cpuid.coresPerSocket=1`), 2048 MB (theo data-model, ảnh gốc 4 vCPU/2 GB); `virtualHW.version=8` giữ nguyên; `guestOS=debian12-64` (gốc `debian10-64`) |
| Đĩa | dung lượng ảo **~80 GB** (sparse, chiếm thực tế ~14 GB) — khác "40 GB" trong T025; giữ nguyên, không thu nhỏ |
| NIC | `ethernet0` custom **VMnet2** (WAN), e1000, MAC tĩnh `00:50:56:0A:05:02`, `startConnected=TRUE`; `ethernet1` **NAT**, e1000, MAC `00:50:56:0A:05:08`, `startConnected=FALSE` (`vmx-nic-map.ps1 -ExpectVnets VMnet2,NAT` PASS) |
| IP dự kiến | `eth0` `10.10.10.66/24`, gw `10.10.10.254` (WAN). Kịch bản `ad`: đổi `ethernet0` sang VMnet4 + `10.10.30.66` |
| NIC NAT trong guest | phải **UP, không địa chỉ, không DHCP** (bài học web01 §2) để `lab-netcheck` đọc `carrier` qua SSH; tên NIC → `NAT_IFACE_KALI01` trong `.env` |
| Đồng hồ | `rtc.diffFromUTC=0` (`vmx-set-rtc-utc.ps1`) trước lần bật đầu tiên; `tools.syncTime=FALSE` |
| Tắt | sound (`sound.present=FALSE`), bluetooth ảo (`usb.vbluetooth.startConnected=FALSE`), shared folders (`isolation.tools.hgfs.disable=TRUE`) |
| `annotation` | **đã xoá** (chứa user/pass mặc định `kali/kali`) |
| Mật khẩu mặc định | `kali/kali` phải đổi ngay lần đăng nhập đầu sang `${KALI_USER_PASSWORD}` (chỉ trong trình quản lý mật khẩu); nghiệm thu: đăng nhập `kali/kali` thất bại |
| Log Wazuh | **miễn trừ** (constitution III, v4.1.0): không cài agent, không mở 1514 từ WAN/Internal; bằng chứng attacker = output có mốc UTC + pcap trong `evidence/` |

### kali01 — trong guest (2026-11-25, người dựng làm tay trên console)

| Mục | Giá trị / ghi chú |
|---|---|
| NetworkManager | `eth0` (MAC `00:50:56:0a:05:02`) → profile **`lab-vmnet2`**: `10.10.10.66/24`, gw `10.10.10.254`, manual; `eth1` (MAC `00:50:56:0a:05:08`) → profile **`lab-nat-noaddr`**: `ipv4.method disabled`, `ipv6.method disabled` (UP không địa chỉ → đọc được `carrier`). **2026-11-30**: thêm `eth2` (MAC `00:50:56:0a:05:04`, VMnet4) → profile **`lab-vmnet4`** `10.10.30.66/24` gw `10.10.30.254` metric 200, autoconnect=no (chỉ profile ad); `ip_forward=0` persistent |
| Profile mặc định | "Wired connection 1/2" (DHCP tự sinh) **đã xoá** — nếu NM tự tạo lại sau khi đổi MAC/NIC thì xoá tiếp, nếu không eth1 sẽ xin DHCP khi NAT được cắm |
| SSH | `systemctl enable --now ssh`; hiện còn đăng nhập mật khẩu (chuyển sang khoá khi host SSH tới được — sau T027) |
| Kernel | 6.11.2-amd64 |
| ICMP | ping `10.10.10.254` (fw01 WAN) **timeout là bình thường**: OPNsense chặn ICMP vào WAN. Kiểm L2 bằng ARP (`ip neigh` → `00:50:56:0a:01:02` REACHABLE) |
| SSH từ host | **chưa được**: host không có adapter VMnet2 và chưa có route `10.10.10.0/24 via 10.10.40.254`; cần rule fw01 `HOST_MGMT → 10.10.10.66:22` — ghi ở T027 (2)/(3), **không** đổi host/fw01 lúc này |
| lab-netcheck khi chưa SSH | `nat-state-readable:kali01/ethernet1` sẽ **FAIL (an toàn)** nếu kali01 chạy. Thay thế tạm: `.vmx` `ethernet1.startConnected=FALSE` + `vmrun list`. **Giới hạn**: chỉ thấy cấu hình tĩnh — không phát hiện NIC NAT được cắm lúc chạy từ GUI. `vmrun -gu/-gp` (guest ops, cần open-vm-tools) đọc được `/sys/class/net/eth1/carrier` nhưng phải đưa mật khẩu guest lên dòng lệnh → không dùng trong script |

## 4. dc01 (T024, 2026-11-25) — ghi chú khi dựng

Runbook: `docs/01-ky-thuat/runbooks/T024-dc01.md`. Ảnh chụp `docs/01-ky-thuat/snapshots/dc01.md`.

| Mục | Giá trị / ghi chú |
|---|---|
| OS | Windows Server 2022 Standard Evaluation (Desktop Experience), build 20348.587, ISO `SERVER_EVAL_x64FRE_en-us.iso` |
| Wizard VMware | Custom, *install OS later* (không Easy Install), guestOS `windows2019srvnext-64` (= Server 2022), UEFI; Secure Boot **không** được tick trong wizard → Claude bật bằng `.vmx` (`uefi.secureBoot.enabled`) trước khi cài. Wizard bỏ luôn USB controller → chuột/bàn phím PS/2, không ảnh hưởng |
| GUI giữ khoá `.vmx.lck` | sửa `.vmx` khi `vmware.exe` còn giữ khoá vẫn được giữ lại (đã kiểm lại sau cài); vẫn phải đóng/mở lại tab để GUI nạp |
| Đồng hồ | **không** `rtc.diffFromUTC` (Windows coi RTC là giờ địa phương); múi giờ Windows **phải = host** (`SE Asia Standard Time`) — mặc định en-us là Pacific → UTC lệch 15 h. `w32time` Stop + Disabled (không có NTP; tránh tự chỉnh sai) — bật lại và trỏ fw01 ở T037 |
| **Bài học: Evaluation chỉ có 10 ngày grace** | ISO Evaluation **không** có ngay 180 ngày: chưa kích hoạt online thì chỉ ~10 ngày, hết hạn → tắt máy mỗi giờ. Cách đã làm (ngoại lệ **một lần** với nguyên tắc "chỉ wazuh01 nằm trên NAT"): thêm **tạm** NIC NAT (VMnet8) → `slmgr /ato` → *Licensed*, còn 259199 phút (180 ngày từ 2026-11-25 → **~2027-05-24**), rearm count 6 → **gỡ NIC**. GUI để lại 6 dòng `ethernet1.*` không có `.present` (vô hại) → đã xoá trước snapshot. Bằng chứng `slmgr-activated.png` |
| Gia hạn | trước 2027-05-24: `slmgr /rearm` (cần reboot; còn 6 lần) hoặc lặp lại kích hoạt qua NAT tạm — task T107. Khi dựng lại dc01 từ ISO: kích hoạt **ngay sau khi cài** (cửa sổ NAT tạm, gỡ NIC xong mới snapshot) |
| VMware Tools / vmrun | `vmrun checkToolsState` báo `installed` (không phải `running`) và `getGuestIPAddress` báo "Tools not running" dù Tools chạy (`guestinfo.ip` = `10.10.30.10`, heartbeat trong `vmware.log`); guest ops có mật khẩu (`CopyFileFromHostToGuest`, `runProgramInGuest`) **vẫn chạy** — đừng dựa vào `checkToolsState` để chờ Tools |
| `runProgramInGuest` + PowerShell | PS 5.1 trên host không escape `"` khi truyền đối số cho exe native, và xuống dòng trong `-Command` tách lệnh → dùng **`-EncodedCommand`** (base64 UTF-16LE) cho lệnh chạy trong guest (`scripts/host/dc01-t024-d1.ps1`) |
| RDP | bật (NLA), tường lửa nhóm *Remote Desktop*; chưa kiểm từ host — chờ route `10.10.30.0/24` + rule fw01 (T027/T028) |
