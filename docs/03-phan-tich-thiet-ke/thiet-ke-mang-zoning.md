# Thiết kế Mạng & Phân vùng (Zoning)

> Tài liệu này gộp nội dung từ 3 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md -->

# Network Diagram / IP Plan / Zoning

**Vai trò tài liệu**: Network Architect. **Nguồn**: `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`, `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`,
`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md` §2–3, `specs/001-soc-infra-lab/data-model.md` §1. Tài liệu này tổng hợp góc nhìn "network
diagram + IP plan + zoning" theo danh mục chuẩn Phase 3; không lặp lại chi tiết rule đã có ở `policy-matrix.md`.

## 1. Sơ đồ zoning (logic)

```mermaid
flowchart LR
    subgraph WANSIM["WAN-sim — VMnet2 (10.10.10.0/24)"]
        kali["kali01 (attacker)\n10.10.10.66"]
    end
    subgraph DMZ["DMZ — VMnet3 (10.10.20.0/24)"]
        web["web01 (nginx+ModSecurity+DVWA)\n10.10.20.x"]
    end
    subgraph INT["Internal — VMnet4 (10.10.30.0/24)"]
        dc["dc01 (Windows AD)\n10.10.30.x"]
    end
    subgraph SOC["SOC/Mgmt — VMnet5 (10.10.40.0/24)"]
        wazuh["wazuh01 (manager+indexer+dashboard)\n10.10.40.10"]
        host["Host (quản trị)\n10.10.40.1"]
    end
    subgraph NAT["NAT egress — VMnet8 (192.168.111.0/24)"]
        nat["Internet / package mirrors"]
    end

    kali -- "P01/P02 (HTTP/HTTPS pass, còn lại block)" --> web
    web -- "P03 (1514/1515 agent)" --> wazuh
    web -. "P05/P06 block (log → 100204)" .-> dc
    dc -- "P07 (agent)" --> wazuh
    dc -. "P09 block" .-> web
    host -- "P10/P10k/P11 (quản trị TCP 22/3389/5985/443)" --> web & dc & kali & wazuh
    wazuh -. "P12 DNS/NTP" .-> SOC
    kali -. "P15 block TAILNET/NAT_VMNET (mọi vùng)" .-> NAT
```

Nguyên tắc zoning (research R-03, đã kiểm T002): mỗi vùng là VMnet host-only riêng, **không** host virtual
adapter (trừ SOC/Mgmt) và **không** DHCP của VMware — buộc toàn bộ lưu lượng liên-vùng đi qua `fw01`
(OPNsense), không có đường tắt L2.

## 2. Bảng IP / subnet

