# Snapshot notes: kali01

## 00-os-installed — 2026-11-25 11:32:02 UTC (T025)

Chụp lúc VM **tắt** (người dựng `poweroff` trong guest → `vmrun snapshot`): `kali01-Snapshot1.vmsn` 28 KB,
không có `.vmem` (không kèm RAM). Đĩa con `kali-linux-2024.4-vmware-amd64-000001*.vmdk`.

| Mục | Trạng thái |
|---|---|
| OS | Kali Rolling 2024.4 (ảnh VMware dựng sẵn amd64), kernel 6.11.2-amd64 |
| Phần cứng | 2 vCPU, 2048 MB, đĩa ảo ~80 GB sparse; NIC e1000, MAC tĩnh |
| `.vmx` | `rtc.diffFromUTC = "0"`, `tools.syncTime = "FALSE"`; `ethernet0` VMnet2 `startConnected=TRUE` (`00:50:56:0A:05:02`); `ethernet1` NAT `startConnected=FALSE` (`00:50:56:0A:05:08`); sound/bluetooth/hgfs tắt; không còn `annotation` chứa mật khẩu mặc định |
| Mạng | `eth0` `10.10.10.66/24` gw `10.10.10.254` (NM profile `lab-vmnet2`); `eth1` NM profile `lab-nat-noaddr` (ipv4/ipv6 disabled) — carrier DOWN khi NIC NAT ngắt; profile DHCP mặc định "Wired connection 1/2" đã xoá. **Thay đổi (2026-11-30, sau snapshot)**: thêm `ethernet2` VMnet4 (MAC `00:50:56:0A:05:04`) → `eth2`, NM `lab-vmnet4` `10.10.30.66/24` gw `10.10.30.254` metric 200, **autoconnect=no (chỉ bật ở profile ad qua lab-up)**; `/etc/sudoers.d/soc-lab-nmcli` (NOPASSWD chỉ `nmcli connection up|down lab-vmnet4`); mật khẩu user `kali` đã đổi khỏi mặc định; `lab-vmnet2` gắn `eth0`; "Wired connection 1" (tự sinh cho eth2) autoconnect=no; `/etc/sysctl.d/99-soc-no-forward.conf` (`ip_forward=0`). Chưa chụp snapshot mới |
| Kiểm trước khi chụp | ARP tới fw01 em0 (`00:50:56:0a:01:02`) REACHABLE; ping `10.10.10.254` timeout (OPNsense chặn ICMP vào WAN — bình thường); giờ UTC khớp host (kiểm bằng mắt, 11:27Z) |
| Tài khoản | user `kali`, mật khẩu mặc định **đã đổi** (chỉ trong trình quản lý mật khẩu); `ssh` enabled |
| Log Wazuh | miễn trừ (constitution III) — không agent |
| Chưa làm | SSH từ host (chờ route + rule fw01 ở T027), khoá SSH thay mật khẩu, chrony tới gateway vùng (T037), đo lệch giờ ≤ 2 s bằng script, `apt update` |
| Bằng chứng | `evidence/T025/20261125-1117/vmx-prep.txt` |

Khôi phục: `vmrun revertToSnapshot <kali01.vmx> 00-os-installed`; NIC NAT ngắt mặc định — mở bằng `lab-provision.ps1 -Open -Vm kali01`.

## 20-demo-ready — 2026-11-26 00:58 UTC — sẵn sàng demo (sau chế độ nhanh qua đêm)

Chụp lúc VM **tắt**, không kèm RAM; `vmrun stop soft` (tắt ~5 s). NIC NAT `ethernet1` ngắt (mặc định).

Trạng thái: **profile web** — `eth0` VMnet2 `10.10.10.66/24` (gw `10.10.10.254`); `tests/kali01/scenarios.sh` chạy
S1/S2/S4/S5/S6/S7/S8 (hydra, nmap, netexec/nxc, `net rpc`). Chuyển **profile AD** (S7/S8 từ Internal): đổi
`eth0`→VMnet4 `10.10.30.66/24`, SSH qua `-o HostKeyAlias=10.10.10.66` (xem `docs/01-ky-thuat/runbooks/morning.md`).

## 30-soar-connected — 2026-11-27 19:16 UTC — webhook HTTPS thật tới SOAR

Chụp lúc **cả lab tắt**, không kèm RAM (`.vmsn` ~29 KB, không `.vmem` mới). Tắt mềm theo thứ tự kali01 → web01 →
wazuh01 → fw01 (dc01 đã tắt sẵn), không hard stop. Không xoá snapshot nào.

Tắt bằng `ssh … sudo -S systemd-run --no-block systemctl poweroff` (tắt sau 6 s). **Profile web** (`eth0` VMnet2
`10.10.10.66/24`), `~/scenarios.sh` khớp `tests/kali01/scenarios.sh`. Mốc chung của lab: webhook HTTPS thật tới SOAR, CA
nhóm SOAR đã cài trên wazuh01, NIC NAT wazuh01 tự nối; **chưa sửa lỗi 500 phía SOAR**. NIC NAT kali01 ngắt (mặc định).
