# Phụ lục F — Trạng thái Snapshot Hệ thống

> Tài liệu này gộp nội dung từ 5 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/phu-luc/snapshot-he-thong.md -->

# Snapshot notes: dc01

## 00-os-installed — 2026-11-25 12:58:26 UTC (T024)

Chụp lúc VM **tắt** (`vmrun stop soft` → `vmrun snapshot`): `dc01-Snapshot1.vmsn` 288 KB (gồm NVRAM UEFI),
không có `.vmem` (không kèm RAM). Đĩa con `dc01-000001.vmdk`.

| Mục | Trạng thái |
|---|---|
| OS | Windows Server 2022 Standard **Evaluation** (Desktop Experience), build **20348.587**; hostname `dc01` |
| Phần cứng | 2 vCPU, 3072 MB, NVMe 50 GB thin (~10 GB thực); UEFI + Secure Boot; NIC e1000e |
| `.vmx` | chỉ `ethernet0` VMnet4, MAC tĩnh `00:50:56:0A:04:04`; **không** có NIC NAT (dòng `ethernet1.*` sót lại sau kích hoạt đã xoá); **không** `rtc.diffFromUTC` (Windows giữ RTC giờ địa phương); `tools.syncTime=FALSE`; sound/bluetooth/hgfs tắt; CD/DVD `startConnected=FALSE` |
| Mạng | `Ethernet0` `10.10.30.10/24`, gw `10.10.30.254`, DNS `10.10.30.10`, `127.0.0.1` (tự trỏ — sẽ là DNS AD) |
| Tài khoản | **đã đặt mật khẩu Administrator** (giá trị chỉ trong trình quản lý mật khẩu, mục `WIN_ADMIN_PASSWORD` — không ghi ở đâu khác) |
| Giấy phép | **Licensed** (kích hoạt online một lần qua NIC NAT tạm — ngoại lệ, xem `docs/phu-luc/phien-ban-va-tien-do.md` §4); Evaluation **180 ngày từ 2026-11-25 → hết hạn khoảng 2027-05-24**; rearm count còn **6** (`slmgr /dlv`) |
| Thời gian | múi giờ `SE Asia Standard Time` (= host; RTC do VMware cấp theo giờ địa phương host); giờ đặt tay; **w32time Stop + Disabled** (không có NTP); NTP/chrony tới fw01 ở **T037**. Lệch đo lúc D1: **+0.70 s ± 0.75 s** (≤ 2 s) |
| Dịch vụ | VMware Tools Running; RDP 3389 nghe (NLA bật, chưa kiểm từ host — chờ route + rule fw01 ở T027/T028); Server Manager không tự mở |
| Chưa làm | AD DS/DNS, Sysmon, agent Wazuh, WinRM, Windows Update (không chạy — không có mạng) | *(Thay đổi 2026-11-26: Sysmon sau đó **bỏ**; AD + agent làm ở `20-demo-ready`)*
| Nghiệm thu | `vmrun CopyFileFromHostToGuest` + SHA-256 host = guest (`CD16B564…24DE679`) — `scripts/host/dc01-t024-d1.ps1` |
| Bằng chứng | `evidence/T024/20261125-1144/` (`vmx-prep.txt`, `setup-edition.png`, `setup-disk.png`, `dc01-nic-mac.png`, `hostname-nic.png`, `ipconfig-all.png`, `timezone-utc.png`, `vmware-tools.png`, `os-facts.png`, `slmgr-activated.png`, `rdp-listen.png`), `evidence/T024/20261125-1243/vmx-final.txt`, `evidence/T024/20261125-1257/copy-test.{txt,png}`, `evidence/T024/20261125-1258/vmx-final.txt` (sau khi xoá `ethernet1.*`). Lần chạy D1 lỗi (script, không phải VM): `evidence/T024/20261125-1250/copy-test.txt` |

Khôi phục: `vmrun revertToSnapshot <dc01.vmx> 00-os-installed`. Nếu revert sau 2027-05-24 → VM hết hạn Evaluation
(tắt máy mỗi giờ) — rearm/kích hoạt lại theo `docs/phu-luc/phien-ban-va-tien-do.md` §4.

## 20-demo-ready — 2026-11-26 00:58 UTC — sẵn sàng demo (sau chế độ nhanh qua đêm)

Chụp lúc VM **tắt**, không kèm RAM. dc01 đã tắt từ cuối chế độ nhanh (không bật trong profile web); snapshot này
chụp trạng thái **đã promote AD** (khác `00-os-installed`/`pre-ad` là trước khi promote).

| Mục | Trạng thái |
|---|---|
| AD | DC rừng `corp.internal` (T070–T075); DNS AD; auditpol bật 4625/4720/4728/4732 |
| Agent | Wazuh 4.14.11 → `10.10.40.10`, kênh Security (eventchannel) |
| Kịch bản | S7 (spray SMB → 100301), S8 (`net rpc` thêm Domain Admins → 100304/100305) đạt 3/3; ~~**còn user test `soc_bd*`** trong **Domain Admins** từ các lần chạy S8 — dọn nếu cần demo sạch~~ **Đã dọn 2026-12-01 13:16Z (sau snapshot)**: 4 user `soc_bd*` gỡ khỏi Domain Admins + disable, giữ object; khôi phục xem `tasks.md` T075 |
| Giấy phép / giờ | Evaluation 180 ngày, hết hạn ~2027-05-24 (rearm trước — T107); giờ nhanh ~+5 s so host (V-02 deferred) |

dc01 không có NIC NAT. Revert về `pre-ad` nếu cần dựng lại AD từ đầu.

## 30-soar-connected — 2026-11-27 19:16 UTC — webhook HTTPS thật tới SOAR