| Vùng | VMnet | Subnet | Thiết bị | IP |
|---|---|---|---|---|
| WAN-sim | VMnet2 | 10.10.10.0/24 | kali01 (eth0) | 10.10.10.66 |
| DMZ | VMnet3 | 10.10.20.0/24 | web01 | 10.10.20.x (xem `vmnet-config.md`) |
| Internal | VMnet4 | 10.10.30.0/24 | dc01; kali01 (eth2, chỉ profile `ad`) | 10.10.30.x; 10.10.30.66 |
| SOC/Mgmt | VMnet5 | 10.10.40.0/24 | wazuh01; host (adapter) | 10.10.40.10; 10.10.40.1 |
| NAT egress | VMnet8 | 192.168.111.0/24 | mọi VM (ethernet1 provisioning) | DHCP VMware mặc định |
| Tailnet (overlay) | — | 100.64.0.0/10 (+ v6 fd7a:115c:a1e0::/48) | wazuh01 ↔ SOAR (Quang) | qua `tailscale0`, chỉ TCP 443 (xem `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-28) |

**Lưu ý triển khai thực tế** (khác thiết kế gốc, đã chốt `decisions.md`):
- `wazuh01` giữ `ethernet1.startConnected = TRUE` (NIC NAT) có chủ đích cho webhook ổn định — ngoại lệ ghi nhận,
  không ảnh hưởng ufw/egress.
- `kali01` dual-homed cố định (VMnet2 + VMnet4, `ip_forward=0`), **không** đổi NIC/IP theo profile như kế hoạch
  gốc — lý do và cơ chế bảo đảm phân vùng: `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-30.

## 3. Zoning ↔ chính sách (tóm tắt, chi tiết xem `policy-matrix.md`)

| Luồng | Cho phép | Rule | Mục đích diễn tập |
|---|---|---|---|
| WAN-sim → DMZ | TCP 80/443 | P01 | S1/S2/S4 (SQLi/XSS/brute-force vào DVWA) |
| WAN-sim → mọi vùng khác | block + log | P02, P15 | S5 (port scan) |
| DMZ → SOC | TCP 1514/1515 (agent) | P03 | Wazuh agent web01 |
| DMZ → Internal | block + log | P05 (alert 100204) | S6 |
| DMZ → mọi nơi khác | block + log | P06 | S6 |
| Internal → SOC | agent | P07 | Wazuh agent dc01 |
| Internal → DMZ/WAN | block + log | P09 | S6; S7 nguồn brute-force SMB tới dc01 nằm trong Internal (không qua fw01) |
| Mgmt (host) → mọi VM | TCP 22/3389/5985/443 | P10/P10k/P11 | quản trị, không phải traffic tấn công |
| Mọi vùng → Tailnet/NAT | block (trừ wazuh01 egress đã duyệt) | P15 | ngăn rò rỉ ra ngoài lab |

## 4. Khác biệt so với thiết kế gốc

- S3 (kịch bản thứ 3 trong kế hoạch gốc) đã loại khỏi phạm vi — xem `spec.md` US section, **không** ảnh hưởng
  zoning (vùng DMZ/Internal không đổi).
- Path ghi log firewall: OPNsense ghi **UUID rule** vào filterlog, không phải mô tả — bảng map UUID→Pxx là
  `policy-matrix.md`, không lặp lại ở đây.


---

<!-- Nguồn gốc: docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md -->

# Ma trận chính sách `fw01` — P01–P15 ↔ rule thật (T028)

Nguồn yêu cầu: data-model §4.1 (+ P10k chốt 2026-11-25). Rule tạo trên GUI OPNsense 26.7 (runbook
`docs/phu-luc/runbook-chi-tiet.md` bước 6–11), đọc lại từ `config.xml` + `pfctl` ngày 2026-11-25
(`evidence/P3-fw01/20261125-1752/pf-rules.txt`). Alias: `configs/opnsense/aliases.md`.

**Quan trọng cho Wazuh (T034/1002xx)**: OPNsense 26.7 ghi **UUID của rule** vào trường label của `filterlog` (cột 4),
không ghi mô tả. Decoder/rule Wazuh phải map UUID → Pxx theo bảng dưới. UUID đổi nếu xoá và tạo lại rule → cập nhật bảng.

| Mã | Interface (pf) | Hành động | Nguồn → Đích : Dịch vụ | Log | UUID (label filterlog) | pf # | Kiểm (evidence `evidence/P3-fw01/…`) |
|---|---|---|---|---|---|---|---|
| P15 | WAN, DMZ, INT (em0/em1/em2), floating, quick | block | any → `TAILNET` | ✔ | `fcc50294-4252-4ae9-be18-26c313e01de6` | 25–27 | kali01, web01, dc01 → `100.100.100.100:53` timeout + log (`20261125-1639/step7-checks.txt`, `20261125-1724/step10-checks.txt`) |
| P15 | WAN, DMZ, INT, floating, quick | block | any → `NAT_VMNET` | ✔ | `3d1577fe-6c59-40ed-80c8-6b6cc0782c66` | 28–30 | kali01, web01, dc01 → `192.168.111.10:22` timeout + log (như trên) |
| P11 | SOC (em3) | pass | `HOST_MGMT` → SOC address : TCP 443, 22 (`P_FWMGMT`) | ✔ | `536060e7-0ff0-48fe-99e6-072b6a307b95` | 31–32 | GUI 200 + SSH sau khi tắt anti-lockout; log pass (`20261125-1542/step6-checks.txt`) |
| P10 | SOC | pass | `HOST_MGMT` → `LAB_DMZ` : TCP 22, 3389, 5985 (`P_MGMT`) | ✔ | `482c17b8-4a01-436f-80de-f1e8447ece4d` | 33–35 | SSH host → web01 (`…1542/step6-checks.txt`) |
| P10 | SOC | pass | `HOST_MGMT` → `LAB_INT` : `P_MGMT` | ✔ | `ed38f024-7d0e-45b7-a4d1-6582e3327b4f` | 36–38 | host → dc01:3389 True, :5985 qua fw01 (WinRM chưa bật) (`…1724/step10-checks.txt`) |
| P10k | SOC | pass | `HOST_MGMT` → `KALI01` : TCP 22 | ✔ | `0ebe1a9a-8b0f-48c4-a9c4-789fd87b5ca8` | 39 | SSH khoá host → kali01; `lab-netcheck` kali01 PASS (`…1542/step6-checks.txt`) |
| P12 | SOC | pass | `WAZUH` → SOC address : UDP 53, 123 (`P_DNSNTP`) | — | `7199bd28-2752-48e7-b1c0-1e10f62094d0` | 40–41 | SNTP wazuh01 → fw01 stratum 6; state UDP 53 wazuh01 → fw01 (`20261125-1748/step11-checks.txt`) |
| P13 | SOC | block | any → any | ✔ | `9f8fafe0-37c7-42f6-9413-80f85b4d8bec` | 42 | host → web01:80, kali01:80, dc01:445 bị chặn + log (`…1542`, `…1724`) |
| P01 | WAN (em0) | pass | any → `WEB01` : TCP 80, 443 (`P_WEB`) | ✔ | `ae058b51-8432-4f38-bef1-30e92ba71b4f` | 43–44 | kali01 → web01:80/443 RST (qua fw01; nginx chưa cài), log pass, bộ đếm tăng (`20261125-1647/step8-checks.txt`) |
| P02 | WAN | block | any → any | ✔ | `1a04871c-7d1c-44b3-b898-96731737a455` | 45 | kali01 → web01:22, wazuh01:1514, dc01:445, GUI qua WAN: timeout + log (`…1647`) |
| P03 | DMZ (em1) | pass | `WEB01` → `WAZUH` : TCP 1514, 1515 (`P_AGENT`) | — | `a0522424-a620-4e5b-b451-e24c96489040` | 46–47 | state SYN_SENT web01 → wazuh01:1514, bộ đếm (`20261125-1708/step9-checks.txt`) |
| P04 | DMZ | pass | `LAB_DMZ` → DMZ address : **UDP** 53, 123 (`P_DNSNTP`) | — | `bae6cf53-88cc-45ab-9d1d-30d36fadf1d9` | 48–49 | `dig @10.10.20.254` web01/fw01/wazuh01/dc01.lab.local đúng (`…1708`) |
| P05 | DMZ | block | `LAB_DMZ` → `LAB_INT` | ✔ | `ceb6324c-e6f8-4193-9f93-f5bf24bf96d9` | 50 | web01 → dc01:445 timeout + log (nguồn alert 100203) (`…1708`) |
| P06 | DMZ | block | any → any | ✔ | `14094d0e-2f2b-4a54-a2db-fb97d9c867af` | 51 | web01 → kali01:80, → 10.10.40.254:443 timeout + log (`…1708`) |
| P07 | INT (em2) | pass | `DC01` → `WAZUH` : `P_AGENT` | — | `43f26d29-91e3-4dc4-91b7-c7f7b2b33cca` | 52–53 | dc01 → wazuh01:1514 khớp rule (Packets 5) (`…1724`) |
| P08 | INT | pass | `LAB_INT` → INT address : UDP 123 | — | `15271300-4bc0-41d8-8781-ceac1ef2d707` | 54 | dc01 `w32tm /stripchart` → 10.10.30.254: −0.48 s (`…1748`, ảnh `dc01-w32tm.png`) |
| P09 | INT | block | any → any | ✔ | `2f442f0b-2cc0-4865-bcbd-7d3fc2a91106` | 55 | dc01 → web01:22, kali01:22 timeout + log (`…1724`) |
| P14 | (fw01 tự gửi) | pass | fw01 → `wazuh01` : TCP 514 (syslog BSD/RFC3164) | — | `fae559338f65e11c53669fc3642c93c2` (rule mặc định "pass out" của OPNsense, không phải rule riêng) | 24 | tcpdump em3: SYN fw01 → 10.10.40.10:514, RST (chưa có dịch vụ — T032/T034) (`…1748`) |

> **Thay đổi (2026-11-26)**: alert thực tế của P05 là **100204** (DMZ → Internal); 100203 = WAN → SOC. S6 dùng 100202–100206; 100201 (quét cổng) chỉ tính nguồn WAN-sim. Xem `configs/wazuh/rules/100200-firewall.xml`. Cột bằng chứng chính thức DEFERRED (T069).

Thứ tự hiệu lực: P15 (floating, quick) đứng trước mọi rule interface; trong mỗi interface là thứ tự trong bảng; mọi rule
`quick` → rule khớp đầu tiên thắng. Mỗi interface kết thúc bằng một rule block-all có log (P02, P06, P09, P13).

## Rule mặc định/hệ thống của OPNsense (không thuộc P01–P15)

| Label | pf # | Ý nghĩa | Ghi chú |
|---|---|---|---|
| (không label) | 2–9 | antispoof: chặn gói mang IP của một subnet đi vào từ interface khác | mặc định |
| `97a4b05767f50fda0c6db9a40db7d47b` | 10 | chặn mọi IPv6 (Interfaces → Settings → Turn off IPv6) | Q3 |
| `02f4bab031b57d1e30553ce08e0ec131` | 11–12 | default deny ngầm (không quick) — chỉ khớp khi không rule interface nào khớp | thấy khi interface chưa có rule (vd. DMZ trước bước 9) |
| `b477ac1c…`, `b454844…` | 13–20 | chặn cổng 0 | mặc định |
| `8b59cf89…`, `27ad7dee…` | 21–22 | `sshlockout` (brute force GUI/SSH) | mặc định |
| `add09fc9…` | 23 | `virusprot` | mặc định |
| `fae559338f65e11c53669fc3642c93c2` | 24 | pass out mọi gói rời firewall (gồm P14, và chiều out của mọi phiên đã được rule in cho qua) | mặc định |

Đã tắt: anti-lockout (sau khi P11 PASS), 2 rule "Default allow LAN" (IPv4/IPv6, `enabled=0`), Source NAT (mode disabled).

## Quyết định / theo dõi

- **P04 chỉ UDP** (đúng data-model; chốt 2026-11-25): systemd-resolved có lúc hạ xuống TCP 53 sau chuỗi UDP thất bại → bị P06
  chặn + log (5 gói ngay sau khi Apply P04). **Theo dõi**: nếu log P06 với `tcp … → 10.10.20.254:53` còn lặp lại khi lab chạy
  bình thường thì thêm TCP vào P04 (và sửa data-model).
- **Nhiễu cần lọc ở rule Wazuh**: NetBIOS UDP 137 (dc01 broadcast, host → dc01) bị chặn + log; ICMP của `Test-NetConnection`.
- **NTP**: ntpd `server 127.127.1.0` + `tos orphan 12`; ~5 phút sau khi fw01 khởi động mới phục vụ giờ hợp lệ (leap=0).
  Giờ gốc của fw01 = host qua resync (research R-22, T108).


---

<!-- Nguồn gốc: docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md -->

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
| wazuh01 | **`TRUE`** (từ 2026-11-27) | **Ngoại lệ có chủ đích cho chế độ ổn định** (trước đây `FALSE`): giữ wazuh01 online trên tailnet cho nhóm SOAR. Bộ lọc egress T013–T016 không đổi; `egress-check.sh` PASS sau boot — xem `docs/phu-luc/snapshot-he-thong.md` |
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
