# Data Model: Hạ tầng SOC mô phỏng doanh nghiệp

> **Thay đổi (2026-11-26/27) — phạm vi "chế độ nhanh tối giản"**: bảng gốc giữ nguyên làm thiết kế; chỗ khác thực tế
> đánh dấu ngay dưới bảng/mục. Tổng hợp: `docs/phu-luc/phien-ban-va-tien-do.md`.

"Dữ liệu" của lab là cấu hình: vùng, máy, luật, nguồn log, kịch bản, alert, bằng chứng. Các bảng dưới đây
là nguồn sự thật (source of truth) cho `docs/01-ky-thuat/network/`, `configs/` và `docs/01-ky-thuat/interface/`. Thay đổi bảng nào
ảnh hưởng tới interface (§1, §4 kênh tích hợp T01–T03, §6 rule 1004xx, §10) thì phải cập nhật changelog
interface (constitution V).

## 1. Zone (vùng mạng)

| Zone | VMnet | Subnet | Gateway | Host adapter | DHCP |
|---|---|---|---|---|---|
| WAN-sim | VMnet2 | `10.10.10.0/24` | `fw01` `10.10.10.254` | không | tắt |
| DMZ | VMnet3 | `10.10.20.0/24` | `fw01` `10.10.20.254` | không | tắt |
| Internal | VMnet4 | `10.10.30.0/24` | `fw01` `10.10.30.254` | không | tắt |
| SOC/Mgmt | VMnet5 | `10.10.40.0/24` | `fw01` `10.10.40.254` | **có** — host `10.10.40.1` (chỉ quản trị) | tắt |
| NAT egress | VMnet8 (NAT của VMware) | `${NAT_VMNET_CIDR}` (do VMware cấp) | NAT gateway `${NAT_VMNET_GW}` | mặc định của VMware | bật (VMware) — chỉ phục vụ VM đang provisioning; `wazuh01` dùng IP tĩnh ngoài dải |
| Tailnet (ngoài lab) | `tailscale0` trên `wazuh01` | `100.64.0.0/10` | — | — | — |

- **NAT egress** không phải một vùng của lab: chỉ `wazuh01/ethernet1` được kết nối vào (ngoại trừ cửa sổ
  provisioning có ghi lại, khi đó `wazuh01/ethernet1` phải ngắt — research R-19). `fw01` không có NIC trên
  VMnet8.
> **Thay đổi (2026-11-27)**: `wazuh01/ethernet1` **tự nối khi bật** (`startConnected = "TRUE"`, ngoại lệ có chủ đích cho chế độ ổn định); VM khác giữ `FALSE`. Khi mở cửa sổ provisioning VM khác vẫn phải ngắt `wazuh01/ethernet1` (làm tay bằng `vmrun disconnectNamedDevice`).
- **Tailnet**: chỉ `wazuh01` tham gia từ phía lab; không quảng bá route, không nhận route.

**Validation** (`lab-netcheck.ps1`): subnet lab không chồng lấn nhau, với LAN thật của host
(`${HOST_LAN_CIDR}`), với `${NAT_VMNET_CIDR}` hay `100.64.0.0/10`; không `.vmx` nào có
`connectionType = "bridged"`. Theo chế độ:
- `-Mode Run` (lab chạy, mọi profile): `wazuh01/ethernet1` **kết nối**; không VM nào khác có NIC NAT kết nối
  (VM đang tắt: NIC NAT phải `startConnected = FALSE`); không có cửa sổ provisioning đang mở.
- `-Mode Provision -Vm <vm>`: nếu `<vm>` ≠ `wazuh01` thì `wazuh01/ethernet1` **ngắt**, chỉ `<vm>` trên VMnet8,
  `kali01` tắt (trừ khi `<vm>` là `kali01`); nếu `<vm>` = `wazuh01` thì chỉ `wazuh01` trên VMnet8.
> **Thay đổi (2026-11-27)**: ngoại lệ — `wazuh01` tắt vẫn có `ethernet1.startConnected = TRUE`. **DEFERRED**: `lab-netcheck.ps1` chưa kiểm chứng với VM thật (T043).

## 2. VM