Chụp lúc VM **tắt** (dc01 tắt từ trước, không bật trong đợt này), không kèm RAM. Không xoá snapshot nào. Cấu hình
dc01 **không đổi** so với `20-demo-ready` (còn user test `soc_bd*` trong Domain Admins — *trạng thái trong snapshot*; trên VM đang chạy đã dọn 2026-12-01, xem dòng Kịch bản). Mốc chung của lab: webhook HTTPS
thật tới SOAR, CA nhóm SOAR đã cài trên wazuh01, NIC NAT wazuh01 tự nối; **chưa sửa lỗi 500 phía SOAR**. Alert S7/S8
**chưa** được thử với webhook thật. Giấy phép Evaluation: rearm trước ~2027-05-24 (T107).

## 20-baseline — 2026-12-07 UTC — sau retest S7/S8 với SOAR thật (T076/T077)

> **LIVE snapshot (KÈM RAM `.vmem`)** — **khác** quy ước các snapshot dc01 khác (đều chụp lúc VM **tắt**, không RAM).
> Lý do: profile `ad` **đang chạy** và Quang (SOAR) đang theo dõi log S7/S8; **không dừng dc01** để tránh ngắt agent 002
> giữa lúc đối chiếu. Nếu cần snapshot "sạch" theo quy ước, chụp lại lúc VM tắt sau khi Quang xác nhận + dọn artefact.

| Mục | Trạng thái |
|---|---|
| AD | DC `corp.internal`; auditpol 4625/4720/4728/4732 bật (như `20-demo-ready`) |
| Agent | Wazuh id 002 **Active** (xác nhận connected lại 2026-12-07, agent_control -l) |
| Kịch bản retest 2026-12-07 | **V-22/S7** → 100301 (lv10, SMB brute force) và **V-23/S8** → 100305 (tạo user) + 100304 (lv12, Domain Admins) — **cả ba đã giao SOAR THẬT HTTP 202 `durable:true`** (`evidence/S7/20261207-1131/`, `evidence/S8/20261207-1133/`); ⏳ chờ Quang đối chiếu PROCESSED/ingress_id |
| **ARTEFACT TEST** | user `soc_bd063301` (từ V-23 lúc 11:33Z). ~~đang enabled + trong Domain Admins, giữ chờ Quang~~ **ĐÃ DỌN trên VM đang chạy 2026-12-07 12:55Z** (sau khi Quang xác nhận PROCESSED 3/3): `Remove-ADGroupMember "Domain Admins" -Members soc_bd063301` + `Disable-ADAccount` → kiểm: Domain Admins còn `Administrator, it_admin` (không còn soc_bd063301), `soc_bd063301 Enabled=False`. **Lưu ý**: *snapshot `20-baseline` là point-in-time nên VẪN chứa artefact* (lúc chụp 11:4xZ chưa dọn) — chỉ **VM đang chạy** đã sạch; revert về 20-baseline sẽ thấy lại soc_bd063301 trong Domain Admins. |
| Giấy phép | Evaluation, rearm trước ~2027-05-24 (T107) |

Khôi phục: `vmrun revertToSnapshot <dc01.vmx> 20-baseline` (khôi phục cả RAM — VM trở lại trạng thái đang chạy lúc chụp).


---

<!-- Nguồn gốc: docs/phu-luc/snapshot-he-thong.md -->

# Snapshot notes: fw01

## 00-os-installed — 2026-11-24 17:21:32 UTC (T022)

Chụp lúc VM **tắt** (không kèm RAM): `fw01-Snapshot1.vmsn` 28 KB, không có `.vmem`; snapshot duy nhất, là trạng thái hiện tại
(`fw01.vmsd`: `snapshot.current = 1`). Tạo qua GUI VMware sau lần kiểm từ host (17:08Z); VM tắt từ đó tới nay.

