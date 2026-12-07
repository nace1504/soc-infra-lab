# Kiến trúc hạ tầng SOC — soc-infra-lab

> **Phạm vi tài liệu**: mô tả kiến trúc phần **hạ tầng SOC** của đồ án (firewall phân vùng, WAF + web,
> AD, SIEM Wazuh, máy tấn công, kênh tích hợp). Phần **SOAR/AI** (playbook, triage, phê duyệt) do **nhóm
> khác** phụ trách và **ngoài phạm vi** repo này.
>
> **Nguồn dữ liệu**: tổng hợp từ `specs/001-soc-infra-lab/` (spec + contracts), `docs/phu-luc/nhat-ky-quyet-dinh.md`,
> `docs/phu-luc/snapshot-he-thong.md`, `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`, `configs/` và `docs/phu-luc/phien-ban-va-tien-do.md`. Mọi IP/tên/rule/phiên bản dưới đây
> lấy trực tiếp từ repo. **Địa chỉ/tên tailnet thật đã thay bằng placeholder** (`<WAZUH_TAILNET_IP>`,
> `<SOAR_TAILNET_IP>`, `<WAZUH_TAILNET_FQDN>`, `<TS_TAILNET>`) vì repo sẽ công khai.

---

## 1. Tổng quan

### 1.1 Mục tiêu

Lab mô phỏng một mạng doanh nghiệp thu nhỏ trên VMware Workstation (host Windows, 16 GB RAM / 8 luồng) để
chứng minh chuỗi **"tấn công → phòng thủ → phát hiện → phản ứng"** đầu-cuối, và để cung cấp một môi trường
ổn định cho nhóm SOAR/AI tích hợp. Bốn vùng mạng tách biệt qua một firewall OPNsense, một web server có WAF
trong DMZ, một domain controller AD trong Internal, một SIEM Wazuh trong SOC/Mgmt, và một máy tấn công Kali
ở vùng WAN-sim.

Phạm vi thực thi theo **"chế độ nhanh tối giản"** (quyết định 2026-11-26, `docs/phu-luc/nhat-ky-quyet-dinh.md`): **7 kịch bản**
S1, S2, S4, S5, S6, S7, S8 (**bỏ S3** — xem §7); mỗi kịch bản smoke test 3/3 có alert tới nhóm SOAR. Nhiều
hạng mục nghiệm thu/đo lường chính thức được đánh dấu DEFERRED trong `specs/.../spec.md` và `tasks.md`.

### 1.2 Vai trò trong đồ án nhóm

| Nhóm | Trách nhiệm | Ranh giới |
|---|---|---|
| **Hạ tầng (repo này)** | 4 vùng mạng + firewall, WAF/web, AD, Wazuh (rule/alert), máy tấn công, kênh tích hợp (Tailscale trên `wazuh01`), tài liệu interface | Chỉ chịu trách nhiệm phía `wazuh01` của kênh và ACL tailnet |
| **SOAR/AI (nhóm khác)** | Nhận alert (webhook/pull), triage, gọi Active Response API, phê duyệt (human-in-the-loop) | Tự dựng máy + endpoint webhook; chạy trên máy riêng, nối qua tailnet |

### 1.3 Phiên bản phần mềm đã pin (`docs/phu-luc/phien-ban-va-tien-do.md`)

| Thành phần | Máy | Phiên bản |
|---|---|---|
| VMware Workstation Pro | host | 17.6.4 build-24832109 |
| OPNsense (FreeBSD 15.1-RELEASE-p1) | fw01 | **26.7** (amd64) |
| Ubuntu Server | wazuh01 | 22.04 LTS (jammy), kernel 5.15.0-119 |
| Wazuh indexer + manager + dashboard + Filebeat | wazuh01 | **4.14.11-1** (filebeat 7.10.2-2), all-in-one |
| Tailscale | wazuh01 | **1.104.7** (`apt-mark hold`) |
| Ubuntu Server + Nginx/Apache mod_security2 2.9.5 + OWASP CRS 3.3.2 + DVWA | web01 | 22.04.5 LTS |
| Windows Server (AD DS, `corp.internal`) | dc01 | 2022 Standard **Evaluation**, build 20348.587 |
| Kali Linux (máy tấn công) | kali01 | Rolling **2024.4**, kernel 6.11.2 |