| VM | Zone / IP | OS | vCPU | RAM | Dịch vụ lắng nghe | Nguồn log |
|---|---|---|---|---|---|---|
| `fw01` | WAN `.10.254`, DMZ `.20.254`, INT `.30.254`, SOC `.40.254` | OPNsense | 1 | 2 GB | GUI 443 + SSH 22 (chỉ SOC), DNS 53, NTP 123 | filterlog, system → syslog TCP 514 |
| `wazuh01` | `${WAZUH_MGMT_IFACE}` SOC `10.10.40.10`; `${WAZUH_NAT_IFACE}` NAT `${WAZUH_NAT_IP}` (**tĩnh**, ngoài dải DHCP của VMnet8, `dhcp4: false`, gw `${NAT_VMNET_GW}`); `tailscale0` `${WAZUH_TAILNET_IP}` / `${WAZUH_TAILNET_FQDN}` | Ubuntu 22.04 | 2 | 4 GB | `${WAZUH_MGMT_IFACE}`: 1514/1515, 514/tcp, 443, 22, 55000, 9200; `tailscale0`: chỉ 55000, 9200; `${WAZUH_NAT_IFACE}`: không nhận kết nối | log manager, `api.log`, audit Indexer, `integrations.log`, `tailscaled`, `ufw.log`, FIM |
| `web01` | DMZ `10.10.20.10` | Ubuntu 22.04 | 1 | 2 GB | Nginx 80 (443 tuỳ chọn); Apache `127.0.0.1:8080`; MariaDB `127.0.0.1:3306`; SSH 22 | agent: nginx access/error, modsec audit JSON, auth.log |
| `dc01` | Internal `10.10.30.10` | Windows Server 2022 | 2 | 3 GB | AD DS (88, 389, 445, 135, 3268…), DNS 53, RDP 3389, WinRM 5985 | agent: Security, System, Sysmon, Directory Service |
| `kali01` | WAN `10.10.10.66` **hoặc** Internal `10.10.30.66` | Kali | 2 | 2 GB | — | **Miễn trừ** (constitution III, v4.1.0): không gửi log về Wazuh, không mở luồng 1514 từ WAN/Internal; bằng chứng phía attacker = output có mốc UTC + pcap lưu tay trong `evidence/`; chrony tới gateway vùng chỉ để dấu thời gian bằng chứng |

> **Thay đổi (2026-11-26)**: `web01`: Nginx 80 → Apache `127.0.0.1:8080` (`mod_security2` + CRS 3.3.2 + DVWA); log: Nginx access, Apache error (ModSecurity) + access — không ModSecurity audit JSON. `dc01`: agent kênh Security, **không Sysmon**, không Directory Service. RAM khả dụng host 13,7 GB.

Máy host (`10.10.40.1`) chỉ là trạm quản trị: không chạy Tailscale cho lab, không relay, không agent.

**Tên NIC của `wazuh01`** không ghi cứng: lấy từ `.env` — `WAZUH_MGMT_IFACE` (NIC1, VMnet5, SOC) và
`WAZUH_NAT_IFACE` (NIC2, VMnet8, kênh tích hợp). Giá trị thật đo được ở T003: `WAZUH_MGMT_IFACE=ens32`,
`WAZUH_NAT_IFACE=ens33`. Mọi template (netplan, ufw, rule Wazuh khớp `OUT=`/`IN=`) và script
(`render-netplan.sh`, `harden-egress.sh`, `egress-check.sh`) render/đọc hai biến này.

**Trạng thái VM**: `off` → `running` (theo profile) → `dirty` (sau kịch bản) → `restored` (về `20-baseline`).
> **Thay đổi (2026-11-26)**: khôi phục về `20-demo-ready` (không có `20-baseline`).

**Trạng thái kênh tích hợp** (thuộc tính của `wazuh01`):

| Trạng thái | `wazuh01/ethernet1` | Khi nào | Chuyển bởi |
|---|---|---|---|
| `on` | kết nối; `tailscaled` online; `egress-check.sh` + `lab-netcheck -Mode Run` PASS | lab chạy, **mọi profile** | `lab-up.ps1` |
| `provisioning` | ngắt (hoặc là NIC của chính `wazuh01` khi provisioning `wazuh01`) | cửa sổ provisioning đang mở | `lab-provision.ps1 -Open` |
| `off` | ngắt | lab tắt; hoặc kiểm tra biện pháp bù FAIL (script tự ngắt) | `lab-up.ps1 -Stop`, `lab-provision.ps1 -Close`, lỗi kiểm tra |

`provisioning` → `on` luôn phải đi qua `lab-up.ps1` (không kết nối lại tay) để kiểm tra chạy lại.
> **Thay đổi (2026-11-27)**: trạng thái `on` có ngay khi bật `wazuh01` (NIC tự nối); `lab-up.ps1`/`lab-provision.ps1` DEFERRED (T044/T045) — chuyển trạng thái làm tay, kiểm bằng `egress-check.sh`.

## 3. Run profile

| Profile | VM | Kênh tích hợp (`wazuh01/ethernet1`) | RAM tổng | Kịch bản |
|---|---|---|---|---|
| `web` | fw01, wazuh01, web01, kali01@WAN | **`on`** | 10 GB | S1–S6 |
| `ad` | fw01, wazuh01, dc01, kali01@Internal | **`on`** | 11 GB | S7–S8 |
| `integration` | fw01, wazuh01, web01, kali01@WAN (giống `web`; chỉ thêm thiết bị `tag:soar` tham gia) | **`on`** | 10 GB | C1–C4 + S1 làm nguồn alert |