| Mục | Trạng thái |
|---|---|
| OS | OPNsense **26.7** (amd64), FreeBSD **15.1-RELEASE-p1** (`docs/phu-luc/phien-ban-va-tien-do.md`) |
| Phần cứng | 1 vCPU, 2048 MB, 20 GB; 4 NIC **e1000**, MAC tĩnh `00:50:56:0A:01:<VMnet>`; **không** NIC NAT/bridged; CD đã ngắt, không connect at power on |
| `.vmx` | `rtc.diffFromUTC = "0"` (FreeBSD coi RTC là UTC); `guestOS = "freebsd-64"` (*FreeBSD 64-bit* chung) — **giữ nguyên, vô hại**: kiểu guest chỉ quyết định giá trị mặc định lúc tạo VM và gợi ý VMware Tools; mọi thông số quan trọng (e1000, MAC tĩnh, RTC, NIC, đĩa) đã đặt tường minh trong `.vmx`; OPNsense không dùng VMware Tools của gói open-vm-tools theo kiểu guest |
| Interface | WAN `em0` (VMnet2) `10.10.10.254/24`; OPT1=DMZ `em1` (VMnet3) `10.10.20.254/24`; OPT2=INT `em2` (VMnet4) `10.10.30.254/24`; LAN `em3` (VMnet5) `10.10.40.254/24`. Không gateway, không DHCP server, không IPv6 tĩnh (chỉ link-local) |
| WAN | **Block private networks / Block bogon networks: VẪN BẬT** trong snapshot này (`blockpriv=1`, `blockbogons=1` — đọc từ backup `config.xml` 2026-11-25, `evidence/P3-fw01/20261125-1435/backup.txt`). Ghi chú T022 cũ ("TẮT") **sai**: ảnh `wan-block-private-off.png` chụp lúc ô đã bỏ tick nhưng thay đổi **không được lưu** (nhiều khả năng chưa Save/Apply — nguyên nhân chưa kiểm). Sửa ở T027 bước 3. Hệ quả nếu revert về snapshot này: mọi gói từ WAN-sim (RFC1918) bị chặn trước rule |
| Dịch vụ mặc định | Dnsmasq DNS/DHCP, Unbound, NTP, syslog-ng đang chạy (dashboard) — DHCP trên LAN chưa kiểm/tắt (T027) |
| Tài khoản | mật khẩu `root` đã đổi (giá trị chỉ trong `.env` `OPNSENSE_ROOT_PASSWORD` / trình quản lý mật khẩu — **không** trong repo) |
| Kiểm từ host (2026-11-24 17:08Z) | ping 3/3; tcp/443 mở (HTTPS 200), tcp/80 mở (301 → HTTPS), tcp/22 đóng; lệch giờ (header `Date`, độ phân giải 1 s) −0.48…−1.15 s → thực tế ≤ ~0.7 s, đạt ≤ 2 s; ARP host: `10.10.40.254 → 00-50-56-0a-01-05` (LAN = em3); console `ifconfig`: em0..em3 = `00:50:56:0a:01:02..05` |
| Wizard | `config.xml` còn cờ `trigger_initial_wizard` → GUI hiện wizard ban đầu mỗi lần đăng nhập; bỏ qua bằng **Lobby** (không sửa tay `config.xml`) |
| Chưa làm | rule firewall, syslog, NTP/DNS cho các vùng, hostname (`OPNsense.internal` → `fw01`), mật khẩu console menu, SSH — **T027/T028** |
| Bằng chứng | `evidence/T022/20261124-1249/vmx-nic-map.txt`, `evidence/T022/20261124-1650/` (`assign-interfaces.png`, `dashboard.png`, `interfaces-overview.png`, `wan-block-private-off.png`, `ping-host-to-fw01.png`, `shell-checks.png`, `ifconfig-em-mac.png`, `host-checks.txt`) |

## Sau T027 bước 1–2 (2026-11-25, chưa có snapshot mới)

| Mục | Trạng thái |
|---|---|
| Danh tính | `fw01.lab.local`, timezone `Etc/UTC` |
| Web GUI | HTTPS 443 chỉ nghe `10.10.40.254` (+ loopback); redirect HTTP **tắt** (`curl http://` timeout); anti-lockout **còn bật** (tắt sau bước 6) |
| SSH | bật, chỉ LAN, root **chỉ khoá** `soc-lab_ed25519` (không khoá → `Permission denied (publickey)`); root shell là `csh` (lệnh nhiều dòng: `ssh … /bin/sh -s < script`) |
| **Host key fw01** | ED25519 `SHA256:5WICoWdYdBS7mnp8eXDzm2V4FhlfGHzLr12/Vg5Fy44` (đọc trên máy `/conf/sshd/ssh_host_ed25519_key.pub`, khớp known_hosts của host); RSA `SHA256:OHS+lsrM/9IxOthtSUjq34qMTOYty6Jbpzi8FoERoZU`, ECDSA `SHA256:mgdjI1ynzZ072eBLnfQ/4BVIYQPTtVA20/BBlYQYUpY` |
| Console | menu có mật khẩu (`disableconsolemenu=1`) |
| **Giờ** | lệch **−2400.6 s** lúc 14:58Z do host Modern Standby 40 phút (VM dừng, guest không bắt kịp: không open-vm-tools, ntpd chỉ có pool Internet) → **resync từ UTC host** qua SSH (`date -u -f %s`, canh đầu giây) → **−0.006 s ± 0.065 s** (`evidence/P3-fw01/20261125-1458/timesync.txt`). Từ nay: không cho host ngủ khi lab chạy + resync sau mỗi lần host ngủ (R-22, T108) |
| Bằng chứng | `evidence/P3-fw01/20261125-1435/` (`backup.txt`, `general.png`, `administration-webgui.png`, `administration-ssh.png`), `evidence/P3-fw01/20261125-1454/step1-2-checks.txt`; backup `config-after-step2-20261125-145447.xml` (ngoài repo) |

## 01-policy — 2026-11-25 17:53:33 UTC (T027 + T028)

Chụp lúc VM **tắt** (`configctl system halt` qua SSH → `vmrun snapshot`): `fw01-Snapshot3.vmsn`, không `.vmem`.
Backup config cùng trạng thái (ngoài repo): `config-after-step11-20261125-175052.xml` (hash trong
`evidence/P3-fw01/20261125-1435/backup.txt`).

| Mục | Trạng thái |
|---|---|
| Danh tính / quản trị | `fw01.lab.local`, `Etc/UTC`; GUI HTTPS 443 + SSH (root chỉ khoá) **chỉ nghe SOC**; redirect HTTP tắt; anti-lockout **tắt**; console có mật khẩu |
| Interface | WAN em0 / DMZ em1 / INT em2 / SOC em3 (mô tả mới); WAN **không** block private/bogon; IPv6 tắt; không gateway |
| Dịch vụ | Dnsmasq/DHCP **tắt**; Source NAT **disabled**; Unbound chỉ DMZ + SOC (+lo), override `fw01/wazuh01/web01/dc01.lab.local`, không forward; ntpd `server 127.127.1.0` + orphan 12 trên DMZ/INT/SOC; syslog remote TCP 514 BSD → `10.10.40.10` |
| Rule | P01–P15 + P10k đúng data-model §4.1 — bảng UUID ↔ Pxx ↔ pf # ở `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`; alias `configs/opnsense/aliases.md` (16) |
| Bằng chứng | `evidence/P3-fw01/` (`20261125-1435` ảnh GUI + backup.txt, `…1454` → `…1752` kiểm từng bước, `20261125-1752/pf-rules.txt`) |
| Lưu ý khi revert về snapshot này | ntpd cần ~5 phút sau boot mới phục vụ giờ hợp lệ; **resync giờ fw01 từ host** nếu host đã ngủ (R-22/T108); `trigger_initial_wizard` vẫn còn (bỏ qua bằng Lobby) |

