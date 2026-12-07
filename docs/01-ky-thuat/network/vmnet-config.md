# Cấu hình mạng ảo VMware (VMnet) của lab

**Task**: T002 · **Nguồn sự thật**: `specs/001-soc-infra-lab/data-model.md` §1 · **Trạng thái**: ✅ ĐẠT (2026-11-24)
**Export cấu hình**: `configs/vmware/vmnet-export.reg` (registry hive nhị phân `regf` do Virtual Network Editor
→ Export… sinh ra; nhập lại bằng Virtual Network Editor → Import…; đã kiểm: không có MAC, tên user hay đường dẫn)

## Cấu hình mong muốn

| VMnet | Vùng | Kiểu | Subnet | Mask | Host virtual adapter | DHCP của VMware |
|---|---|---|---|---|---|---|
| VMnet2 | WAN-sim | Host-only | `10.10.10.0` | `255.255.255.0` | **không** | **tắt** |
| VMnet3 | DMZ | Host-only | `10.10.20.0` | `255.255.255.0` | **không** | **tắt** |
| VMnet4 | Internal | Host-only | `10.10.30.0` | `255.255.255.0` | **không** | **tắt** |
| VMnet5 | SOC/Mgmt | Host-only | `10.10.40.0` | `255.255.255.0` | **có** — host = `10.10.40.1` | **tắt** |
| VMnet8 | NAT egress | NAT (có sẵn) | `192.168.111.0` | `255.255.255.0` | có (mặc định) | bật (mặc định) — **giữ nguyên** |

Không đụng tới: VMnet0 (Bridged, không VM lab nào dùng), VMnet1 (host-only mặc định `192.168.75.0`, không VM lab
nào dùng), VMnet8 (chỉ dùng như SP3 đã ghi).

"Host-only + bỏ host virtual adapter" = mạng L2 cô lập hoàn toàn: host không có IP trên đó, nên lưu lượng giữa
các vùng bắt buộc đi qua `fw01` (research R-03).

## Bước thực hiện (tay, trong Virtual Network Editor)

1. Tắt mọi VM đang chạy. VMware Workstation → **Edit → Virtual Network Editor** → **Change Settings** (quyền admin).
2. Với **từng** VMnet2, VMnet3, VMnet4 (lần lượt):
   1. **Add Network…** → chọn VMnet tương ứng → **OK**.
   2. Chọn VMnet đó trong danh sách → **Host-only (connect VMs internally in a private network)**.
   3. **Bỏ tích** "Connect a host virtual adapter to this network".
   4. **Bỏ tích** "Use local DHCP service to distribute IP address to VMs".
   5. **Subnet IP** và **Subnet mask** theo bảng trên.
3. Với **VMnet5**: như bước 2, nhưng **giữ tích** "Connect a host virtual adapter to this network"
   (vẫn **bỏ tích** DHCP); Subnet `10.10.40.0` / `255.255.255.0`.
4. Không thay đổi VMnet0, VMnet1, VMnet8.
5. Bấm **Apply**, chờ VMware dựng lại mạng ảo, rồi **OK**.
6. Mở lại Virtual Network Editor → **Export…** → lưu file vào
   `configs/vmware/vmnet-export.txt` (trong repo); chụp ảnh danh sách mạng, lưu vào
   `evidence/T002-vmnet/<YYYYMMDD-HHMM>/vne-list.png`.
7. Báo lại để chạy kiểm tra tự động (registry `VMnetLib\VMnetConfig`, `vmnetdhcp.conf`, IP của host adapter,
   che MAC trong bản export trước khi lưu vào repo).

## Kết quả kiểm tra (2026-11-24, tự động, chỉ đọc)

Bằng chứng: `evidence/T002-vmnet/20261124-0502/` — `vne-list.png` (ảnh Virtual Network Editor sau khi áp dụng),
`registry.txt`, `vmnetdhcp-subnets.txt`, `vmnetnat.txt`, `host-adapters.txt`.