> **Thay đổi (2026-11-26)**: kịch bản: `web` = S1, S2, S4, S5, S6 (S3 bỏ); `ad` = S7, S8 (tắt web01, kali01 sang VMnet4). Không chạy 5 VM cùng lúc (host 13,7 GB). Nhóm SOAR chạy trên máy riêng.
> **Thay đổi (2026-11-30)**: kali01 **dual-homed** (`ethernet0` VMnet2 `10.10.10.66` + `ethernet2` VMnet4 `10.10.30.66`, `ip_forward=0`) ở mọi profile; `lab-vmnet4` (eth2) autoconnect=no, **chỉ bật ở profile `ad`** (`lab-up.ps1` bước 8), profile `web` tắt để S6 đi qua fw01 — profile `ad` chỉ còn tắt web01, bật dc01.

**Validation** (do `lab-up.ps1` thực thi): Σ RAM ≤ 12288 MB; `fw01` và `wazuh01` có trong mọi profile
(FR-029b); không VM ngoài profile đang chạy; không cửa sổ provisioning đang mở; sau khi khởi động,
`egress-check.sh` và `lab-netcheck.ps1 -Mode Run` PASS, nếu không thì ngắt NIC và dừng.

## 4. Policy rule

### 4.1 Firewall lab `fw01` (default deny, mọi rule chặn đều log)

| # | Interface vào | Nguồn | Đích | Dịch vụ | Hành động | Log | Lý do / FR |
|---|---|---|---|---|---|---|---|
| P15 | WAN-sim, DMZ, Internal (đặt trên cùng) | any | `100.64.0.0/10`, `${NAT_VMNET_CIDR}` | any | block | có | Dải tailnet + mạng NAT egress (FR-025c, C3) → rule 100402 |
| P01 | WAN-sim | any | `web01` | TCP 80, 443 | pass | có | Web công khai qua WAF (FR-003) |
| P02 | WAN-sim | any | any | any | block | có | Default deny; S5, S6 |
| P03 | DMZ | `web01` | `wazuh01` | TCP 1514, 1515 | pass | không | Agent → manager |
| P04 | DMZ | DMZ net | `fw01` (DMZ IP) | UDP 53, 123 | pass | không | DNS, NTP |
| P05 | DMZ | DMZ net | Internal net | any | block | có | Rule riêng để sinh alert 100203 (S6) |
| P06 | DMZ | any | any | any | block | có | Default deny (gồm DMZ → WAN, → SOC khác) |
| P07 | Internal | `dc01` | `wazuh01` | TCP 1514, 1515 | pass | không | Agent → manager |
| P08 | Internal | Internal net | `fw01` (INT IP) | UDP 123 | pass | không | NTP (DNS do `dc01` phục vụ) |
| P09 | Internal | any | any | any | block | có | Default deny |
| P10 | SOC | `10.10.40.1` (host) | DMZ net, Internal net | TCP 22, 3389, 5985 | pass | có | Quản trị/provisioning từ host |
| P10k | SOC | `10.10.40.1` (host) | `kali01` `10.10.10.66` (WAN-sim) | TCP 22 | pass | có | `lab-netcheck` đọc carrier NIC NAT của kali01 qua SSH (SP5); chốt 2026-11-25 (T027 Q1) — kali01@Internal `10.10.30.66` đã thuộc P10 |
| P11 | SOC | `10.10.40.1` (host) | `fw01` (SOC IP) | TCP 443, 22 | pass | có | GUI/SSH OPNsense |
| P12 | SOC | `wazuh01` | `fw01` (SOC IP) | UDP 53, 123 | pass | không | DNS, NTP |
| P13 | SOC | any | any | any | block | có | Default deny (SOC không ra WAN) |
| P14 | (local `fw01`) | `fw01` | `wazuh01` | TCP 514 | pass | không | Syslog |

Không VM nào trên WAN/DMZ/Internal có route tới `wazuh01/${WAZUH_NAT_IFACE}` hay `100.64.0.0/10`: gateway của họ là
`fw01`, `fw01` không có NIC trên VMnet8 và không có route tới tailnet; P15 chặn + log mọi lần thử.
`wazuh01` không chuyển tiếp gói (`ip_forward=0`), nên dù có gói tới `${WAZUH_MGMT_IFACE}` với đích bên ngoài cũng bị bỏ.

### 4.2 Kênh tích hợp (không đi qua `fw01`)