Khôi phục: snapshot này chưa có rule — mặc định OPNsense cho LAN ra mọi nơi, các OPT không có rule (chặn). Không chạy
kịch bản tấn công từ snapshot này.

## 20-demo-ready — 2026-11-26 00:58 UTC — sẵn sàng demo (sau chế độ nhanh qua đêm)

Chụp lúc VM **tắt**, không kèm RAM (`.vmem`). Tắt mềm bằng SSH `root@10.10.40.254 /sbin/shutdown -p +0` vì
`vmrun stop soft` báo **"VMware Tools are not running"** (OPNsense không chạy open-vm-tools nên không nhận tín hiệu ACPI
mềm) — vẫn là tắt máy sạch, **không** hard stop. Cấu hình fw01 **không đổi** so với `01-policy` (chỉ dùng để chạy S5/S6
qua filterlog trong chế độ nhanh). fw01 không có NIC NAT. Thứ tự tắt lab: kali01 → web01 → wazuh01 → **fw01 (cuối)**.

Lưu ý khi revert: như `01-policy` — ntpd cần ~5 phút sau boot; **resync giờ từ host** nếu host đã ngủ (R-22/T108).

## 30-soar-connected — 2026-11-27 19:16 UTC — webhook HTTPS thật tới SOAR

Chụp lúc **cả lab tắt**, không kèm RAM (`.vmsn` ~29 KB, không `.vmem` mới). Tắt mềm theo thứ tự kali01 → web01 →
wazuh01 → fw01 (dc01 đã tắt sẵn), không hard stop. Không xoá snapshot nào.

Tắt bằng SSH `root@10.10.40.254 /sbin/shutdown -p +0` (tắt sau 12 s). Cấu hình fw01 **không đổi** so với
`20-demo-ready`/`01-policy`. Chụp cùng đợt để cả lab có một mốc chung: webhook HTTPS thật tới SOAR, CA nhóm SOAR đã cài
trên wazuh01, NIC NAT wazuh01 tự nối; **chưa sửa lỗi 500 phía SOAR**. Lưu ý khi revert như `01-policy` (ntpd, resync giờ).


---

<!-- Nguồn gốc: docs/phu-luc/snapshot-he-thong.md -->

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
`eth0`→VMnet4 `10.10.30.66/24`, SSH qua `-o HostKeyAlias=10.10.10.66` (xem `docs/06-van-hanh/huong-dan-van-hanh.md`).

## 30-soar-connected — 2026-11-27 19:16 UTC — webhook HTTPS thật tới SOAR

Chụp lúc **cả lab tắt**, không kèm RAM (`.vmsn` ~29 KB, không `.vmem` mới). Tắt mềm theo thứ tự kali01 → web01 →
wazuh01 → fw01 (dc01 đã tắt sẵn), không hard stop. Không xoá snapshot nào.

Tắt bằng `ssh … sudo -S systemd-run --no-block systemctl poweroff` (tắt sau 6 s). **Profile web** (`eth0` VMnet2
`10.10.10.66/24`), `~/scenarios.sh` khớp `tests/kali01/scenarios.sh`. Mốc chung của lab: webhook HTTPS thật tới SOAR, CA
nhóm SOAR đã cài trên wazuh01, NIC NAT wazuh01 tự nối; **chưa sửa lỗi 500 phía SOAR**. NIC NAT kali01 ngắt (mặc định).


---

<!-- Nguồn gốc: docs/phu-luc/snapshot-he-thong.md -->

# Snapshot notes: wazuh01

## 00-os-installed — 2026-11-24 09:14–09:22 UTC (T003)

Chụp lúc VM đang chạy (kèm RAM), bằng `vmrun -T ws snapshot <vmx> 00-os-installed`.

| Mục | Trạng thái |
|---|---|
| OS | Ubuntu Server 22.04 LTS, hostname `wazuh01`, TZ `Etc/UTC` |
| Phần cứng | 2 vCPU, 4096 MB, 60 GB; NIC e1000 |
| `.vmx` | `ethernet0` → VMnet5 (custom); `ethernet1` → NAT (VMnet8), `startConnected = "FALSE"`; `rtc.diffFromUTC = "0"` (docs/phu-luc/phien-ban-va-tien-do.md §1) |
| Tài khoản | `nguyen` (sudo cần mật khẩu), đăng nhập SSH bằng khoá `soc-lab_ed25519` |
| NIC | `ens32` = NIC1 VMnet5 `10.10.40.10/24`; `ens33` = NIC2 NAT `192.168.111.10/24` tĩnh, `dhcp4: false` |
| Netplan | chỉ `/etc/netplan/50-lab.yaml` (render từ `configs/wazuh01-os/netplan/50-lab.yaml.tmpl`, `--check` PASS); `50-cloud-init.yaml` cũ ở `/var/backups/soc-lab/netplan/`; cloud-init tắt cấu hình mạng (`99-soc-lab-disable-network-config.cfg`) |
| Route | NIC1: 3 route lab `10.10.{10,20,30}.0/24 via 10.10.40.254`, không default. NIC2 kết nối → đúng 1 `default via 192.168.111.2 dev ens33`; ngắt → không default |
| `/opt/soc-lab` | cài bằng `bootstrap-opt.sh`, `root:root`, không file nào ghi được bởi nhóm/người khác; `.env.wazuh01` 600 |
| sudoers | `/etc/sudoers.d/soc-lab` (440): NOPASSWD cho `nguyen` chỉ với `egress-check.sh` (chưa có — T014) và `render-netplan.sh --check|--apply` |
| Đồng hồ | khớp UTC host (lệch 0 s); chưa có NTP (`fw01` chưa dựng) |
| Trạng thái lúc chụp | NIC2 **ngắt**; chưa có ufw/Tailscale/Wazuh; chưa có egress hardening |
| Bằng chứng | `evidence/T003/20261124-0907/` (`ip-route-nic2-toggle.txt`, `netplan-check.txt`, `no-dhcp-ens33.txt`, `opt-perms.txt`, `after-rtc-reboot.txt`) |