| Yêu cầu | Thực tế | Kết quả |
|---|---|---|
| VMnet2 `10.10.10.0/24`, không host adapter, DHCP tắt | registry `IPSubnetAddress=10.10.10.0`, mask `/24`, không có subkey `Adapter`; không có `subnet 10.10.10.0` trong `vmnetdhcp.conf`; không có adapter VMnet2 trên host; VNE: Custom, DHCP `-` | ✅ |
| VMnet3 `10.10.20.0/24`, không host adapter, DHCP tắt | như trên với `10.10.20.0` | ✅ |
| VMnet4 `10.10.30.0/24`, không host adapter, DHCP tắt | như trên với `10.10.30.0` | ✅ |
| VMnet5 `10.10.40.0/24`, có host adapter `10.10.40.1`, DHCP tắt | registry `IPSubnetAddress=10.10.40.0`, subkey `Adapter{UseAdapter=1}`; không có `subnet 10.10.40.0` trong `vmnetdhcp.conf`; host adapter `VMware Network Adapter VMnet5` = `10.10.40.1` (Up); VNE: Host-only, Connected, DHCP `-` | ✅ |
| VMnet8 vẫn NAT `192.168.111.0` | registry `192.168.111.0`; `vmnetnat.conf` `device = vmnet8`, `ip = 192.168.111.2/24`; adapter host `192.168.111.1`; VNE: NAT | ✅ |
| Không còn VMnet6 | key `vmnet6` không có subnet (giống các VMnet chưa dùng); không có trong VNE | ✅ |
| Không VMnet nào khác thay đổi | VMnet0 Bridged, VMnet1 Host-only `192.168.75.0` như trước | ✅ |

Ghi chú:
- Virtual Network Editor hiển thị VMnet2–4 là **Custom** (host-only không có host adapter) — đúng ý đồ thiết kế.
- Host vẫn có adapter VMnet1 (`192.168.75.1`) và VMnet8 (`192.168.111.1`) của cài đặt mặc định; VM lab không
  được gắn vào VMnet1 (sẽ kiểm trong `lab-netcheck.ps1`, T043).

## MAC tĩnh của các VM (quy ước `00:50:56:0A:<VM>:<VMnet>`, đặt bằng `scripts/host/vmx-nic-map.ps1 -SetStaticMac`)

Byte `<VM>`: fw01=`01`, wazuh01=`02`, web01=`03`, dc01=`04`, kali01=`05`; byte cuối = số VMnet. Dải MAC tĩnh của VMware
(`00:50:56:00:00:00`–`00:50:56:3F:FF:FF`). Lab cô lập — MAC không phải bí mật; bằng chứng thô vẫn che MAC tự sinh theo quy ước.

| VM | .vmx | VMnet | MAC | NIC guest | Vai trò | IP | Xác minh |
|---|---|---|---|---|---|---|---|
| fw01 | ethernet0 | VMnet2 | `00:50:56:0A:01:02` | `em0` | WAN | `10.10.10.254/24` | console `ifconfig` (`ifconfig-em-mac.png`) + GUI Overview |
| fw01 | ethernet1 | VMnet3 | `00:50:56:0A:01:03` | `em1` | OPT1 = DMZ | `10.10.20.254/24` | console `ifconfig` (`ifconfig-em-mac.png`) + GUI Overview |
| fw01 | ethernet2 | VMnet4 | `00:50:56:0A:01:04` | `em2` | OPT2 = INT | `10.10.30.254/24` | console `ifconfig` (`ifconfig-em-mac.png`) + GUI Overview |
| fw01 | ethernet3 | VMnet5 | `00:50:56:0A:01:05` | `em3` | LAN (SOC) | `10.10.40.254/24` | console `ifconfig` + **ARP từ host** `10.10.40.254 → 00-50-56-0a-01-05` |

wazuh01 vẫn dùng MAC tự sinh (T003, chưa đổi — đổi sẽ đổi tên/khớp netplan; không cần).
Bằng chứng: `evidence/T022/20261124-1249/vmx-nic-map.txt`, `evidence/T022/20261124-1650/host-checks.txt`.

## Route trên host tới các vùng sau `fw01` (T027, 2026-11-25)

Host chỉ có adapter VMnet5 (`10.10.40.1`); tới WAN-sim/DMZ/Internal đi qua `fw01` (`10.10.40.254`). Route **gắn vào
adapter VMnet5** (`route -p add` không chỉ IF từng làm route bị áp cả lên Wi-Fi — đã dọn). PowerShell **admin**:

```powershell
$if = (Get-NetAdapter -Name 'VMware Network Adapter VMnet5').ifIndex
foreach ($n in '10.10.10.0/24','10.10.20.0/24','10.10.30.0/24') {
  New-NetRoute -DestinationPrefix $n -InterfaceIndex $if -NextHop 10.10.40.254 -PolicyStore PersistentStore }
```