| # | Lớp thực thi | Nguồn | Đích | Dịch vụ | Hành động | Log về Wazuh |
|---|---|---|---|---|---|---|
| T01 | ACL tailnet + `ufw` in `tailscale0` | `tag:soar` (`100.64.0.0/10`) | `tag:wazuh` | TCP 55000 | accept | `api.log` (L7) — user + IP tailnet |
| T02 | ACL tailnet + `ufw` in `tailscale0` | `tag:soar` | `tag:wazuh` | TCP 9200 | accept | audit Indexer (L8) — user + IP tailnet |
| T03 | ACL tailnet + `ufw` out `tailscale0` | `tag:wazuh` | `tag:soar` | TCP `${SOAR_WEBHOOK_PORT}` | accept | `integrations.log` (L9) |
| T04 | ACL tailnet + `ufw` `tailscale0` | mọi thứ khác | mọi thứ khác | any | deny | `ufw.log` (L11) cho gói tới được `wazuh01`; `Drop:` của `tailscaled` (L10, best-effort); bắt buộc: `tests` trong policy |

> **Thay đổi (2026-11-26)**: ACL quản lý tay trong admin console (T078 DEFERRED); log L7–L10 chưa decode thành alert (T035, T082, T086 DEFERRED). T006 kiểm ACL thực tế chưa chạy.

### 4.3 Egress của `wazuh01` (`ufw`, default deny outgoing)

| # | Interface ra | Điều kiện | Hành động | Log |
|---|---|---|---|---|
| E01 | `${WAZUH_NAT_IFACE}` (NAT) | gói thuộc cgroup `system.slice/tailscaled.service` | accept | không |
| E02 | `${WAZUH_NAT_IFACE}` (NAT) | mọi gói khác | drop | có — `[UFW EGRESS BLOCK]` → rule 100410 |
| E03 | `tailscale0` | TCP `${SOAR_WEBHOOK_PORT}` tới `100.64.0.0/10` | accept | không |
| E04 | `tailscale0` | mọi gói khác (trừ `ESTABLISHED`) | drop | có |
| E05 | `${WAZUH_MGMT_IFACE}` (SOC) | UDP 53/123 tới `10.10.40.254`; `ESTABLISHED` | accept | không |
| E06 | `${WAZUH_MGMT_IFACE}` (SOC) | mọi gói khác | drop | có |
| — | kernel | `net.ipv4.ip_forward=0`, `net.ipv6.conf.all.forwarding=0` | không chuyển tiếp | FIM (100411) nếu bị sửa |

## 5. Log source

| ID | Thành phần | Kênh | Định dạng / decoder | Rule group |
|---|---|---|---|---|
| L1 | `fw01` filterlog + system | syslog TCP 514 | filterlog CSV — decoder có sẵn hoặc `0100-opnsense-filterlog.xml` | `opnsense,firewall` |
| L2 | `web01` Nginx access | agent | `apache` (web-accesslog) | `web,accesslog` |
| L3 | `web01` Nginx error (dòng ModSecurity) | agent | `syslog` + `0110-modsecurity.xml` | `modsecurity,waf` |
| L4 | `web01` ModSecurity audit | agent | `json` | `modsecurity,waf,audit` |
| L5 | `dc01` Security/System/Directory Service | agent (eventchannel) | có sẵn (`windows`) | `windows,authentication…` |
| L6 | `dc01` Sysmon | agent (eventchannel) | có sẵn (`sysmon`) | `sysmon` — **Thay đổi (2026-11-26): bỏ Sysmon** |
| L7 | `wazuh01` `api.log` | localfile | `0120-wazuh-api.xml` (user, srcip, method, path, status) | `wazuh_api,channel` |
| L8 | `wazuh01` audit Indexer | localfile (json) | `json` (`audit_category`, `audit_request_effective_user`, `audit_request_remote_address`) | `indexer_audit,channel` |
| L9 | `wazuh01` `integrations.log` | localfile | `0130-soar-webhook.xml` | `integration,channel` |
| L10 | `wazuh01` `tailscaled` | localfile journald (hoặc `/var/log/tailscaled.log` qua rsyslog) | `0140-tailscaled.xml` (trạng thái kết nối, `Drop:` best-effort) | `tailscale,channel` |
| L11 | `wazuh01` `ufw.log` | localfile | decoder `iptables` có sẵn (kiểm bằng `wazuh-logtest`) | `firewall,wazuh01_egress` |
| L12 | `wazuh01` FIM | syscheck realtime | có sẵn (`syscheck`) | `syscheck` |

> **Thay đổi (2026-11-26)**: thực tế: L1 ✓; L2 = Nginx access (log_format `syslog`); L3 = **Apache** `error.log` (format `apache`, dòng ModSecurity); thêm Apache `access.log`; **L4 ModSecurity audit bỏ**; L5 chỉ Security; **L6 Sysmon bỏ**; L7–L10 chưa thu/không decode (DEFERRED T035/T082/T086); L11/L12 có trên máy nhưng không có rule 1004xx.