---

## 2. Sơ đồ mạng

Bốn vùng là các mạng VMware **host-only, không host virtual adapter, DHCP tắt** (= L2 cô lập hoàn toàn: host
không có IP trên đó nên mọi lưu lượng giữa các vùng **bắt buộc đi qua `fw01`** — `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`,
research R-03). Riêng VMnet5 (SOC/Mgmt) giữ host adapter `10.10.40.1` để quản trị. `wazuh01` có thêm một NIC
NAT (VMnet8) **chỉ** dành cho Tailscale ra ngoài.

```mermaid
graph TB
    subgraph WAN["WAN-sim — VMnet2 10.10.10.0/24"]
        KALI["kali01 (Kali 2024.4)<br/>attacker — eth0 10.10.10.66<br/>KHÔNG gửi log (miễn trừ)"]
    end
    subgraph DMZ["DMZ — VMnet3 10.10.20.0/24"]
        WEB["web01 (Ubuntu 22.04)<br/>Nginx :80 → Apache mod_security2+CRS+DVWA<br/>Wazuh agent 001 — ens32 10.10.20.10"]
    end
    subgraph INT["Internal — VMnet4 10.10.30.0/24"]
        DC["dc01 (Win Server 2022)<br/>AD DS corp.internal<br/>Wazuh agent 002 — 10.10.30.10"]
        KALI2["kali01 eth2 10.10.30.66<br/>(chỉ profile ad, S7/S8)"]
    end
    subgraph SOC["SOC/Mgmt — VMnet5 10.10.40.0/24"]
        WAZUH["wazuh01 (Ubuntu 22.04)<br/>Wazuh 4.14.11 all-in-one<br/>+ Tailscale tag:wazuh<br/>ens32 10.10.40.10"]
        HOST["host adapter 10.10.40.1<br/>(quản trị)"]
    end
    FW["fw01 — OPNsense 26.7<br/>em0 .10.254 | em1 .20.254 | em2 .30.254 | em3 .40.254"]

    KALI --- FW
    WEB --- FW
    DC --- FW
    KALI2 --- FW
    WAZUH --- FW
    HOST --- FW
    WAZUH -. "NIC NAT VMnet8 192.168.111.10<br/>(chỉ tiến trình tailscaled)" .-> TS(["Tailnet / Internet host"])
```

**Bảng địa chỉ** (MAC tĩnh quy ước `00:50:56:0A:<VM>:<VMnet>`):

| Vùng | VMnet | Subnet | fw01 (gateway) | Máy trong vùng |
|---|---|---|---|---|
| WAN-sim | VMnet2 | 10.10.10.0/24 | `em0` 10.10.10.254 | kali01 `eth0` 10.10.10.66 |
| DMZ | VMnet3 | 10.10.20.0/24 | `em1` 10.10.20.254 | web01 `ens32` 10.10.20.10 |
| Internal | VMnet4 | 10.10.30.0/24 | `em2` 10.10.30.254 | dc01 10.10.30.10; kali01 `eth2` 10.10.30.66 (chỉ profile `ad`) |
| SOC/Mgmt | VMnet5 | 10.10.40.0/24 | `em3` 10.10.40.254 | wazuh01 `ens32` 10.10.40.10; host 10.10.40.1 |
| NAT egress | VMnet8 | 192.168.111.0/24 | — (NAT của VMware) | wazuh01 `ens33` 192.168.111.10 (chỉ Tailscale) |

**Vai trò từng VM**:

- **fw01** — OPNsense 26.7, router + firewall cho cả 4 vùng (1 vCPU / 2 GB). 4 NIC `em0..em3`. Gửi `filterlog`
  qua syslog TCP 514 về wazuh01.
- **web01** — DMZ (1 vCPU / 2 GB). Nginx `:80` → Apache `127.0.0.1:8080` với **mod_security2 2.9.5 + OWASP
  CRS 3.3.2** (WAF) đứng trước **DVWA** (MariaDB). Wazuh **agent id 001**; thu Nginx access.log, Apache
  error.log (dòng ModSecurity) + access.log.