Lưu ý khi khôi phục: snapshot này **chưa có biện pháp bù egress** — không chạy `lab-up.ps1` (không kết nối
`ethernet1`) từ snapshot này cho tới khi qua Phase 1 (snapshot `05-egress-hardened`, T018).

## 05-egress-hardened — 2026-11-25 19:27:30 UTC (T018)

Chụp lúc VM **tắt** (`vmrun stop soft` → snapshot), `wazuh01-Snapshot3.vmsn` 29 KB, không `.vmem`. Sau đó **xoá
`03-tailscale-joined`** (19:27:31–:34Z, chỉ chạy sau khi `listSnapshots` đã có 05). Còn lại: `00-os-installed` (có RAM,
`wazuh01-Snapshot1.vmem` 4 GB, từ T003) và `05-egress-hardened`. Rollback trạng thái giữa T005 và T013 không còn.

| Mục | Trạng thái |
|---|---|
| Egress (T013–T016) | `harden-egress.sh --apply` (Q4-A, không [M1]); `user.rules` = allow-list NIC mgmt (9 in / 2 out); `10-soc-nopass.conf` (SSH chỉ khoá); `/opt/soc-lab` root:root, `.env.wazuh01` 600 |
| **Kết quả T015** (nghiệm thu T018) | `egress-check --require-online 120` **PASS 21/21**, C17 online sau 25 s — `evidence/P1-egress-check/20261125-1902/pass.txt` |
| Kiểm âm T016 | (a) C01 (b) C11 (c) C12 (d) C09 FAIL đúng mục, khôi phục PASS — `negative.txt` |
| Cửa sổ T014 | mở: apt 5 Get/Hit; đóng: 0 Get/Hit, 10 lỗi tải — `apt-window.txt` |
| NIC NAT | **ngắt** (`ethernet1.startConnected = FALSE`); `lab-up.ps1` nối khi chạy profile |
| Wazuh | **chưa cài** (T031–T033 chạy từ snapshot này) |
| Tailscale | 1.104.7 hold, `tag:wazuh`, netfilter off, logtail tắt; khi NIC ngắt sau boot: NoState hoặc Running/offline (C16 chấp nhận cả hai) |

> **Thay đổi (2026-11-27)**: trạng thái hiện hành khác snapshot này — `ethernet1.startConnected = "TRUE"` (NIC NAT tự nối khi bật, xem mục *Ngoại lệ có chủ đích* cuối file). Revert về snapshot sẽ quay lại `FALSE`.

**Phát hiện khi tắt**: `vmrun stop soft` → VMware Tools báo "Initiating halt" (19:07:23Z) nhưng guest **không tự cắt
nguồn** suốt 20 phút (sshd đã dừng); vmrun tự chuyển **hard powerOff** lúc 19:27:29Z (`vmware.log`:
`VMAutomation_InitiatePowerOff. Trying hard powerOff`). Snapshot chụp ngay sau đó. Từ nay tắt wazuh01 bằng
`ssh … sudo systemctl poweroff` (hoặc chờ ≤ 2 phút rồi `vmrun stop hard`), không chờ `stop soft`. Kiểm ở lần boot tới:
`journalctl -b -1 -n 30` (dừng ở đâu) và fsck sạch.

## Nhật ký cửa sổ provisioning (NIC NAT `ethernet1`)

Ghi tự động bởi `scripts/host/wazuh01-tailscale-window.ps1` (Add-SnapshotNote) — giờ UTC, chính xác tới giây
trong `evidence/T005/20261124-1008/window.txt`.

- 2026-11-24 10:08 UTC — MỞ cửa sổ provisioning (ethernet1 kết nối) — T005 cài/join Tailscale
- 2026-11-24 10:09 UTC — ĐÓNG cửa sổ provisioning (ethernet1 ngắt; carrier=0 qua SSH) — T005 join exit=0

- 2026-11-25 ≤18:56:34 UTC — NỐI ethernet1 (chủ dự án, `vmrun connectNamedDevice`) — T015/T014, **bộ lọc egress đã áp** (T013/T014)
- 2026-11-25 ≤19:02:17 UTC — NGẮT ethernet1 (`vmrun disconnectNamedDevice`; carrier=0 lúc 19:02:17Z) — trước kiểm âm T016