**Trạng thái nguồn log**: `configured` → `receiving` (có event trong 5 phút) → `verified` (có evidence).
Chỉ `verified` mới được tính là DONE (constitution III).

## 6. Danh mục rule tuỳ chỉnh

| Rule ID | Mô tả | Level | Điều kiện chính | MITRE | Kịch bản |
|---|---|---|---|---|---|
| 100100 | ModSecurity: request khớp rule CRS (gốc) | 3 | L3 có `[id "9xxxxx"]` | — | — |
| 100101 | SQLi — WAF **chặn** | 8 | 100100 + id 942xxx + "Access denied" | T1190 | S1 |
| 100102 | SQLi — WAF **phát hiện, cho qua** | 10 | 100100 + id 942xxx + "Warning" | T1190 | S1 |
| 100103 | XSS — chặn | 8 | id 941xxx + denied | T1189/T1190 | S2 |
| 100104 | XSS — cho qua | 10 | id 941xxx + warning | T1190 | S2 |
| 100105 | Command injection — chặn | 8 | id 932xxx + denied | T1059 | S3 — **DEFERRED** (S3 bỏ, 2026-11-26) |
| 100106 | Command injection — cho qua | 10 | id 932xxx + warning | T1059 | S3 — **DEFERRED** (S3 bỏ, 2026-11-26) |
| 100107 | LFI / path traversal — chặn | 8 | id 930xxx + denied | T1083 | (bổ sung S3) — **DEFERRED** (S3 bỏ, 2026-11-26) |
| 100108 | LFI / path traversal — cho qua | 10 | id 930xxx + warning | T1083 | (bổ sung S3) — **DEFERRED** (S3 bỏ, 2026-11-26) |
| 100110 | Nhiều tấn công web từ cùng IP | 12 | ≥ 5 rule 10010x trong 60 s, `same_srcip` | T1190 | S1–S3 — **Thay đổi (2026-11-26)**: 100110 thực tế = WAF chặn 403, level 10 |
| 100120 | Brute force đăng nhập DVWA | 10 | L2: ≥ 10 request `/vulnerabilities/brute/` hoặc POST `/login.php` trong 60 s, `same_srcip` | T1110.001 | S4 |
| 100200 | OPNsense chặn kết nối (gốc) | 3 | L1 action=block | — | — |
| 100201 | Quét cổng | 10 | ≥ 20 lần 100200 trong 30 s, `same_srcip` | T1046 | S5 |
| 100202 | WAN cố truy cập Internal/SOC | 7 | 100200 + srcip ∈ WAN-sim + dstip ∈ `10.10.30.0/24`∪`10.10.40.0/24` | T1133 | S6 |
| 100203 | DMZ → Internal bị chặn (nghi bị chiếm) | 12 | 100200 + srcip ∈ DMZ + dstip ∈ Internal | T1021 | S6 |
| 100301 | Đăng nhập thất bại (4625/4771) | 5 | eventID 4625 hoặc 4771 | T1110 | S7 |
| 100302 | Brute force xác thực miền | 10 | ≥ 5 lần 100301 trong 120 s, cùng `targetUserName` | T1110 | S7 |
| 100303 | Tài khoản bị khoá (4740) | 10 | eventID 4740 | T1110 | S7 |
| 100304 | Thêm thành viên nhóm đặc quyền | 12 | 4728/4732/4756 + nhóm ∈ {Domain Admins, Enterprise Admins, Administrators, Schema Admins} | T1098 | S8 |
| 100305 | Tạo tài khoản mới (4720) | 8 | eventID 4720 | T1136.002 | S8 |
| 100306 | Xoá Security log (1102) | 12 | eventID 1102 | T1070.001 | (phụ) |
| 100401 | Webhook gửi thành công tới SOAR | 3 | L9 status 2xx | — | C1 |
| 100402 | Vùng lab cố tới dải tailnet / mạng NAT egress | 12 | 100200 + dstip ∈ {`100.64.0.0/10`, `${NAT_VMNET_CIDR}`} (P15) | T1048 | C3 |
| 100403 | Wazuh API: đăng nhập thất bại | 8 | L7 status 401 (ghi user + srcip) | T1110 | C2 |
| 100404 | Indexer: đăng nhập thất bại | 8 | L8 `FAILED_LOGIN` (ghi user + `remote_address`) | T1110 | C2 |
| 100405 | Gửi webhook thất bại | 7 | L9 lỗi sau 3 lần thử | — | C1 (edge) |
| 100406 | Truy cập hợp lệ qua kênh: tài khoản SOAR từ tailnet — **DEFERRED (T083); tài khoản thực tế `soar`** | 3 | L7/L8 + user ∈ {`soar_ro`, `soar_reader`} + srcip ∈ `100.64.0.0/10` | — | C1 |
| 100407 | Tài khoản SOAR dùng từ nguồn **không thuộc tailnet** | 10 | L7/L8 + user ∈ {`soar_ro`, `soar_reader`} + srcip ∉ `100.64.0.0/10` (vd. `10.10.40.x`, `127.0.0.1`) | T1078 | C2 |
| 100408 | Truy cập qua kênh bị ACL tailnet chặn *(best-effort)* | 8 | L10 dòng `Drop:` có nguồn ∈ `100.64.0.0/10` | T1046 | C2 |
| 100409 | Tài khoản **không phải SOAR** đăng nhập từ tailnet (vd. `admin`, `wazuh-wui`) | 12 | L7/L8 xác thực thành công + srcip ∈ `100.64.0.0/10` + user ∉ {`soar_ro`, `soar_reader`} | T1078 | C2 |
| 100410 | `wazuh01`: outbound không phải Tailscale bị chặn trên NIC NAT | 10 | L11 prefix `[UFW EGRESS BLOCK]`, `OUT=${WAZUH_NAT_IFACE}` | T1048 | C4 |
| 100411 | `wazuh01`: cấu hình egress/forwarding/Tailscale bị sửa | 12 | L12 thay đổi trong `/etc/ufw/`, `/etc/sysctl.d/`, `/etc/default/tailscaled`, unit override của `tailscaled` (không theo dõi `tailscaled.state` — file này đổi thường xuyên; prefs Tailscale được `egress-check.sh` kiểm thay thế) | T1562.004 | C4 |
| 100412 | Lưu lượng tailnet tới cổng không được phép trên `wazuh01` (lớp `ufw` chặn — dấu hiệu ACL sai lệch) | 10 | L11 `[UFW BLOCK]` + `IN=tailscale0` | T1046 | C2 |