| Đích | Next hop | Adapter | Store | Rule fw01 cho phép |
|---|---|---|---|---|
| `10.10.10.0/24` (WAN-sim) | `10.10.40.254` | VMnet5 | Persistent | P10k: chỉ `kali01` TCP 22 |
| `10.10.20.0/24` (DMZ) | `10.10.40.254` | VMnet5 | Persistent | P10: TCP 22, 3389, 5985 |
| `10.10.30.0/24` (Internal) | `10.10.40.254` | VMnet5 | Persistent | P10: TCP 22, 3389, 5985 |

Kiểm: `Get-NetRoute -PolicyStore PersistentStore -DestinationPrefix '10.10.*'` — 3 dòng, đều VMnet5
(`evidence/P3-fw01/20261125-1542/step6-checks.txt`). Mọi thứ khác từ host qua fw01 bị P13 chặn + log.

## NIC NAT (VMnet8) — mặc định ngắt, ngoại lệ wazuh01 (2026-11-27)

Mặc định mọi VM lab có NIC NAT (`ethernet1`) đặt `startConnected = "FALSE"`: chỉ nối trong cửa sổ provisioning có ghi
log hoặc qua `lab-up.ps1`/`lab-provision.ps1`.

| VM | `ethernet1.startConnected` | Ghi chú |
|---|---|---|
| wazuh01 | **`TRUE`** (từ 2026-11-27) | **Ngoại lệ có chủ đích cho chế độ ổn định** (trước đây `FALSE`): giữ wazuh01 online trên tailnet cho nhóm SOAR. Bộ lọc egress T013–T016 không đổi; `egress-check.sh` PASS sau boot — xem `docs/01-ky-thuat/snapshots/wazuh01.md` |
| web01, kali01 | `FALSE` | mặc định (chỉ cửa sổ provisioning) |
| fw01, dc01 | — | không có NIC NAT |

## kali01 dual-homed, `ip_forward=0` (2026-11-30)

| VM | .vmx | VMnet | MAC | NIC guest | NM connection | IP |
|---|---|---|---|---|---|---|
| kali01 | ethernet0 | VMnet2 | `00:50:56:0A:05:02` | `eth0` | `lab-vmnet2` | `10.10.10.66/24` gw `10.10.10.254` (metric 100, default route) |
| kali01 | ethernet1 | VMnet8 (NAT) | `00:50:56:0A:05:08` | `eth1` | `lab-nat-noaddr` | — (chỉ cửa sổ provisioning, `startConnected=FALSE`) |
| kali01 | ethernet2 | VMnet4 | `00:50:56:0A:05:04` | `eth2` | `lab-vmnet4` | `10.10.30.66/24` gw `10.10.30.254` (metric 200) — **chỉ bật ở profile `ad`** |

- **Trước**: `ethernet0` đổi VMnet2 ↔ VMnet4 theo profile, kèm đổi IP `lab-vmnet2` bằng tay. **Nay**: cả hai card luôn
  nối ở tầng VMware (`lab-up.ps1` chỉ kiểm `.vmx`: `ethernet0`=VMnet2, `ethernet2`=VMnet4), nhưng trong guest **eth2 chỉ bật ở
  profile `ad`**: `lab-vmnet4` autoconnect=no (down sau boot); `lab-up.ps1` bước 8 chạy `nmcli connection up lab-vmnet4`
  khi `-ProfileName ad`, `down` ở profile khác (idempotent; sudoers `/etc/sudoers.d/soc-lab-nmcli` chỉ cho 2 lệnh đó).
- **Lý do**: tránh phải chuyển đổi (hai nơi phải khớp: `.vmx` và IP trong guest; lệch → kali mất mạng, lab-netcheck FAIL).
- **Bắt buộc**: kali **không được định tuyến** giữa 2 vùng → `/etc/sysctl.d/99-soc-no-forward.conf`:
  `net.ipv4.ip_forward = 0`, `net.ipv6.conf.all.forwarding = 0`, `net.ipv6.conf.default.forwarding = 0`.
  Kiểm: `cat /proc/sys/net/ipv4/ip_forward` → `0` (đã kiểm sau reboot 2026-11-30). Bảo đảm "lưu lượng giữa các vùng
  bắt buộc qua fw01" vẫn giữ cho mọi máy khác; riêng kali (máy tấn công) nay chạm trực tiếp cả WAN-sim lẫn Internal,
  nên **khi eth2 bật** (profile `ad`) gói kali → `10.10.30.0/24` không đi qua fw01. Ở profile `web` eth2 down → route
  `10.10.30.10 via 10.10.10.254 dev eth0` → S6 tới dc01 đi qua fw01 và sinh 100202 như cũ (đo lại 2026-11-30).