| Cửa sổ | Mở (UTC) | Đóng (UTC) | Thời lượng | Việc | Egress filter | Kiểm đóng |
|---|---|---|---|---|---|---|
| W1 | 2026-11-24 10:08:47 | 2026-11-24 10:09:42 | **55 s** | T005: thêm repo apt Tailscale, cài 1.104.7 (hold), `tailscale up` tag:wazuh | **không có** (ufw/`harden-egress.sh` chưa có — T014); DNS tạm qua gateway VMnet8, tự revert | carrier `ens33`=0 qua SSH trên NIC1; không default route |
| W2a | 2026-11-25 ~18:57 | ~18:58 | ~1 phút | T014 nghiệm thu lần 1 (tiêu chí apt sai → chạy lại); giờ chính xác trong `/var/log/soc-lab/egress-window.log` trên wazuh01 | **có** (`harden-egress.sh` + ufw, T013/T014) | egress-check sau đóng PASS (`evidence/P1-egress-check/20261125-1902/online.log`) |
| W2 | 2026-11-25 19:00:42 | 2026-11-25 19:00:47 | **5 s** | T014 nghiệm thu: `apt-get update` (5 Get/Hit) | **có** | apt sau đóng: 0 Get/Hit, 10 lỗi tải; egress-check PASS (`apt-window.txt`) |
| W3 | 2026-11-25 19:02:23 | 2026-11-25 19:02:24 | 1 s | T016 (d) kiểm âm — **NIC NAT đang ngắt** (không có đường ra) | **có** | egress-check PASS sau `--close` (`negative.txt`) |

## 03-tailscale-joined — 2026-11-24 10:13–10:14 UTC (T005)

Chụp lúc VM **tắt** (`vmrun stop soft` → `snapshot` → `start`), không kèm RAM; `ethernet1.startConnected = "FALSE"`.

| Mục | Trạng thái (thay đổi so với `00-os-installed`) |
|---|---|
| Tailscale | 1.104.7 từ `pkgs.tailscale.com` (jammy), `apt-mark hold`; `tailscaled` enabled |
| Tailnet | `<WAZUH_TAILNET_FQDN>`, `tag:wazuh`, key expiry disabled (thiết bị tag); prefs: `AdvertiseRoutes: null`, `RouteAll: false`, `RunSSH: false`, `ExitNodeID: ""`, `CorpDNS: true`, `OperatorUser: null` |
| Kernel | `net.ipv4.ip_forward = 0`, `net.ipv6.conf.all.forwarding = 0` |
| Auth key | single-use `kaQ1RNnmCD11CNTRL` đã tiêu thụ lúc join (API: `invalid: true`, `revoked: 2026-11-24T10:09:28Z`); không còn trong history/ps/env/`/etc`/journal/`/var/log` |
| `/opt/soc-lab` | cài lại bằng `bootstrap-opt.sh` (thêm `scripts/wazuh01/tailscale-join.sh`), `root:root` |
| Trạng thái lúc chụp | NIC2 **ngắt** → `tailscaled` offline (không có đường ra); **chưa có ufw / egress hardening** |
| Bằng chứng | `evidence/T005/20261124-1008/` (`window.txt`, `t005-verify.txt`, `machines-wazuh01.png`) |

**Cảnh báo khi khôi phục**: `tailscaled` sẽ tự kết nối lại ngay khi `ethernet1` được kết nối, mà máy chưa có
egress filter → **không** kết nối `ethernet1` từ snapshot này ngoài một cửa sổ provisioning có ghi log, cho tới
`05-egress-hardened` (T018). Giữ ít snapshot: sau khi có `05-egress-hardened` và kiểm xong thì xoá
`03-tailscale-joined` (giữ `00-os-installed` làm gốc).
- 2026-11-24 10:46 UTC — T008: NIC NAT kết nối SAU khi áp bộ lọc egress (không phải cửa sổ provisioning)
- 2026-11-24 10:48 UTC — T008: NIC NAT ngắt sau test (carrier=0 qua SSH)
- 2026-11-24 11:02 UTC — T008 recheck: NIC NAT kết nối SAU khi áp bộ lọc egress (không phải cửa sổ provisioning)
- 2026-11-24 11:02 UTC — T008: NIC NAT ngắt sau test (carrier=0 qua SSH)
- 2026-11-24 11:11 UTC — T010: NIC NAT cắm/ngắt 3 vòng (bộ lọc egress đã áp)
- 2026-11-24 11:14 UTC — T010: bật VM với ethernet1.startConnected=TRUE (NIC NAT cắm lúc boot, bộ lọc đã áp) — quan sát Q1/Q2
- 2026-11-24 11:20 UTC — T010: kết thúc — NIC NAT ngắt, ethernet1.startConnected=FALSE
- 2026-11-24 11:43 UTC — T009: NIC NAT cắm (bộ lọc egress đã áp) — đo SP2
- 2026-11-24 11:52 UTC — T009: NIC NAT ngắt sau đo (carrier ens33=0 (SSH nguyen@10.10.40.10))
- 2026-11-25 19:47 UTC — t031-t033-run.sh: NỐI ethernet1 (bộ lọc egress đã áp)
- 2026-11-25 19:47 UTC — t031-t033-run.sh: NGẮT ethernet1 (carrier=0)
- 2026-11-25 19:48 UTC — t031-t033-run.sh: NỐI ethernet1 (bộ lọc egress đã áp)
- 2026-11-25 19:49 UTC — t031-t033-run.sh: NGẮT ethernet1 (carrier=0)
- 2026-11-25 19:50 UTC — t031-t033-run.sh: NỐI ethernet1 (bộ lọc egress đã áp)
- 2026-11-25 19:50 UTC — t031-t033-run.sh: NGẮT ethernet1 (carrier=0)
- 2026-11-25 19:51 UTC — t031-t033-run.sh: NỐI ethernet1 (bộ lọc egress đã áp)
- 2026-11-25 20:04 UTC — t031-t033-run.sh: NGẮT ethernet1 (carrier=0)

## 20-demo-ready — 2026-11-26 00:58 UTC — sẵn sàng demo (sau chế độ nhanh qua đêm)