> **Thay đổi (2026-11-26) — bảng rule ĐANG CHẠY** (`configs/wazuh/rules/*.xml`; bảng trên là thiết kế gốc, giữ để đối chiếu).
> Mỗi loại tấn công một rule; 100105–100108 (S3), 100102/100104 (detect-only), 100302/100303/100306 và toàn bộ 1004xx
> **DEFERRED** (T036, T074 bản gọn, T083, T086). Webhook đẩy alert **level ≥ 10** (không phải 8).

| Rule | Level | Điều kiện thực tế | Kịch bản |
|---|---|---|---|
| 100101 | 10 | ModSecurity (Apache error log, if_sid 30401) CRS 942xxx — WAF phát hiện SQLi | S1 |
| 100103 | 10 | WAF phát hiện XSS — match theo `id "941` (CRS rule id 941xxx thật), **không** còn match chuỗi "XSS" tự do (đã vá 2026-12-06, loại FP từ dòng anomaly-score/payload echo — evidence/raw/s1-s2-crossfire-root-cause-20261206.txt) | S2 |
| 100110 | 10 | ModSecurity chặn 403 (if_sid 30411) | S1, S2 |
| 100119 | 3 | một POST `/login.php` | (gốc của S4) |
| 100120 | 10 | ≥ 10 lần 100119 / 60 s, cùng IP | S4 |
| 100200 | 3 | fw01 filterlog block | (gốc) |
| 100201 | 10 | ≥ 15 lần 100200 / 60 s cùng IP, **chỉ nguồn WAN-sim `10.10.10.0/24`** | S5 |
| 100202 | 10 | WAN → Internal bị chặn; dedup per-source: `if_matched_sid=100200` + `frequency=10`/`timeframe=120` + `same_source_ip`, **bỏ** `ignore` (đã vá 2026-12-06, dedup theo từng nguồn — evidence/raw/s6-dedup-fix-20261206.txt) | S6 |
| 100203 | 10 | WAN → SOC bị chặn; dedup per-source như 100202 (đã vá 2026-12-06 — evidence/raw/s6-dedup-fix-20261206.txt) | S6 |
| 100204 | 10 | DMZ → Internal bị chặn (P05); dedup per-source như 100202 (đã vá 2026-12-06 — evidence/raw/s6-dedup-fix-20261206.txt) | S6 |
| 100205 | 10 | DMZ → SOC bị chặn; dedup per-source như 100202 (đã vá 2026-12-06 — evidence/raw/s6-dedup-fix-20261206.txt) | S6 |
| 100206 | 10 | Internal → SOC bị chặn; dedup per-source như 100202 (đã vá 2026-12-06 — evidence/raw/s6-dedup-fix-20261206.txt) | S6 |
| 100301 | 10 | ≥ 8 sự kiện 4625 / 120 s trên dc01, gom theo `same_field=win.eventdata.ipAddress` (không dùng `same_source_ip` vì `data.srcip` không populate cho 4625 qua eventchannel) (đã vá 2026-12-06 — evidence/raw/s7-samefield-fix-20261206.txt) | S7 |
| 100304 | 12 | 4728/4732/4756 + `win.eventdata.targetUserName` match anchor từng tên `^Domain Admins$|^Enterprise Admins$|^Administrators$|^Schema Admins$` (**không** còn khớp chuỗi con kiểu "Hyper-V Administrators") (đã vá 2026-12-07 — evidence/raw/s8-privgroup-audit-20261207.txt) | S8 |
| 100305 | 10 | 4720 tạo user | S8 |