- **dc01** — Internal (2 vCPU / 3 GB). AD DS miền `corp.internal`, 3 user mẫu (alice, bob, carol) + `it_admin`.
  Wazuh **agent id 002**; audit event 4625/4720/4728/4732, kênh Security (bỏ Sysmon).
- **wazuh01** — SOC/Mgmt (2 vCPU / 4 GB). **Wazuh 4.14.11 all-in-one** (indexer heap 1 g, manager, dashboard),
  ISM giữ 30 ngày. Là **VM duy nhất ra ngoài host**, qua NIC NAT riêng chỉ cho tiến trình `tailscaled`
  (`tag:wazuh`).
- **kali01** — WAN-sim attacker (2 vCPU / 2 GB), Kali 2024.4. **Dual-homed** `eth0` (WAN) + `eth2` (Internal,
  chỉ bật ở profile `ad`), `ip_forward=0` nên không định tuyến giữa hai vùng. **Miễn trừ** gửi log Wazuh
  (constitution III): bằng chứng phía attacker là output + pcap thủ công trong `evidence/`.

**Run profile** (host chỉ ~13,7 GB khả dụng → không chạy 5 VM cùng lúc, `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-26):
`web` = fw01 + wazuh01 + web01 + kali01 (S1–S6); `ad` = fw01 + wazuh01 + dc01 + kali01 (S7/S8); `integration`
= như `web` nhưng có thiết bị nhóm SOAR tham gia. fw01 + wazuh01 có mặt ở mọi profile.

---

## 3. Phân vùng firewall (zoning)

Chính sách **default deny** giữa các vùng; chỉ mở đúng các luồng trong ma trận. Rule tạo trên OPNsense GUI,
mỗi interface kết thúc bằng một rule block-all có log. Ma trận đầy đủ (P01–P15 ↔ UUID ↔ pf#) và bằng chứng:
`docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`.

| Mã | Chiều | Nguồn → Đích : Dịch vụ | Hành động | Log |
|---|---|---|---|---|
| **P01** | WAN → DMZ | any → web01 : TCP 80, 443 | pass | ✔ |
| **P02** | WAN | any → any | **block** | ✔ |
| **P03** | DMZ → SOC | web01 → wazuh01 : TCP 1514, 1515 (agent) | pass | — |
| **P04** | DMZ | DMZ → fw01 : **UDP** 53, 123 (DNS/NTP) | pass | — |
| **P05** | DMZ → Internal | web01 → Internal | **block** | ✔ |
| **P06** | DMZ | any → any | **block** | ✔ |
| **P07** | Internal → SOC | dc01 → wazuh01 : TCP 1514, 1515 (agent) | pass | — |
| **P08** | Internal | Internal → fw01 : UDP 123 (NTP) | pass | — |
| **P09** | Internal | any → any | **block** | ✔ |
| **P10** | SOC | host quản trị → DMZ/Internal : TCP 22, 3389, 5985 | pass | ✔ |
| **P10k** | SOC | host quản trị → kali01 : TCP 22 | pass | ✔ |
| **P11** | SOC | host quản trị → fw01 : TCP 443, 22 (quản trị GUI/SSH) | pass | ✔ |
| **P12** | SOC | wazuh01 → fw01 : UDP 53, 123 | pass | — |
| **P13** | SOC | any → any | **block** | ✔ |
| **P14** | fw01 tự gửi | fw01 → wazuh01 : TCP 514 (syslog) | pass | — |
| **P15** | WAN/DMZ/Internal (floating, quick) | any → `TAILNET` và `NAT_VMNET` | **block** | ✔ |

**Ý nghĩa bảo mật chính**:
- WAN chỉ chạm được web công khai qua WAF (P01); mọi thứ khác từ WAN bị chặn (P02).
- DMZ **không** khởi tạo được vào Internal (P05) và bị cô lập (P06) — cô lập DVWA khi bị chiếm.
- Chỉ luồng agent (1514/1515) và DNS/NTP cần thiết tới SOC; `wazuh01` được bảo vệ bởi P13 block-all.
- **P15 floating quick** đứng trước mọi rule: chặn + log mọi nỗ lực từ WAN/DMZ/Internal chạm tới **dải
  tailnet** hoặc **mạng NAT VMnet8** — thực thi FR-025c (các vùng không được chạm kênh tích hợp).
- IPv6 tắt; anti-lockout, "Default allow LAN" và Source NAT đã tắt.

---

## 4. SIEM — Wazuh

### 4.1 Nguồn log

| Nguồn | Agent / đường | Nội dung |
|---|---|---|
| fw01 (OPNsense) | syslog TCP 514 (P14) → decoder `pf` | `filterlog` (action, srcip, dstip, dstport, protocol, UUID rule) |
| web01 | agent 001 | Nginx access.log; Apache error.log (dòng ModSecurity CRS) + access.log |
| dc01 | agent 002 | Windows Security eventchannel (4625/4720/4728/4732) |
| Active Response | agent 001/002, `active-responses.log`, decoder `ar_log_json` | kết quả chặn/gỡ IP |

Pull đối soát: Wazuh **Indexer** (TCP 9200, index `wazuh-alerts-*`). Alert đẩy webhook khi `rule.level ≥ 10`.

### 4.2 Rule tùy chỉnh trong repo (`configs/wazuh/rules/`)

| Rule | Level | Kịch bản / ý nghĩa | Rule cha (built-in) |
|---|---|---|---|
| **100101** | 10 | S1 — SQLi vào DVWA bị WAF phát hiện (CRS 942xxx) | 30401 (modsecurity) |
| **100103** | 10 | S2 — XSS bị WAF phát hiện (CRS 941xxx) | 30401 |
| **100110** | 10 | WAF chặn request (ModSecurity 403) — kèm S1/S2 (S4 trên lý thuyết, chưa quan sát 403) | 30411 |
| **100119** | 3 | một POST `/login.php` (đơn lẻ) | accesslog |
| **100120** | 10 | S4 — brute force đăng nhập: ≥ 10 POST `/login.php` / 60 s cùng IP | 100119 |
| **100200** | 3 | fw01 chặn một kết nối (gốc cho S5/S6) | 87701 (pf) |
| **100201** | 10 | S5 — quét cổng: ≥ 15 lần bị chặn / 60 s, **chỉ nguồn WAN-sim** 10.10.10.0/24 | 100200 |
| **100202** | 10 | S6 — WAN → Internal bị chặn | 100200 |
| **100203** | 10 | S6 — WAN → SOC bị chặn | 100200 |
| **100204** | 10 | S6 — DMZ → Internal bị chặn (P05) | 100200 |
| **100205** | 10 | S6 — DMZ → SOC bị chặn | 100200 |
| **100206** | 10 | S6 — Internal → SOC bị chặn | 100200 |
| **100301** | 10 | S7 — brute force SMB vào dc01: ≥ 8 lần 4625 / 120 s | 60122 (4625) |
| **100304** | 12 | S8 — thêm thành viên nhóm đặc quyền (4728/4732/4756) | windows_security |
| **100305** | 10 | S8 — tạo user AD mới (4720) | windows_security |
| **100150** | 3 | Active Response thất bại — không đọc được `srcip` | 650 |
| **100151** | 3 | dc01/netsh — Host **Blocked** (tương đương 651) | 657 |
| **100152** | 3 | dc01/netsh — Host **Unblocked** (tương đương 652) | 657 |

Rule **built-in** của Wazuh được dùng trực tiếp cho web01/Linux Active Response: **651** (firewall-drop chặn),
**652** (gỡ), **657** (AR chung — là cha của 100151/100152), **650** (parent "Active Response JSON Messages
Grouped", decoder `ar_log_json`).

### 4.3 Kịch bản phát hiện (7 kịch bản, `tests/kali01/scenarios.sh`)

| KB | Mô tả | Alert |
|---|---|---|
| S1 | SQL injection vào DVWA | 100101 (+100110 khi chặn) |
| S2 | XSS vào DVWA | 100103 (+100110) |
| S4 | Brute force đăng nhập DVWA | 100120 |
| S5 | Quét cổng từ WAN-sim | 100201 |
| S6 | Truy cập vùng bị cấm | 100202–100206 |
| S7 | Brute force SMB trên AD | 100301 |
| S8 | Tạo user + thêm Domain Admins (`net rpc`, SAMR, bằng `it_admin`) | 100305, 100304 |

> **S3 (command injection) đã bỏ** — xem §7.

---

## 5. Tích hợp SOAR/AI

Hai cơ chế: **push** (webhook — luồng chính) và **pull** (Indexer — đối soát); thêm **Active Response API**
để SOAR ra lệnh chặn IP. Bản đang chạy: `docs/phu-luc/interface-tich-hop-soar.md` + các contract trong
`specs/001-soc-infra-lab/contracts/`.

### 5.1 Webhook push (`contracts/webhook.md`, `custom-socwebhook.py`)

- **Gửi**: `POST` tới `SOAR_WEBHOOK_URL` = `https://<SOAR_TAILNET_IP>/api/webhook/wazuh` (HTTPS **cổng 443**),
  khi `rule.level ≥ 10`. Body bọc `{"source":"wazuh","source_mode":"live","alert":{<alert Wazuh>}}`.
- **TLS**: `custom-socwebhook.py` chỉ tin **CA riêng** (`SOAR_WEBHOOK_CA` → `/var/ossec/etc/soar-webhook-ca.pem`),
  kiểm SAN theo host, TLS ≥ 1.2, **không bao giờ tắt verify**; thiếu CA → không gửi; lỗi chứng chỉ → không retry.
- **HMAC / header**: `X-SOC-Signature: sha256=<hex>` (HMAC-SHA256 trên **đúng bytes body đã gửi**, khoá
  `SOAR_WEBHOOK_SECRET`); `X-SOC-Signature-V2: <hex trần>` = HMAC-SHA256(secret, `"<X-SOC-Timestamp>" + "." + body`)
  (W-05, gửi song song V1); `X-SOC-Webhook-Key: <SOAR_WEBHOOK_SECRET>`; `X-SOC-Timestamp`, `X-SOC-Alert-Id`,
  `X-SOC-Rule-Id`; `User-Agent: soc-lab-wazuh-webhook/1`. Bên nhận kiểm **cả** `X-SOC-Webhook-Key` **và** chữ ký
  (constant-time); thiếu/sai → 401.
- **Retry**: lỗi mạng, **429** hoặc 5xx → thử lại (2/4/8 s); 4xx khác (gồm 401) không thử lại. Lỗi gửi ghi
  `/var/ossec/logs/integrations.log`; alert vẫn còn trong Indexer để pull (FR-022b).

### 5.2 Pull đối soát (`contracts/pull-api.md`)

Nhóm SOAR dùng **một tài khoản dùng chung** `soar` (user Indexer, role `soar_read`): đọc `wazuh-alerts-*` →
200, ghi → 403. **Không** cấp tài khoản Wazuh API cho pull, **không** RBAC cho pull (T081 DEFERRED).

### 5.3 Active Response API (`contracts/active-response-api.md`, contract **v1.1.0**, 2026-12-01)

SOAR gọi Wazuh API `:55000` để chặn một IP, bằng tài khoản **`soar_response`** (RBAC `rbac_mode=white`, chỉ
`active-response:command` + `agent:read` trên `agent:id:001` và `002`).

| Agent | OS | `command` | Cơ chế chặn | Alert chặn / gỡ / lỗi |
|---|---|---|---|---|
| web01 (001) | Ubuntu | `firewall-drop` | iptables `INPUT`+`FORWARD` DROP (chiều vào) | **651 / 652 / 100150** |
| dc01 (002) | Windows | `netsh` | Windows Firewall 2 rule (In + Out), Block | **100151 / 100152 / 100150** |

- IP **phải** ở `alert.data.srcip`; để sai chỗ → không chặn + sinh 100150. Luôn truyền `agents_list` (mỗi lần
  một agent). URL kiểm bằng `root-ca.pem` (SHA-256 `1C:48:2D:F7:1F:2B:B2:5D:2B:88:05:8F:FF:31:97:E2:CC:52:EA:A3:FC:97:6A:3A:6D:0E:EF:FB:AE:72:B9:65`), **không** dùng `-k`.
- **Auto-unblock**: Wazuh **tự gỡ sau 900 s = 15 phút** (`<active-response>` không có `<level>/<rules_id>`
  → chỉ chạy khi gọi API); hết giờ → 652 (web01) / 100152 (dc01). Gọi trùng khi đang chặn → `check_keys` →
  `abort`, không tạo rule trùng, **đặt lại đồng hồ 900 s**.
- **ADR-63 (2026-12-03, phía SOAR)**: phạm vi AR mở rộng `SOAR_EDR_RULE_IDS = 100101, 100103, 100110, 100120,
  100301`; timeout luôn 900 s; trigger bằng API từ SOAR.

### 5.4 Four-Eyes (phê duyệt hai người)

Four-Eyes / human-in-the-loop là cơ chế **phía SOAR/AI** (nhóm khác) quyết định trước khi gọi Active Response;
repo hạ tầng **chỉ** cung cấp API chặn/gỡ (§5.3) và **không** triển khai luồng phê duyệt.

> Four-Eyes được backend-enforce ở phía SOAR (không phải UI): kiểm tra `requested_by != approver_id` cả trong code
> (`soar/approval_store.py`) lẫn DB CHECK constraint `ck_soar_approvals_four_eyes`. Có bộ test riêng
> (`tests/test_mission4n32_four_eyes_e2e.py`). Ngoài ra có cơ chế Break-Glass khẩn cấp (TTL 15 phút, role
> `BREAK_GLASS_SUPERUSER` riêng, audit log riêng) cho tình huống cần bỏ qua quy trình bình thường.
> **Nguồn**: `README.md` + `docs/security/SECURITY.md` + `soar/approval_store.py` của repo SOC-AIsoar-HybridRAG
> (Quang), branch `release/2026-11-28-baseline` — tài liệu/code công khai, **CHƯA tự kiểm chứng bằng diễn tập thật
> từ phía lab hạ tầng**.

---

## 6. Kênh kết nối liên nhóm — Tailscale

Kênh là đường **duy nhất** nối lab với ngoài host (constitution nguyên tắc I). Tailscale chạy **ngay trong VM
`wazuh01`** (`tag:wazuh`), qua NIC NAT riêng; không subnet router, không relay, không quảng bá route. Chi tiết:
`specs/.../contracts/integration-channel.md`, `configs/tailscale/`.

### 6.1 Lý do chọn Tailscale (so với phương án VPN khác)

Qua các vòng làm rõ trong `spec.md` (Clarifications), phương án tiến hoá: **WireGuard trên OPNsense + NIC
bridged + port-forward** → **Tailscale subnet router trên host** → **Tailscale trong VM `wazuh01`** (bản chốt,
constitution v3.0.0/v4.0.0). Lý do:

- **Least privilege & cô lập**: đặt trong `wazuh01` cho phép ép **một** VM ra ngoài, chặn mọi outbound khác
  bằng `ufw` theo cgroup `tailscaled`, `ip_forward=0` — không VM nào khác dùng được kênh, bỏ hẳn NIC bridged
  và port-forward trên host/OPNsense.
- **ACL default-deny có kiểm thử**: tailnet ACL (`policy.hujson`) chỉ cho đúng 3 luồng, có khối `tests`
  accept/deny.
- **Mesh + MagicDNS**: `wazuh01` và thiết bị SOAR nói chuyện trực tiếp (mã hoá đầu-cuối), không mở cổng public.
- **Gói Free đủ dùng**: không giả định tính năng trả phí (vd network flow logs).

### 6.2 Ba luồng được phép (mọi thứ khác bị từ chối ở cả ACL tailnet lẫn `ufw` của `wazuh01`)

| # | Chiều | Nguồn → Đích | Cổng | Mục đích |
|---|---|---|---|---|
| T01 | SOAR → lab | `tag:soar` → `tag:wazuh` | TCP 55000 | Wazuh API (dùng cho Active Response) |
| T02 | SOAR → lab | `tag:soar` → `tag:wazuh` | TCP 9200 | Wazuh Indexer read-only (pull) |
| T03 | lab → SOAR | `tag:wazuh` → `tag:soar` | TCP 443 | Webhook push (HTTPS) |

### 6.3 Biện pháp bù trên `wazuh01` (`egress-check.sh` PASS)

NIC NAT `wazuh01/ethernet1` **tự nối khi bật** (`startConnected=TRUE`, ngoại lệ có chủ đích cho chế độ ổn
định). Bù bằng: egress `ufw` chỉ cho `tailscaled` (theo cgroup) ra `tailscale0` tới dải tailnet (tcp 443, +
DNS MagicDNS); vào `tailscale0` chỉ 55000/9200; `net.ipv4.ip_forward=0`; Tailscale `--netfilter-mode=off`,
không nhận route, không exit node.

### 6.4 Đã redact dữ liệu tailnet thật

Tên/IP tailnet thật **không** nằm trong repo (đã thay bằng `<TS_TAILNET>`, `<WAZUH_TAILNET_IP>`,
`<SOAR_TAILNET_IP>`, `<WAZUH_TAILNET_FQDN>`; lịch sử git đã được rewrite và quét bằng gitleaks — `.gitignore`,
`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-28). Dải CGNAT `100.64.0.0/10` và MagicDNS `100.100.100.100` là hằng số công khai
của Tailscale.

---

## 7. Giới hạn / phạm vi đã cắt

Theo quyết định **2026-11-26** (`docs/phu-luc/nhat-ky-quyet-dinh.md`) chuyển sang "chế độ nhanh tối giản" vì **thời hạn đồ án**,
ưu tiên một hệ thống chạy được cho nhóm SOAR/AI:

- **Bỏ kịch bản S3 (command injection)**: danh mục còn **7 kịch bản** (S1, S2, S4–S8). Vì vậy WAF không có rule
  Wazuh cho command injection / path traversal (FR-007 ghi chú); task S3 trong T054/T057 DEFERRED.
- **WAF**: dùng Apache `mod_security2` + OWASP **CRS 3.3.2 mặc định** (vì Ubuntu 22.04 không có gói ModSecurity
  cho Nginx), **không** tinh chỉnh, **không** chuyển chế độ detect-only, **không** thiết kế/kiểm fail-closed
  riêng (T056/T058/T059 DEFERRED).
- **AD gọn**: `corp.internal`, 3 user + `it_admin`, audit chỉ 4625/4720/4728/4732 (bỏ Sysmon, bỏ alert khoá
  tài khoản 4740).
- **Interface**: một tài khoản `soar` dùng chung (role `soar_read`); không tài khoản Wazuh API cho pull, không
  RBAC pull (T081). Pull **chỉ** qua Indexer.
- **Bằng chứng/nghiệm thu**: smoke test 3/3, log gốc ở `evidence/raw/`; nhiều SC-0xx đo lường (≥ 95%, < 60 s,
  khôi phục < 30 phút…) và kiểm thử ACL tự động / drift (T006, T078–T080) **DEFERRED**.
- **Đồng bộ thời gian**: chưa có chrony/NTP đồng bộ hoàn chỉnh cho mọi VM (T037/T102/T108 DEFERRED); đã ghi
  nhận và xử lý thủ công sự cố lệch giờ fw01 sau khi host ngủ (`docs/06-van-hanh/huong-dan-van-hanh.md`,
  `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-02).

> Danh sách DEFERRED đầy đủ và lý do từng mục: `specs/001-soc-infra-lab/spec.md`, `.../tasks.md` và
> `docs/phu-luc/phien-ban-va-tien-do.md`.

---

*Tài liệu này mô tả trạng thái hạ tầng tới commit gần nhất; các quyết định kiến trúc chính thức được ghi tại
`docs/phu-luc/nhat-ky-quyet-dinh.md`. Tiến trình thực hiện: `docs/phu-luc/phien-ban-va-tien-do.md`.*