Chụp lúc VM **tắt**, không kèm RAM. Tắt sạch bằng `ssh … systemd-run --no-block systemctl poweroff` (không dùng
`vmrun stop soft` vì VM này halt-không-cắt-nguồn — xem mục `05-egress-hardened`). **NIC NAT `ethernet1` đã NGẮT**
(`disconnectNamedDevice`) trước khi tắt.

| Mục | Trạng thái |
|---|---|
| Wazuh | 4.14.11 all-in-one đã cài + cấu hình (T031–T034); chứng chỉ SAN gồm IP mgmt + IP/FQDN tailnet; heap 1g; `apt-mark hold`, repo Wazuh tắt |
| Rule/decoder | S1 (100101/100110), S2 (100103), S4 (100120), S5 (100201 chỉ nguồn WAN), S6 (100202–100206), S7 (100301), S8 (100304/100305) |
| Tích hợp SOAR | `custom-socwebhook` (HMAC-SHA256 + retry); **đang trỏ mock** `soc-webhook-mock` 127.0.0.1:8443 (`SOAR_WEBHOOK_MOCK=1`); user Indexer `soar` (đọc 200, ghi 403); ISM `soc-lab-alerts-30d`; syslog fw01 TCP 514 |
| Tailscale | 1.104.7 hold, tag:wazuh; offline khi NIC NAT ngắt |

Lưu ý khi revert: webhook vẫn trỏ mock — đặt `SOAR_WEBHOOK_URL` thật + `SOAR_WEBHOOK_MOCK=0` rồi chạy lại
`t034-run.sh`, và nối lại `ethernet1` nếu cần tailnet (xem `docs/06-van-hanh/huong-dan-van-hanh.md`).

## Ngoại lệ có chủ đích — NIC NAT tự nối khi bật (chế độ ổn định, 2026-11-27)

**Trước đây** mặc định `ethernet1.startConnected = "FALSE"` (NIC NAT ngắt, chỉ nối trong cửa sổ có ghi log hoặc do
`lab-up.ps1`). **Từ 2026-11-27 14:30 UTC** đổi thành `ethernet1.startConnected = "TRUE"` — đây là **ngoại lệ có chủ
đích cho chế độ ổn định**: nhóm SOAR cần wazuh01 online liên tục trên tailnet (webhook/pull API) mà không phải
`connectNamedDevice` tay sau mỗi lần bật. Chỉ áp cho wazuh01; các VM khác giữ mặc định ngắt.

Điều kiện chấp nhận: bộ lọc egress (T013–T016) **không đổi** — ufw/`user.rules`/chain tailscaled giữ nguyên, chỉ
`tailscaled` (R1/R3) ra được qua `ens33`, cửa sổ provisioning đóng.

- 2026-11-27 14:30 UTC — tắt mềm (`ssh … sudo systemd-run --no-block systemctl poweroff`, tắt ~10 s), sửa `.vmx`, `vmrun start`
- Sau boot (~45 s tới SSH): `ens33` carrier=1, `192.168.111.10/24`, đúng 1 `default via 192.168.111.2 dev ens33`
- `tailscale status`: wazuh01 `<WAZUH_TAILNET_IP>` + `soar-virtual-machine` `<SOAR_TAILNET_IP>`; `tailscale ping <SOAR_TAILNET_IP>`:
  3/3 pong qua DERP(hkg) 93–390 ms (chưa có kết nối trực tiếp — bình thường dưới bộ lọc egress)
- `harden-egress.sh --status`: ufw active, `ufw-soc-tailscaled-out` 4 luật, `ufw-soc-egress-window` 0 luật, cửa sổ đóng
- `egress-check.sh`: **PASS** (C01–C21; C16 `BackendState=Running Online=True`)

Quay về mặc định cũ: tắt VM, đặt lại `ethernet1.startConnected = "FALSE"` (hoặc `vmrun disconnectNamedDevice … ethernet1`
khi đang chạy). Snapshot `20-demo-ready` vẫn chụp với NIC NAT ngắt — revert về nó **không** mang theo ngoại lệ này.

## 30-soar-connected — 2026-11-27 19:16 UTC — webhook HTTPS thật tới SOAR

Chụp lúc **cả lab tắt**, không kèm RAM (`.vmsn` ~29 KB, không `.vmem` mới). Tắt mềm theo thứ tự kali01 → web01 →
wazuh01 → fw01 (dc01 đã tắt sẵn), không hard stop. Không xoá snapshot nào.

Tắt bằng `ssh … sudo -S systemd-run --no-block systemctl poweroff` (tắt sau 12 s).

| Mục | Trạng thái |
|---|---|
| Webhook | **HTTPS thật tới SOAR**: `SOAR_WEBHOOK_URL=https://<SOAR_TAILNET_IP>/api/webhook/wazuh`, `SOAR_WEBHOOK_MOCK=0`; `custom-socwebhook.py` kiểm chứng chỉ chỉ bằng CA riêng, kiểm SAN, không tắt verify (bản ghi ms mỗi lần gửi **chưa** cài) |
| CA nhóm SOAR | `SOC-AIsoar-Lab-CA` (SHA-256 `1C:DC:BF:83:…:57:63:DE`, hạn 2036-11-24) đã cài `/var/ossec/etc/soar-webhook-ca.pem` (640 root:wazuh); nguồn `configs/wazuh/soar-ca.pem` |
| Kiểm | `curl --cacert … -X POST -d '{}'` → **400**, `SSL certificate verify ok`, SAN khớp IP; S1/S2/S5 → mọi alert tới SOAR **200** |
| Egress | ufw [T2] `tailscale0` ra chỉ tcp **443** tới `100.64.0.0/10` / `fd7a:115c:a1e0::/48` (`SOAR_WEBHOOK_PORT=443`); `egress-check.sh` PASS |
| NIC NAT | `ethernet1.startConnected = "TRUE"` — **tự nối khi bật** (ngoại lệ chế độ ổn định); revert snapshot này mang theo cấu hình đó |
| Mock | service `soc-webhook-mock` 127.0.0.1:8443 vẫn bật nhưng không còn được dùng |