**Validation**: mỗi rule có ít nhất một dòng log mẫu trong `tests/logtest/<rule-id>.log` chạy qua
`wazuh-logtest`. Ngưỡng webhook mặc định 8 → các rule ≥ 8 được đẩy; 100405 (7) không bị đẩy (tránh vòng lặp).

## 7. Attack scenario

| ID | Profile | Từ → tới | Hành động | Kết quả mong đợi | Rule | FR / SC |
|---|---|---|---|---|---|---|
| S1 | web | kali01@WAN → web01 | SQLi (thủ công + `sqlmap` giới hạn), ở cả `mode-block` và `mode-detect` | block: 403 + 100101; detect: 200 + 100102; nhiều request → 100110 | 100101/100102/100110 | FR-007–009, SC-001/002/004 |
| S2 | web | kali01@WAN → web01 | XSS phản xạ + lưu trữ | 100103/100104 | 100103/100104 | FR-007 |
| S3 | web | kali01@WAN → web01 | Command injection, path traversal | 100105–100108 | 10010x | FR-007 — **DEFERRED (S3 bỏ, 2026-11-26)** |
| S4 | web | kali01@WAN → web01 | `hydra` vào DVWA brute force | 100120 | 100120 | FR-007, US1-3 |
| S5 | web | kali01@WAN → DMZ, fw01 | `nmap` quét cổng | chỉ 80/443 mở; 100201 | 100201 | US2-2 |
| S6 | web | kali01@WAN → dc01/wazuh01; web01 → dc01 | kết nối trái phép | bị chặn; 100202, 100203 | 100202/100203 | FR-002/003, US2-1/3 |
| S7 | ad | kali01@Internal → dc01 | password spray/brute force SMB + Kerberos | 100301 → 100302 → 100303 | 10030x | FR-013, US3-1/2 |
| S8 | ad | kali01@Internal (thông tin đăng nhập đã lộ) → dc01 | tạo user + thêm vào Domain Admins | 100305, 100304 | 100304/100305 | US3-3 |
| C1 | integration | thiết bị `tag:soar` → `wazuh01` qua tailnet | gọi API, truy vấn Indexer (bằng tên MagicDNS, `--cacert`), nhận webhook của S1 | thành công; 100406 ghi đúng IP tailnet; webhook ≤ 60 s + 100401 | 100401/100406 | FR-022, FR-025b/d, SC-011, SC-013 |
| C2 | integration | thiết bị `tag:soar` → ngoài allowlist; sai mật khẩu; dùng `admin` | SSH/443/1514 của `wazuh01`; `10.10.40.254`, `10.10.20.10` (không có route); đăng nhập sai; đăng nhập `admin` qua tailnet | kết nối thất bại; `tests` của ACL PASS; 100403/100404; 100409; 100408/100412 nếu có | 100403/100404/100409 | FR-025b/d/f, US4-5/6 |
| C3 | mọi profile (kênh `on`) | web01 / kali01 → `100.64.x.x`, `${NAT_VMNET_CIDR}`, LAN | thử đi ra kênh và ra ngoài | chặn bởi P15/P02/P06; 100402 | 100402 | FR-025c, SC-009 |
| C4 | mọi profile (kênh `on`) | tiến trình khác `tailscaled` trên `wazuh01` | `curl -m5 https://example.com`, `apt-get update`; thử bật `ip_forward`, sửa `ufw` (rồi khôi phục) | bị chặn; 100410; 100411 | 100410/100411 | FR-025a/f, SC-009 |

> **Thay đổi (2026-11-26)**: **S3 bỏ**; S1 chỉ ở WAF chặn (không detect-only); S6 dùng 100202–100206; S7 chỉ brute force **SMB** (`netexec smb`, bỏ Kerberos) → 100301; S8 `net rpc` (user `it_admin` bị lộ) → 100305 + 100304. **DEFERRED**: C1–C4 (trừ smoke push/pull), mọi trạng thái `evidenced` — chỉ smoke 3/3, log gốc `evidence/raw/`.

**Trạng thái kịch bản**: `defined` → `scripted` → `passed` (rule xuất hiện ≤ 60 s) → `evidenced`.

## 8. Alert (dạng chuẩn trao cho SOAR/AI)

Trường cốt lõi, giống nhau ở pull và push (FR-022a): `id`, `timestamp`, `rule.id`, `rule.level`,
`rule.description`, `rule.groups`, `rule.mitre.id`, `agent.id`, `agent.name`, `manager.name`, `location`,
`data.srcip`, `data.dstip`, `data.dstport`, `data.url`, `full_log`, cùng các trường riêng của nguồn

> **Thay đổi (2026-11-26)**: webhook gửi **nguyên alert JSON** của Wazuh; khoá duy nhất `id` (= header `X-SOC-Alert-Id`). Mẫu thật: `docs/phu-luc/interface-tich-hop-soar.md` §4.
(`data.win.*`). Schema: [contracts/alert.schema.json](./contracts/alert.schema.json).

## 9. Evidence

| Trường | Mô tả |
|---|---|
| `scenario_id` | S1–S8, C1–C4, hoặc V-xx (quickstart) |
| `requirement_ids` | FR/SC liên quan |
| `timestamp_utc` | thời điểm bắt đầu |
| `pcap/` | pcap phía attacker (`kali01`) khi kịch bản cần chứng minh lưu lượng — thay cho log của `kali01` (miễn trừ constitution III) |
| `profile`, `waf_mode`, `integ_channel` | trạng thái lab; `integ_channel` thường là `on` ở mọi profile (constitution I yêu cầu ghi) |
| `commands.txt` | lệnh đã chạy |
| `alerts.json` | kết quả truy vấn Indexer theo rule ID + khoảng thời gian (đã redact) |
| `screenshots/` | dashboard, phản hồi WAF, Event Viewer… |
| `result` | pass / fail + ghi chú |

Đường dẫn: `evidence/<scenario_id>/<YYYYMMDD-HHMM>/`.

> **DEFERRED (không làm trong phạm vi này)**: bằng chứng chính thức theo bảng trên; smoke test chỉ lưu log gốc ở `evidence/raw/` (vd. `s1-s2-s4-x3-20261125.txt`).

## 10. Integration account

| Tài khoản | Hệ thống | Quyền | Bí mật |
|---|---|---|---|
| `soar_ro` | Wazuh API | role tuỳ chỉnh chỉ đọc (agent/rules/decoders/manager/cluster `:read`) | `${WAZUH_API_SOAR_PASSWORD}` |
| `soar_reader` | Wazuh Indexer | `soar_alerts_read`: read/search `wazuh-alerts-4.x-*` | `${INDEXER_SOAR_PASSWORD}` |
| thiết bị `tag:soar` | Tailscale | chỉ T01, T02 (ACL) | auth key có tag, dùng một lần, hết hạn ngắn: `${TS_SOAR_AUTHKEY}` (gửi riêng) |
| `wazuh01` `tag:wazuh` | Tailscale | không quảng bá route; chỉ T03 (outbound webhook) | auth key `${TS_WAZUH_AUTHKEY}` (một lần, có tag); API token áp policy `${TS_API_TOKEN}` (dùng từ host quản trị, không lưu trên VM) |
| webhook | integration | HMAC secret dùng chung | `${SOAR_WEBHOOK_SECRET}` |

> **Thay đổi (2026-11-26)**: tài khoản thực tế: **`soar`** (Wazuh Indexer, role `soar_read`: read/search `wazuh-alerts-*`; ghi → 403; mật khẩu `${SOAR_API_PASSWORD}`) — **một** tài khoản dùng chung cho nhóm SOAR. Không có `soar_ro` (Wazuh API) và `soar_reader` (T081 DEFERRED). Thiết bị SOAR (`soar-virtual-machine`) vào tailnet bằng auth key gắn `tag:soar`. Webhook: `${SOAR_WEBHOOK_SECRET}`, header `X-SOC-*`.

## 11. Snapshot

| Trường | Ví dụ |
|---|---|
| `vm` | `web01` |
| `name` | `20-baseline` |
| `date` | 2026-12-01 |
| `state` | đã cài Nginx/ModSec/CRS/DVWA, agent enrolled, WAF `mode-block` |
| `changes` | so với `10-provisioned` |
| `nat_window` | mở 2026-11-30 09:12 – 09:40 UTC, gói đã cài |

> **Thay đổi (2026-11-26)**: snapshot thực tế `20-demo-ready` (cả 5 VM, tắt, không RAM, 2026-11-26); wazuh01 giữ `05-egress-hardened`, đã xoá `03-tailscale-joined`. Không có `10-provisioned`/`20-baseline`. Chi tiết: `docs/01-ky-thuat/snapshots/<vm>.md`.