**Chưa sửa (phía SOAR)**: lần gửi đầu của mọi alert bị SOAR trả **HTTP 500**, retry sau 2 s → 200 (128/128 alert,
2026-11-27 17:45–17:52Z) → hàng đợi integratord dồn (S1 89 alert: trễ tới 288 s). Bằng chứng gửi nhóm SOAR:
`evidence/raw/soar-500-first-attempt.txt`; đo lại sau khi sửa bằng `tests/host/soar-latency.sh`.

Lưu ý khi revert: tailnet online ngay sau boot (NIC tự nối) → webhook gửi thật tới SOAR ngay khi có alert level ≥ 10.


---

<!-- Nguồn gốc: docs/phu-luc/snapshot-he-thong.md -->

# Snapshot notes: web01

## 00-os-installed — 2026-11-24 18:29:51 UTC (T023)

Chụp lúc VM **tắt** (`vmrun stop soft` → `snapshot`): `web01-Snapshot1.vmsn` 29 KB, không có `.vmem` (không kèm RAM).

| Mục | Trạng thái |
|---|---|
| OS | Ubuntu Server 22.04.5 LTS, kernel 5.15.0-119-generic; hostname `web01` |
| Phần cứng | 1 vCPU, 2048 MB, 20 GB (LVM, `ubuntu-lv` 18.2 GB); NIC e1000, MAC tĩnh |
| `.vmx` | `rtc.diffFromUTC = "0"`; `ethernet0` VMnet3 `startConnected=TRUE` (`00:50:56:0A:03:03`); `ethernet1` NAT `startConnected=FALSE` (`00:50:56:0A:03:08`); CD `sata0:1.startConnected=FALSE` |
| Mạng | `ens32` `10.10.20.10/24`, default via `10.10.20.254`, DNS `10.10.20.254`; `ens33` UP **không địa chỉ, không DHCP** (`/etc/netplan/60-soc-web01-nat.yaml`) → carrier đọc được (0 khi ngắt) |
| SSH | user `nguyen`, chỉ khoá `soc-lab_ed25519`; `PasswordAuthentication no` + `KbdInteractiveAuthentication no` (`/etc/ssh/sshd_config.d/10-soc-nopass.conf`); host key ed25519 `SHA256:b4lg41PvQT8/SKQWm3jsYtKCU0nY3LQu3u05E8nDCTM` |
| Gói | chưa `apt update` (cài offline); snap nền `core20`, `lxd`, `snapd` |
| Kiểm trước khi chụp | SSH khoá BatchMode OK; đăng nhập không khoá → exit 255 `Permission denied (publickey)`; lab-netcheck `-Vms wazuh01,web01`: mọi mục web01 PASS (`nat-state-readable` carrier ens33=0, `vmx-startConnected-false`, `only-wazuh01-on-nat`); lệch giờ +0.58…+0.71 s (≤ 2 s) |
| Chưa làm | Nginx/ModSecurity/DVWA, agent Wazuh, netplan DHCP cho cửa sổ provisioning, chrony (T037) |
| Bằng chứng | `evidence/T023/20261124-1727/` (`vmx-prep.txt`, `console-facts.png`, `installer-storage.png`, `web01-nic1-mac.png`, `web01-nic2-mac.png`), `evidence/T023/20261124-1828/finish.txt`, `evidence/T023/20261124-1829/lab-netcheck.txt` |

Khôi phục: chưa có dịch vụ web; NIC NAT ngắt mặc định — mở bằng `lab-provision.ps1 -Open -Vm web01`.

## 20-demo-ready — 2026-11-26 00:58 UTC — sẵn sàng demo (sau chế độ nhanh qua đêm)

Chụp lúc VM **tắt**, không kèm RAM; `vmrun stop soft` (tắt ~5 s). NIC NAT `ethernet1` ngắt (mặc định).

Trạng thái (sau T046–T054): Nginx `:80` → Apache `127.0.0.1:8080` **mod_security2 2.9.5 + OWASP CRS 3.3.2** + **DVWA**
(MariaDB); agent Wazuh 4.14.11 → `10.10.40.10`; localfiles nginx/apache access + apache error. Kịch bản đạt 3/3:
S1 (SQLi → 100101/100110), S2 (XSS → 100103), S4 (brute force /login.php → 100120).

## 30-soar-connected — 2026-11-27 19:16 UTC — webhook HTTPS thật tới SOAR

Chụp lúc **cả lab tắt**, không kèm RAM (`.vmsn` ~29 KB, không `.vmem` mới). Tắt mềm theo thứ tự kali01 → web01 →
wazuh01 → fw01 (dc01 đã tắt sẵn), không hard stop. Không xoá snapshot nào.

Tắt bằng `ssh … sudo -S systemd-run --no-block systemctl poweroff` (tắt sau 13 s). Cấu hình web01 **không đổi** so với
`20-demo-ready` (WAF + DVWA + agent). Mốc chung của lab: webhook HTTPS thật tới SOAR, CA nhóm SOAR đã cài trên wazuh01,
NIC NAT wazuh01 tự nối; **chưa sửa lỗi 500 phía SOAR**. NIC NAT `ethernet1` của web01 vẫn ngắt (mặc định).
