# Low-Level Design (LLD) — soc-infra-lab
2026-12-06 · Phiên bản 1.0 — phụ lục đồ án tốt nghiệp

> **Phạm vi**: tài liệu thiết kế chi tiết nhất trong bộ — mô tả đủ để một kỹ sư khác dựng lại y hệt hệ thống
> phát hiện (detection) của lab: phân vùng firewall, nguồn log, rule Wazuh tùy chỉnh (trích nguyên văn XML),
> quá trình debug detection engineering (case study), và hợp đồng tích hợp SOAR.
>
> **Nguồn sự thật**: mọi XML, số liệu test, UUID, config trong tài liệu này được trích nguyên văn từ file thật
> trong repo (`configs/wazuh/rules/*.xml`, `docs/01-ky-thuat/architecture.md`, `docs/01-ky-thuat/network/policy-matrix.md`,
> `specs/001-soc-infra-lab/data-model.md`, `specs/001-soc-infra-lab/contracts/`, `docs/01-ky-thuat/decisions.md`,
> `evidence/raw/`). Địa chỉ/tên tailnet thật đã redact bằng placeholder (`<WAZUH_TAILNET_IP>`,
> `<SOAR_TAILNET_IP>`, `<WAZUH_TAILNET_FQDN>`).

## Mục lục

1. [Chi tiết phân vùng firewall (zoning)](#1-chi-tiết-phân-vùng-firewall-zoning)
2. [Chi tiết nguồn log (L1–L12)](#2-chi-tiết-nguồn-log-l1l12)
3. [Chi tiết rule Wazuh tùy chỉnh (trích nguyên văn XML)](#3-chi-tiết-rule-wazuh-tùy-chỉnh-trích-nguyên-văn-xml)
4. [Case study kỹ thuật — quá trình debug detection](#4-case-study-kỹ-thuật--quá-trình-debug-detection)
5. [Hợp đồng tích hợp SOAR](#5-hợp-đồng-tích-hợp-soar)

---

## 1. Chi tiết phân vùng firewall (zoning)

Chính sách **default deny** giữa bốn vùng; chỉ mở đúng các luồng trong ma trận. Rule tạo trên GUI OPNsense 26.7,
mỗi interface kết thúc bằng một rule block-all có log. Bốn vùng là các mạng VMware **host-only, không host
virtual adapter, DHCP tắt** (L2 cô lập hoàn toàn: mọi lưu lượng giữa các vùng bắt buộc đi qua `fw01`).

### 1.1 Bảng P01–P15 (nguồn: `docs/01-ky-thuat/architecture.md` §3)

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

**Ý nghĩa bảo mật chính** (architecture.md §3):

- WAN chỉ chạm được web công khai qua WAF (P01); mọi thứ khác từ WAN bị chặn (P02).
- DMZ **không** khởi tạo được vào Internal (P05) và bị cô lập (P06) — cô lập DVWA khi bị chiếm.
- Chỉ luồng agent (1514/1515) và DNS/NTP cần thiết tới SOC; `wazuh01` được bảo vệ bởi P13 block-all.
- **P15 floating quick** đứng trước mọi rule: chặn + log mọi nỗ lực từ WAN/DMZ/Internal chạm tới **dải tailnet**
  hoặc **mạng NAT VMnet8** — thực thi FR-025c (các vùng không được chạm kênh tích hợp).
- IPv6 tắt; anti-lockout, "Default allow LAN" và Source NAT đã tắt.

### 1.2 Map UUID rule OPNsense GUI (nguồn: `docs/01-ky-thuat/network/policy-matrix.md`)

**Quan trọng cho Wazuh**: OPNsense 26.7 ghi **UUID của rule** vào trường label của `filterlog` (cột 4), không ghi
mô tả. Decoder/rule Wazuh phải map UUID → Pxx theo bảng dưới. UUID đổi nếu xóa và tạo lại rule → cập nhật bảng.
Đọc lại từ `config.xml` + `pfctl` ngày 2026-11-25 (`evidence/P3-fw01/20261125-1752/pf-rules.txt`).

| Mã | Interface (pf) | Hành động | Nguồn → Đích : Dịch vụ | UUID (label filterlog) | pf # |
|---|---|---|---|---|---|
| P15 | WAN, DMZ, INT (em0/em1/em2), floating, quick | block | any → `TAILNET` | `fcc50294-4252-4ae9-be18-26c313e01de6` | 25–27 |
| P15 | WAN, DMZ, INT, floating, quick | block | any → `NAT_VMNET` | `3d1577fe-6c59-40ed-80c8-6b6cc0782c66` | 28–30 |
| P11 | SOC (em3) | pass | `HOST_MGMT` → SOC address : TCP 443, 22 (`P_FWMGMT`) | `536060e7-0ff0-48fe-99e6-072b6a307b95` | 31–32 |
| P10 | SOC | pass | `HOST_MGMT` → `LAB_DMZ` : TCP 22, 3389, 5985 (`P_MGMT`) | `482c17b8-4a01-436f-80de-f1e8447ece4d` | 33–35 |
| P10 | SOC | pass | `HOST_MGMT` → `LAB_INT` : `P_MGMT` | `ed38f024-7d0e-45b7-a4d1-6582e3327b4f` | 36–38 |
| P10k | SOC | pass | `HOST_MGMT` → `KALI01` : TCP 22 | `0ebe1a9a-8b0f-48c4-a9c4-789fd87b5ca8` | 39 |
| P12 | SOC | pass | `WAZUH` → SOC address : UDP 53, 123 (`P_DNSNTP`) | `7199bd28-2752-48e7-b1c0-1e10f62094d0` | 40–41 |
| P13 | SOC | block | any → any | `9f8fafe0-37c7-42f6-9413-80f85b4d8bec` | 42 |
| P01 | WAN (em0) | pass | any → `WEB01` : TCP 80, 443 (`P_WEB`) | `ae058b51-8432-4f38-bef1-30e92ba71b4f` | 43–44 |
| P02 | WAN | block | any → any | `1a04871c-7d1c-44b3-b898-96731737a455` | 45 |
| P03 | DMZ (em1) | pass | `WEB01` → `WAZUH` : TCP 1514, 1515 (`P_AGENT`) | `a0522424-a620-4e5b-b451-e24c96489040` | 46–47 |
| P04 | DMZ | pass | `LAB_DMZ` → DMZ address : **UDP** 53, 123 (`P_DNSNTP`) | `bae6cf53-88cc-45ab-9d1d-30d36fadf1d9` | 48–49 |
| P05 | DMZ | block | `LAB_DMZ` → `LAB_INT` | `ceb6324c-e6f8-4193-9f93-f5bf24bf96d9` | 50 |
| P06 | DMZ | block | any → any | `14094d0e-2f2b-4a54-a2db-fb97d9c867af` | 51 |
| P07 | INT (em2) | pass | `DC01` → `WAZUH` : `P_AGENT` | `43f26d29-91e3-4dc4-91b7-c7f7b2b33cca` | 52–53 |
| P08 | INT | pass | `LAB_INT` → INT address : UDP 123 | `15271300-4bc0-41d8-8781-ceac1ef2d707` | 54 |
| P09 | INT | block | any → any | `2f442f0b-2cc0-4865-bcbd-7d3fc2a91106` | 55 |
| P14 | (fw01 tự gửi) | pass | fw01 → `wazuh01` : TCP 514 (syslog BSD/RFC3164) | `fae559338f65e11c53669fc3642c93c2` (rule mặc định "pass out" của OPNsense, không phải rule riêng) | 24 |

> **Thay đổi (2026-11-26, policy-matrix.md)**: alert thực tế của P05 là **100204** (DMZ → Internal); 100203 =
> WAN → SOC. S6 dùng 100202–100206; 100201 (quét cổng) chỉ tính nguồn WAN-sim. Cột bằng chứng chính thức
> DEFERRED (T069).

**Thứ tự hiệu lực** (policy-matrix.md): P15 (floating, quick) đứng trước mọi rule interface; trong mỗi interface
là thứ tự trong bảng; mọi rule `quick` → rule khớp đầu tiên thắng. Mỗi interface kết thúc bằng một rule block-all
có log (P02, P06, P09, P13).

**Lưu ý kết nối P05 → rule Wazuh**: `web01 → dc01:445` bị P05 chặn + log (`evidence/P3-fw01/…1708`) chính là
nguồn sinh alert S6 (100204 DMZ → Internal). `filterlog` ghi UUID `ceb6324c-…` vào label; decoder `pf` tách
`action=block`, `srcip`, `dstip` cho rule 100200 → 100204 (xem §3).

---

## 2. Chi tiết nguồn log (L1–L12)

Nguồn: `specs/001-soc-infra-lab/data-model.md` §5. **Trạng thái nguồn log** (quy ước constitution III):
`configured` → `receiving` (có event trong 5 phút) → `verified` (có evidence). Chỉ `verified` mới tính là DONE.

### 2.1 Bảng thiết kế gốc L1–L12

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

### 2.2 Trạng thái THẬT từng nguồn (nguyên văn Thay đổi 2026-11-26, data-model.md §5)

> **Thay đổi (2026-11-26)**: thực tế: L1 ✓; L2 = Nginx access (log_format `syslog`); L3 = **Apache**
> `error.log` (format `apache`, dòng ModSecurity); thêm Apache `access.log`; **L4 ModSecurity audit bỏ**; L5
> chỉ Security; **L6 Sysmon bỏ**; L7–L10 chưa thu/không decode (DEFERRED T035/T082/T086); L11/L12 có trên máy
> nhưng không có rule 1004xx.

Diễn giải trạng thái từng nguồn để không nhầm "đã thu đủ":

| ID | Trạng thái THẬT | Ghi chú |
|---|---|---|
| L1 | **verified** (✓) | filterlog fw01 hoạt động; nguồn của 100200–100206 |
| L2 | **verified** nhưng khác thiết kế | Nginx access, `log_format syslog` (không phải `apache`); nguồn của 100119/100120 |
| L3 | **verified** nhưng khác thiết kế | Thực tế là **Apache** `error.log` (format `apache`, dòng ModSecurity), KHÔNG phải Nginx error; nguồn của 100101/100103/100110 |
| L3b | **bổ sung** | Thêm Apache `access.log` (ngoài thiết kế gốc) |
| L4 | **đã cắt** | ModSecurity audit JSON **bỏ** |
| L5 | **verified** (thu hẹp) | **Chỉ** kênh Security (bỏ System/Directory Service); nguồn của 100301/100304/100305 |
| L6 | **đã cắt** | Sysmon **bỏ** (Thay đổi 2026-11-26) |
| L7 | **DEFERRED** (T035/T082/T086) | chưa thu / không decode thành alert |
| L8 | **DEFERRED** (T035/T082/T086) | chưa thu / không decode |
| L9 | **DEFERRED** (T035/T082/T086) | chưa thu / không decode (nhưng `integrations.log` vẫn ghi lỗi webhook — xem §5) |
| L10 | **DEFERRED** (T035/T082/T086) | chưa thu / không decode |
| L11 | **có trên máy, KHÔNG có rule** | `ufw.log` tồn tại nhưng không có rule 1004xx tiêu thụ |
| L12 | **có trên máy, KHÔNG có rule** | FIM chạy nhưng không có rule 1004xx tiêu thụ |

> **Lưu ý**: Toàn bộ nhóm rule 1004xx (webhook/kênh/egress/FIM: 100401–100412) là **thiết kế gốc, DEFERRED**
> (data-model §6, Thay đổi 2026-11-26: T036, T074 bản gọn, T083, T086). Bộ rule ĐANG CHẠY trong repo chỉ gồm
> 100101/100103/100110/100119/100120 (web), 100150/100151/100152 (AR), 100200–100206 (firewall),
> 100301/100304/100305 (AD) — chi tiết §3.

---

## 3. Chi tiết rule Wazuh tùy chỉnh (trích nguyên văn XML)

Bốn file rule trong `configs/wazuh/rules/`. Mỗi rule dưới đây được **trích nguyên văn** khối `<rule>…</rule>`
từ file `.xml` thật, kèm giải thích điều kiện khớp, rule cha, và ý nghĩa nghiệp vụ.

Webhook đẩy alert khi `rule.level ≥ 10` (ngưỡng đang chạy). Validation: mỗi rule có ít nhất một dòng log mẫu
trong `tests/logtest/<rule-id>.log` chạy qua `wazuh-logtest` (data-model §6).

### 3.1 Rule web — `configs/wazuh/rules/100100-web.xml`

Group gốc: `<group name="soc_lab,web,">`. WAF: Apache `mod_security2` + OWASP CRS 3.3.2 mặc định sau Nginx
(log lỗi Apache, `log_format apache` → decoder `apache-errorlog`); brute force: access log Nginx
(`log_format syslog` → decoder `web-accesslog`).

#### Rule 100101 — S1 SQLi bị WAF phát hiện

```xml
  <!-- S1: SQLi bị CRS phát hiện (dòng "ModSecurity: Warning ... [id 942xxx] [msg SQL Injection ...]") -->
  <rule id="100101" level="10">
    <if_sid>30401</if_sid>
    <match>SQL Injection</match>
    <description>S1 SQLi vào DVWA bị WAF phát hiện từ $(srcip) (CRS 942xxx)</description>
    <group>attack,sqlinjection,modsecurity,</group>
  </rule>
```

- **Điều kiện khớp**: `if_sid=30401` (rule ModSecurity built-in của Wazuh — "ModSecurity" event) + `match`
  chuỗi literal `SQL Injection` trong log.
- **Rule cha**: 30401 (modsecurity).
- **Ý nghĩa**: ghi nhận S1 — payload SQL injection vào DVWA bị OWASP CRS 942xxx phát hiện. Level 10 → đẩy webhook.

#### Rule 100103 — S2 XSS bị WAF phát hiện

```xml
  <rule id="100103" level="10">
    <if_sid>30401</if_sid>
    <match>id "941</match>
    <description>S2 XSS vào DVWA bị WAF phát hiện từ $(srcip) (CRS 941xxx)</description>
    <group>attack,xss,modsecurity,</group>
  </rule>
```

- **Điều kiện khớp**: `if_sid=30401` + `match` chuỗi `id "941` (chỉ khớp khi CRS bắn rule category 941xxx).
- **Rule cha**: 30401.
- **Ý nghĩa**: S2 — XSS phản xạ/lưu trữ bị CRS 941xxx phát hiện. Level 10 → webhook.
- **Lưu ý (sửa 2026-12-06)**: bản gốc dùng `<match>XSS</match>` gây false positive khi chạy thuần S1 (SQLi);
  đã thu hẹp sang `<match>id "941</match>` — xem case study §4.3.

#### Rule 100110 — WAF chặn request (403)

```xml
  <!-- WAF chặn (403, anomaly score vượt ngưỡng) — có kèm cho S1/S2/S4 -->
  <rule id="100110" level="10">
    <if_sid>30411</if_sid>
    <description>WAF chặn request từ $(srcip) (ModSecurity 403)</description>
    <group>attack,modsecurity,access_denied,</group>
  </rule>
```

- **Điều kiện khớp**: `if_sid=30411` (rule ModSecurity "Access denied" 403 built-in).
- **Rule cha**: 30411.
- **Ý nghĩa**: ModSecurity trả 403 (anomaly score vượt ngưỡng) — kèm cho S1/S2. Level 10 → webhook.

#### Rule 100119 — một POST /login.php (gốc của S4)

```xml
  <!-- S4: brute force form đăng nhập DVWA = nhiều POST /login.php cùng nguồn -->
  <rule id="100119" level="3">
    <if_group>accesslog</if_group>
    <url>/login.php</url>
    <match>"POST </match>
    <description>POST /login.php từ $(srcip)</description>
  </rule>
```

- **Điều kiện khớp**: `if_group=accesslog` + `url=/login.php` + `match` chuỗi `"POST `.
- **Rule cha**: nhóm `accesslog` (decoder web-accesslog).
- **Ý nghĩa**: một request POST đơn lẻ vào `/login.php`. Level 3 — chỉ là mắt xích gốc cho 100120.

#### Rule 100120 — S4 brute force đăng nhập DVWA

```xml
  <rule id="100120" level="10" frequency="10" timeframe="60" ignore="60">
    <if_matched_sid>100119</if_matched_sid>
    <same_source_ip />
    <description>S4 brute force đăng nhập DVWA: ≥10 POST /login.php từ $(srcip) trong 60 s</description>
    <group>attack,authentication_failures,brute_force,</group>
  </rule>
```

- **Điều kiện khớp**: composite — `if_matched_sid=100119` + `frequency=10` + `timeframe=60` + `ignore=60` +
  `same_source_ip` (đếm theo cùng IP nguồn).
- **Rule cha (correlation)**: 100119.
- **Ý nghĩa**: S4 — ≥ 10 POST `/login.php` cùng IP trong 60 s → brute force. Level 10 → webhook.

### 3.2 Rule Active Response — `configs/wazuh/rules/100150-active-response.xml`

Group gốc: `<group name="soc_lab,active_response,">`. Cha: 650 "Active Response JSON Messages Grouped" (decoder
`ar_log_json`). firewall-drop (Linux, web01/001) dùng rule mặc định 651 (chặn) / 652 (gỡ). netsh.exe (Windows,
dc01/002) rơi vào 657 chung → lab thêm 100151/100152.

#### Rule 100150 — AR thất bại không đọc được srcip

```xml
  <rule id="100150" level="3">
    <if_sid>650</if_sid>
    <match>: Cannot read 'srcip'</match>
    <description>Active Response thất bại — không đọc được srcip (không chặn IP nào)</description>
    <group>ar_failed,</group>
  </rule>
```

- **Điều kiện khớp**: `if_sid=650` + `match` chuỗi `: Cannot read 'srcip'` (khớp chung cho cả web01
  `…from data or invalid IP format` lẫn dc01 `…from data`).
- **Rule cha**: 650 (parent, decoder `ar_log_json`).
- **Ý nghĩa**: script AR chạy nhưng message không có `alert.data.srcip` → không chặn được IP nào.

#### Rule 100151 — Host Blocked by netsh (tương đương 651)

```xml
  <!-- netsh.exe (dc01): tương đương 651 / 652 -->
  <rule id="100151" level="3">
    <if_sid>657</if_sid>
    <field name="parameters.program">netsh.exe$</field>
    <field name="command">^add$</field>
    <description>Host Blocked by netsh Active Response</description>
    <group>pci_dss_11.4,nist_800_53_SI.4,</group>
  </rule>
```

- **Điều kiện khớp**: `if_sid=657` + `field parameters.program` khớp regex `netsh.exe$` + `field command` khớp
  regex `^add$`.
- **Rule cha**: 657 (AR chung). Rule cục bộ nạp sau 657 nên 100151 thắng 650.
- **Ý nghĩa**: dc01 chặn một IP bằng netsh (tương đương 651 của web01). Bắn theo dòng JSON `"command":"add"`
  TRƯỚC khi script kiểm IP → bắn cả khi sau đó abort (gọi trùng) hoặc lỗi srcip.

#### Rule 100152 — Host Unblocked by netsh (tương đương 652)

```xml
  <rule id="100152" level="3">
    <if_sid>657</if_sid>
    <field name="parameters.program">netsh.exe$</field>
    <field name="command">^delete$</field>
    <description>Host Unblocked by netsh Active Response</description>
    <group>pci_dss_11.4,nist_800_53_SI.4,</group>
  </rule>
```

- **Điều kiện khớp**: `if_sid=657` + `field parameters.program` khớp `netsh.exe$` + `field command` khớp `^delete$`.
- **Rule cha**: 657.
- **Ý nghĩa**: dc01 gỡ chặn một IP bằng netsh (tương đương 652 của web01), bắn khi hết 900 s.

> **Lưu ý về level**: 100150/100151/100152 đều level 3 (< 10) nên **không** tự đẩy webhook qua ngưỡng
> `rule.level ≥ 10`. Chúng được đưa vào webhook qua bộ lọc `<rule_id>` riêng của integration (xem
> `docs/01-ky-thuat/decisions.md` 2026-12-04: `<rule_id>651,652,100150,100151,100152</rule_id>`).

### 3.3 Rule firewall — `configs/wazuh/rules/100200-firewall.xml`

Group gốc: `<group name="soc_lab,opnsense,firewall,">`. Decoder có sẵn `pf` (0455-pfsense_decoders.xml) tách
`action, srcip, dstip, dstport, protocol, id` (= UUID rule OPNsense). Dòng block thật → 87701.

> **Chú thích đầu file (nguyên văn, ghi lại lịch sử sửa — quan trọng cho case study §4.2)**:
> `<srcip>!10.10.40.0/24</srcip>` KHÔNG phải phủ định trong bản này (khớp như "trong dải"). Bản sửa 2026-12-06
> (item #2 audit rule, **bản 3** — bản 2/C2 bị loại sau test thật trên VM): 100202–100206 trước đây dùng
> `if_sid` + KHÔNG có dedup → alert storm. Bản C2 (`if_matched_sid` + `frequency=2` + `same_source_ip` +
> `ignore=120`) deploy được nhưng FAIL test thật: `ignore="N"` trong Wazuh là GLOBAL theo rule,
> `same_source_ip` chỉ scope việc ĐẾM frequency chứ không làm ignore per-source — hễ 1 IP bắn alert thì IP khác
> bị chặn trong 120s kế tiếp cũng bị che (xác nhận thật: .67 bắn → .69 bị che). Bản 3: bỏ hẳn `ignore`, chỉ dùng
> `if_matched_sid` + `frequency=10` `timeframe=120` + `same_source_ip`.

#### Rule 100200 — fw01 chặn một kết nối (gốc)

```xml
  <rule id="100200" level="3">
    <if_sid>87701</if_sid>
    <description>fw01 chặn: $(srcip) → $(dstip):$(dstport)/$(protocol) (rule $(id))</description>
  </rule>
```

- **Điều kiện khớp**: `if_sid=87701` (rule pf built-in — filterlog action block).
- **Rule cha**: 87701 (pf).
- **Ý nghĩa**: một kết nối bị fw01 chặn. Level 3 — mắt xích gốc cho 100201–100206.

#### Rule 100201 — S5 quét cổng (chỉ nguồn WAN-sim)

```xml
  <rule id="100201" level="10" frequency="15" timeframe="60" ignore="120">
    <if_matched_sid>100200</if_matched_sid>
    <srcip>10.10.10.0/24</srcip>
    <same_source_ip />
    <description>S5 quét cổng: ≥15 kết nối bị fw01 chặn từ $(srcip) trong 60 s</description>
    <group>scan,recon,</group>
  </rule>
```

- **Điều kiện khớp**: `if_matched_sid=100200` + `srcip=10.10.10.0/24` (chỉ WAN-sim) + `frequency=15` +
  `timeframe=60` + `ignore=120` + `same_source_ip`.
- **Rule cha**: 100200.
- **Ý nghĩa**: S5 — ≥ 15 kết nối bị chặn từ cùng IP WAN-sim trong 60 s → quét cổng. Chỉ giới hạn nguồn WAN vì
  dc01 (DNS/Windows ra ngoài bị chặn liên tục) từng sinh 100201 giả 2026-11-25.

#### Rule 100202 — S6 WAN → Internal bị chặn

```xml
  <!-- S6: truy cập trái phép bị chặn — đích Internal (10.10.30.0/24) -->
  <rule id="100202" level="10" frequency="10" timeframe="120">
    <if_matched_sid>100200</if_matched_sid>
    <srcip>10.10.10.0/24</srcip>
    <dstip>10.10.30.0/24</dstip>
    <same_source_ip />
    <description>S6 WAN → Internal bị chặn: $(srcip) → $(dstip):$(dstport)</description>
    <group>policy_violation,</group>
  </rule>
```

- **Điều kiện khớp**: `if_matched_sid=100200` + `srcip=10.10.10.0/24` (WAN) + `dstip=10.10.30.0/24` (Internal) +
  `frequency=10` + `timeframe=120` + `same_source_ip`. **Không có `ignore`** (bản 3 — xem §4.2).
- **Rule cha**: 100200.
- **Ý nghĩa**: S6 — WAN cố truy cập Internal, bị fw01 chặn ≥ 10 lần/120 s cùng IP.

#### Rule 100204 — S6 DMZ → Internal bị chặn (P05)

```xml
  <rule id="100204" level="10" frequency="10" timeframe="120">
    <if_matched_sid>100200</if_matched_sid>
    <srcip>10.10.20.0/24</srcip>
    <dstip>10.10.30.0/24</dstip>
    <same_source_ip />
    <description>S6 DMZ → Internal bị chặn (P05): $(srcip) → $(dstip):$(dstport)</description>
    <group>policy_violation,</group>
  </rule>
```

- **Điều kiện khớp**: `if_matched_sid=100200` + `srcip=10.10.20.0/24` (DMZ) + `dstip=10.10.30.0/24` (Internal) +
  `frequency=10` + `timeframe=120` + `same_source_ip`.
- **Rule cha**: 100200.
- **Ý nghĩa**: S6 — DMZ (web01 bị chiếm) cố pivot vào Internal, bị P05 chặn. Nghi DMZ bị compromise.

> **Lưu ý thứ tự trong file**: 100204 nằm ngay sau 100202 trong file XML (cả hai cùng đích Internal), rồi mới tới
> nhóm đích SOC (100203/100205/100206). Thứ tự này không ảnh hưởng logic vì mỗi rule có điều kiện srcip/dstip
> riêng biệt.

#### Rule 100203 — S6 WAN → SOC bị chặn

```xml
  <!-- S6: đích vùng SOC (10.10.40.0/24) từ WAN / DMZ / Internal -->
  <rule id="100203" level="10" frequency="10" timeframe="120">
    <if_matched_sid>100200</if_matched_sid>
    <srcip>10.10.10.0/24</srcip>
    <dstip>10.10.40.0/24</dstip>
    <same_source_ip />
    <description>S6 WAN → SOC bị chặn: $(srcip) → $(dstip):$(dstport)</description>
    <group>policy_violation,</group>
  </rule>
```

- **Điều kiện khớp**: `if_matched_sid=100200` + `srcip=10.10.10.0/24` (WAN) + `dstip=10.10.40.0/24` (SOC) +
  `frequency=10` + `timeframe=120` + `same_source_ip`.
- **Rule cha**: 100200.
- **Ý nghĩa**: S6 — WAN cố chạm vùng SOC (wazuh01), bị chặn.

#### Rule 100205 — S6 DMZ → SOC bị chặn

```xml
  <rule id="100205" level="10" frequency="10" timeframe="120">
    <if_matched_sid>100200</if_matched_sid>
    <srcip>10.10.20.0/24</srcip>
    <dstip>10.10.40.0/24</dstip>
    <same_source_ip />
    <description>S6 DMZ → SOC bị chặn: $(srcip) → $(dstip):$(dstport)</description>
    <group>policy_violation,</group>
  </rule>
```

- **Điều kiện khớp**: `if_matched_sid=100200` + `srcip=10.10.20.0/24` (DMZ) + `dstip=10.10.40.0/24` (SOC) +
  `frequency=10` + `timeframe=120` + `same_source_ip`.
- **Rule cha**: 100200.
- **Ý nghĩa**: S6 — DMZ cố chạm vùng SOC, bị chặn.

#### Rule 100206 — S6 Internal → SOC bị chặn

```xml
  <rule id="100206" level="10" frequency="10" timeframe="120">
    <if_matched_sid>100200</if_matched_sid>
    <srcip>10.10.30.0/24</srcip>
    <dstip>10.10.40.0/24</dstip>
    <same_source_ip />
    <description>S6 Internal → SOC bị chặn: $(srcip) → $(dstip):$(dstport)</description>
    <group>policy_violation,</group>
  </rule>
```

- **Điều kiện khớp**: `if_matched_sid=100200` + `srcip=10.10.30.0/24` (Internal) + `dstip=10.10.40.0/24` (SOC) +
  `frequency=10` + `timeframe=120` + `same_source_ip`.
- **Rule cha**: 100200.
- **Ý nghĩa**: S6 — Internal (dc01 bị chiếm) cố chạm vùng SOC, bị chặn.

### 3.4 Rule AD — `configs/wazuh/rules/100300-ad.xml`

Group gốc: `<group name="soc_lab,windows,ad,">`. Agent dc01 (corp.internal), kênh Security (eventchannel). 4625 →
rule có sẵn 60122.

#### Rule 100301 — S7 brute force AD (xem case study §4.1)

```xml
  <rule id="100301" level="10" frequency="8" timeframe="120" ignore="120">
    <if_matched_sid>60122</if_matched_sid>
    <same_field>win.eventdata.ipAddress</same_field>
    <description>S7 brute force AD: ≥8 lần đăng nhập thất bại (4625) từ cùng IP $(win.eventdata.ipAddress) trên dc01 trong 120 s</description>
    <group>authentication_failures,brute_force,</group>
  </rule>
```

- **Điều kiện khớp**: composite — `if_matched_sid=60122` (rule built-in cho 4625) + `frequency=8` +
  `timeframe=120` + `ignore=120` + `same_field=win.eventdata.ipAddress` (gom theo cùng IP nguồn trong
  eventdata, KHÔNG dùng `same_source_ip` vì 4625 không populate `data.srcip`).
- **Rule cha**: 60122 (4625).
- **Ý nghĩa**: S7 — ≥ 8 lần đăng nhập thất bại từ cùng IP nguồn trong 120 s → brute force SMB vào dc01. Dùng
  `same_field` để tránh false positive khi nhiều user gõ sai mật khẩu cùng lúc (xem §4.1).

#### Rule 100304 — S8 thêm thành viên nhóm đặc quyền

```xml
  <rule id="100304" level="12">
    <if_group>windows_security</if_group>
    <field name="win.system.eventID">^4728$|^4732$|^4756$</field>
    <field name="win.eventdata.targetUserName">^Domain Admins$|^Enterprise Admins$|^Administrators$|^Schema Admins$</field>
    <description>S8 thêm thành viên vào nhóm đặc quyền $(win.eventdata.targetUserName) bởi $(win.eventdata.subjectUserName)</description>
    <group>privilege_escalation,group_changed,</group>
  </rule>
```

- **Điều kiện khớp**: `if_group=windows_security` + `field win.system.eventID` khớp regex `^4728$|^4732$|^4756$` +
  `field win.eventdata.targetUserName` khớp đúng một trong 4 tên nhóm (anchor `^...$`).
- **Rule cha**: nhóm `windows_security`.
- **Lưu ý (sửa 2026-12-07)**: bản gốc regex `targetUserName` **không** anchor → "Administrators" khớp chuỗi con
  gây false positive (vd "Hyper-V Administrators"); đã anchor `^...$` từng tên — xem case study §4.4.
- **Ý nghĩa**: S8 — thêm thành viên vào nhóm đặc quyền (4728 global / 4732 local / 4756 universal). Level 12 —
  cao nhất trong bộ rule đang chạy.

#### Rule 100305 — S8 tạo user AD mới

```xml
  <!-- S8: tạo user AD mới (4720) -->
  <rule id="100305" level="10">
    <if_group>windows_security</if_group>
    <field name="win.system.eventID">^4720$</field>
    <description>S8 tạo user AD mới $(win.eventdata.targetUserName) bởi $(win.eventdata.subjectUserName)</description>
    <group>adduser,</group>
  </rule>
```

- **Điều kiện khớp**: `if_group=windows_security` + `field win.system.eventID` khớp regex `^4720$`.
- **Rule cha**: nhóm `windows_security`.
- **Ý nghĩa**: S8 — tạo tài khoản AD mới (event 4720). Level 10 → webhook.

> **Tổng kết rule đã trích**: 18/18 rule yêu cầu đều tìm thấy và trích nguyên văn XML thành công
> (100101, 100103, 100110, 100119, 100120, 100150, 100151, 100152, 100200, 100201, 100202, 100203, 100204,
> 100205, 100206, 100301, 100304, 100305). **Không có rule nào phải ghi TODO.**

---

## 4. Case study kỹ thuật — quá trình debug detection

Đây là phần thể hiện năng lực detection engineering: với mỗi case, ghi lại **cả quá trình** thử → fail → phân
tích root cause → sửa, không chỉ kết quả cuối. Mọi số liệu trích nguyên văn từ file evidence thật.

### 4.1 Rule 100301 (S7 — brute force AD): thiếu `same_field` → false positive

Nguồn: `evidence/raw/s7-samefield-fix-20261206.txt` (2026-12-06 UTC, lab profile `ad`, nguồn tấn công kali01
`nxc smb` → dc01 `10.10.30.10:445`).

#### 4.1.1 Vấn đề của bản gốc

Bản gốc của 100301 **KHÔNG có** `same_source_ip`/`same_field` → đếm 8 lần 4625 trên TOÀN BỘ dc01, không tách
theo IP nguồn. Hệ quả: 8 user khác nhau gõ sai mật khẩu trong 120 s cũng đủ ngưỡng → **false positive**.

#### 4.1.2 Chẩn đoán field đúng

Giả thuyết: event 4625 (Windows eventchannel) không populate `data.srcip` theo decoder mặc định; IP nguồn thật
nằm ở `win.eventdata.ipAddress`. Kiểm bằng cách đọc `/var/ossec/logs/alerts/alerts.json` (jq không có trên
wazuh01 → dùng python3). Trích nguyên văn Bước 3:

```
== Bước 3: field win.eventdata.ipAddress có populated cho 4625 không ==
3 alert 4625 đầu (rule 60122, level 5, agent dc01):
  win.eventdata.ipAddress = 10.10.30.66   (POPULATED — IP nguồn thật của kali01/eth2)
  win.eventdata.ipPort    = 49392
  win.eventdata.targetUserName = administrator
  data.srcip              = <ABSENT>       (KHÔNG populated)
  full_log                = "" (rỗng — sự kiện eventchannel là JSON có cấu trúc, không có dòng text)
=> KẾT LUẬN: giả thuyết ĐÚNG. same_field=win.eventdata.ipAddress là field đúng; same_source_ip
   (dựa trên data.srcip) sẽ KHÔNG hoạt động vì data.srcip trống với 4625.
   (wazuh-logtest không áp dụng được vì 4625 không có full_log text để dán; bằng chứng field được
    rule tiêu thụ nằm ở mô tả alert 100301 bên dưới — nội suy đúng $(win.eventdata.ipAddress).)
```

→ Fix: dùng `<same_field>win.eventdata.ipAddress</same_field>` thay cho `same_source_ip`.

Cách tạo 2 IP nguồn thật từ 1 máy kali (để test tách nguồn): thêm alias `10.10.30.67/24` trên eth2 + host-route
`ip route replace 10.10.30.10/32 dev eth2 src 10.10.30.67` (giữ .66).

#### 4.1.3 Test hồi quy — CASE ÂM (nhiều IP dưới ngưỡng, KHÔNG được gộp)

Trích nguyên văn Bước 4a:

```
== Bước 4a: CASE ÂM — 2 IP, mỗi IP dưới ngưỡng, KHÔNG được gộp ==
Burst: 06:24:44Z→06:26:14Z (span sự kiện 06:24:56→06:26:14 = 78s < 120s → nếu rule CŨ (không same_field)
thì 8 lần đã đủ ngưỡng và SẼ bắn FP).
  4x login-fail từ 10.10.30.66  (n66a..n66d) → STATUS_LOGON_FAILURE
  4x login-fail từ 10.10.30.67  (n67a..n67d) → STATUS_LOGON_FAILURE  (+1 stray .67 lúc 06:23 → .67 tổng 5)
  4625 trong cửa sổ: 10.10.30.66 = 4,  10.10.30.67 = 5  (mỗi IP < 8)
  rule 100301 sinh ra = 0
=> ÂM: ĐẠT. same_field tách theo IP; không IP nào đạt 8 → không gộp → không FP.
```

#### 4.1.4 Test hồi quy — CASE DƯƠNG (1 IP đủ ngưỡng, PHẢI vẫn bắt)

Trích nguyên văn Bước 4b:

```
== Bước 4b: CASE DƯƠNG — 1 IP đủ ngưỡng, PHẢI vẫn bắt ==
Burst: 06:29:44Z→06:31:13Z (span sự kiện 06:29:56→06:31:14 = 78s < 120s).
  8x login-fail từ 10.10.30.66 (p1..p8) → STATUS_LOGON_FAILURE
  4625 trong cửa sổ (since 06:29:40): 10.10.30.66 = 8
  rule 100301 sinh ra = 1
    [2026-12-06T06:31:14.131+0000] level=10 ip=10.10.30.66
    desc: "S7 brute force AD: ≥8 lần đăng nhập thất bại (4625) từ cùng IP 10.10.30.66 trên dc01 trong 120 s"
=> DƯƠNG: ĐẠT. 8 lần cùng 1 IP trong 120s vẫn bắn 100301; mô tả nội suy đúng IP nguồn thật
   → chứng minh rule đọc & gom nhóm theo win.eventdata.ipAddress.
```

#### 4.1.5 Tổng kết S7

Trích nguyên văn phần tổng kết và verdict:

```
== Tổng kết trong ngày (alerts.json) ==
  4625 (60122): 20 (15x .66, 5x .67), first 06:19:20Z, last 06:31:14Z
  100301 (S7):  1 duy nhất (case dương). Case âm không sinh alert nào.

VERDICT: CASE ÂM ĐẠT + CASE DƯƠNG ĐẠT → fix same_field=win.eventdata.ipAddress đúng, không làm hỏng
         detection thật. Sẵn sàng commit (chưa commit — chờ review).
```

> Lưu ý phụ (không ảnh hưởng kết quả S7, nguyên văn evidence): `wazuh-integratord` báo ERROR gửi
> `custom-socwebhook` tới `https://<SOAR_TAILNET_IP>` (SOAR URL không reachable trong profile `ad`) — chỉ ảnh hưởng
> forward alert level ≥ 10 sang SOAR, KHÔNG ảnh hưởng việc match rule / ghi alerts.json.

### 4.2 Rule 100202–100206 (S6 — dedup port scan): 3 phiên bản

Nguồn: `evidence/raw/s6-dedup-fix-20261206.txt` (2026-12-06 UTC, lab profile `web`; kali01 eth2/Internal DOWN →
gói kali → 10.10.30.0/24 đi qua fw01: `10.10.30.10 via 10.10.10.254 dev eth0 src 10.10.10.66`).

#### 4.2.1 Bản gốc: không dedup → alert storm

Bản gốc 100202–100206 dùng `<if_sid>100200</if_sid>` + KHÔNG có dedup → mỗi gói bị fw01 chặn lặp lại sinh một
alert riêng (**alert storm**, tỉ lệ 1:1). Đây là động cơ ban đầu để thêm cơ chế khử trùng.

#### 4.2.2 Bản thử 1: `ignore` + `same_source_ip` đặt trên `if_sid` → FAIL validate

Thay đổi thử: thêm `ignore="120"` + `<same_source_ip />` trên rule `<if_sid>100200`. Deploy qua
`sync-to-wazuh01.ps1 -RunRoot t034-run.sh`; `configure.sh` copy `rules/100200-firewall.xml` vào
`/var/ossec/etc/rules/` rồi chạy `wazuh-analysisd -t`. Trích nguyên văn thông báo lỗi thật:

```
== Bước 3: deploy (sync-to-wazuh01.ps1 -RunRoot t034-run.sh) — FAIL ==
configure.sh đã copy rules/100200-firewall.xml vào /var/ossec/etc/rules/ rồi chạy wazuh-analysisd -t:
  wazuh-analysisd: ERROR: Invalid use of frequency/context options. Missing if_matched on rule '100202'.
  wazuh-analysisd: CRITICAL: (1220): Error loading the rules: 'etc/rules/100200-firewall.xml'.
configure.sh ĐÚNG MỰC: phát hiện lỗi -t → KHÔNG restart wazuh-manager (manager vẫn chạy ruleset cũ in-memory).
t034-run.sh exit=1, KẾT QUẢ run: FAIL.
```

**Nguyên nhân gốc** (nguyên văn):

```
== Nguyên nhân gốc ==
<same_source_ip /> là "context/correlation option" → Wazuh CHỈ cho dùng trên rule composite có
<if_matched_sid>/<if_matched_group>, KHÔNG dùng được trên rule <if_sid>. Đây đúng là lý do 100201 (S5)
chạy được (nó dùng <if_matched_sid>100200</if_matched_sid> + frequency), còn 5 rule S6 dùng
<if_sid>100200</if_sid> nên bị analysisd từ chối. (Bản sửa đã quên đổi if_sid→if_matched_sid như 100201.)
```

Xử lý landmine: file on-disk trên wazuh01 đã bị ghi đè = bản hỏng → nếu reboot/restart manager thì manager
KHÔNG start được. Đã khôi phục file on-disk về bản committed (HEAD), `chown wazuh:wazuh 660`, xác nhận
`wazuh-analysisd -t rc=0`, manager active.

Hai ứng viên sửa đã test cú pháp (`wazuh-analysisd -t`): **C1** = đổi `if_sid`→`if_matched_sid` (giữ
ignore+same_source_ip, không frequency) → rc=0 nhưng ngữ nghĩa runtime chưa test; **C2** = `frequency=2` +
`timeframe=120` + `ignore=120` + `if_matched_sid` + srcip + dstip + `same_source_ip` → rc=0.

#### 4.2.3 Bản thử 2 (C2): deploy được nhưng FAIL ngữ nghĩa — `ignore` là global

C2 áp 2026-12-06 lần 2: `if_matched_sid` + `frequency=2` `timeframe=120` + `same_source_ip` + `ignore=120`.
Deploy PASS (`wazuh-analysisd -t rc=0`, manager active, rule live). Sinh gói bằng `hping3 -S -a <srcIP>` (IP thật
WAN 10.10.10.0/24) → 10.10.30.10.

CASE a (dedup 1 nguồn) và CASE #5 (biên 1 gói) ĐÚNG kỳ vọng. Nhưng CASE b (tách nguồn) FAIL — đây là case quan
trọng nhất. Trích nguyên văn:

```
CASE a (dedup 1 nguồn): 6 SYN từ 10.10.10.66 trong ~7s.
  100200 base (.66) = 5-6; rule 100202 = 1 alert [07:43:11, .66→10.10.30.10:4441].
  => ĐÚNG KỲ VỌNG (1 alert, không phải N, không phải 0).

CASE #5 biên (1 gói đơn lẻ): 1 SYN từ 10.10.10.68.
  100200 base (.68) = 1; rule 100202 = 0.
  => ĐÚNG KỲ VỌNG (frequency=2 không đạt → không bắn; đánh đổi đã biết).

CASE b (tách nguồn khi nguồn khác đang ignore) — ❌ SAI KỲ VỌNG (FAIL, case quan trọng nhất):
  - Lần 1: A=.66 bắn alert 07:43:11 (ignore tới ~07:45:11). Trong cửa sổ đó, B=.67 gửi 3 SYN
    (07:44:29-32) → 100200 base(.67)=3 NHƯNG rule 100202(.67) = 0 alert.
  - Chẩn đoán quyết định (không còn cửa sổ ignore nào): bắn 2 nguồn MỚI liên tiếp —
    .67 (2 gói) rồi .69 (2 gói) cách nhau ~2s. Kết quả: CHỈ .67 bắn 1 alert [07:46:23];
    .69 (có đủ 2 base event) = 0 alert, dù là IP nguồn KHÁC. Query lại sau 2 phút: vẫn 0.
  => KẾT LUẬN: thuộc tính `ignore` của Wazuh là GLOBAL theo rule, KHÔNG theo từng source.
     `same_source_ip` chỉ gom việc ĐẾM frequency theo IP, KHÔNG làm ignore thành per-source.
     Hệ quả: khi 1 nguồn vừa bắn 100202, MỌI nguồn khác bị chặn trong 120s kế tiếp đều bị
     che (global-suppress) → KHÔNG đạt yêu cầu case b.
```

CASE c không chạy (dừng tại case b FAIL theo yêu cầu "sai kỳ vọng thì dừng, không sửa rule thêm"). Root cause:
Wazuh không có "per-source ignore"; muốn dedup-theo-thời-gian mà không che nguồn khác thì KHÔNG dùng được `ignore`.

#### 4.2.4 Bản 3 (cuối, Opt-1): bỏ `ignore`, `frequency=10` → PASS cả 4 case

Quyết định: bỏ hẳn `ignore` (nguyên nhân global-suppress), đổi N=2→10 (vì bỏ ignore thì sliding window reset sau
mỗi lần bắn → N nhỏ bắn lại quá dày; N=10 giảm storm rõ mà vẫn nhạy). Deploy PASS (`wazuh-analysisd -t rc=0`,
manager active, t034 exit=0). Rule live: `<rule id="100202" level="10" frequency="10" timeframe="120">` (không
còn ignore). Trích nguyên văn 4 case:

```
CASE a (1 IP ≥10 gói/<120s): .66 gửi 14 → base 100200(.66)=13 → 100202 = 1 alert [08:05:09, bắn ở gói thứ 10].
  => ĐÚNG KỲ VỌNG (sinh alert; ở đây 1 alert vì chỉ dư 3 gói sau ngưỡng).

CASE b (2 IP khác nhau, mỗi IP ≥10 — PHẢI tách, không global-suppress) — ✅ PASS (case quan trọng nhất):
  .67 gửi 14 → base=13 → 100202(.67)=1 alert [08:05:53].
  .69 gửi 14 (ngay sau) → base=13 → 100202(.69)=1 alert [08:06:19].
  => CẢ HAI nguồn đều có alert riêng. Tương phản trực tiếp với bản C2 (ở C2, .69 bị che). Bỏ ignore
     đã sửa đúng: same_source_ip đếm per-IP, không còn global ignore che nguồn khác.

CASE c (dưới ngưỡng): .68 gửi 5 → base=5 → 100202 = 0 alert.
  => ĐÚNG KỲ VỌNG (5 < 10 → không bắn; xác nhận đánh đổi #5 ở N=10).

CASE storm (đo mức giảm ồn, vì đã bỏ ignore): .72 gửi 35 gói trong 72s (08:07:12→08:08:24).
  base 100200(.72)=32; 100202 = 3 alert [bắn ở gói thứ 10/20/30: 08:07:31, 08:07:52, 08:08:13].
  => frequency=10 RESET bộ đếm sau mỗi lần bắn → ~1 alert / 10 gói / nguồn. 32 gói → 3 alert
     (so bản gốc 1:1 ~32 alert → giảm ~91%). Vẫn per-source. N=10 đáng để đánh đổi.
  Ghi chú: 100201 (S5 scan) KHÔNG bắn cho .72 trong lần này (kiểm thật: 0) — trực giao với test S6.

KẾT LUẬN BẢN 3: cả 4 case (a / b / c / storm) ĐÚNG KỲ VỌNG, đặc biệt case b PASS (không global-suppress).
VM wazuh01 đang chạy bản 3 (hợp lệ). Sẵn sàng commit — chờ review (KHÔNG tự commit).
```

#### 4.2.5 Bài học detection engineering (S6)

1. `same_source_ip`/`same_field`/`frequency` là **context/correlation option** → chỉ dùng được trên rule
   composite (`if_matched_sid`/`if_matched_group`), không dùng trên `if_sid`. Thông báo lỗi khi vi phạm:
   `Invalid use of frequency/context options. Missing if_matched on rule '100202'`.
2. Thuộc tính `ignore` trong Wazuh là **GLOBAL theo rule**, không per-source: 1 nguồn bắn alert sẽ che mọi nguồn
   khác trong N giây kế tiếp. `same_source_ip` chỉ scope việc đếm frequency, không biến `ignore` thành per-source.
3. Để dedup theo thời gian mà vẫn tách nguồn: bỏ `ignore`, dùng `frequency` lớn (reset bộ đếm sau mỗi lần bắn) +
   `same_source_ip` — chấp nhận đánh đổi storm M gói/nguồn → ~M/N alert thay vì đúng 1.
4. Lưu ý từ evidence: rule 100201 (S5) cũng dùng `ignore`+`same_source_ip` → cũng mang tính global-ignore (quan
   sát, không sửa trong phạm vi này).

### 4.3 Rule 100103 (S2 — XSS): `<match>` quá lỏng → false positive khi chạy thuần S1 (SQLi)

Nguồn số liệu: `evidence/raw/s1-s2-crossfire-root-cause-20261206.txt` (điều tra + hồi quy thật trên profile `web`).

#### 4.3.1 Hiện tượng

Chạy **thuần S1** (sqlmap SQLi, không hề có XSS) nhưng rule `100103` (nhãn S2/XSS) vẫn bắn dày. Trong một lượt
S1: 100101 (SQLi)=23, **100103 (XSS)=37** — nhiều hơn cả 100101.

#### 4.3.2 Chẩn đoán gốc (theo `full_log` thật)

Bản gốc: `<match>XSS</match>` — Wazuh so khớp **chuỗi con "XSS"** trên toàn dòng ModSecurity. Phân loại 37
alert 100103:

- **25/37** khớp `XSS=0` trong dòng điểm anomaly **CRS 980130** (`RESPONSE-980-CORRELATION`, msg
  `Inbound Anomaly Score Exceeded (Total Inbound Score: 8 - SQLI=5,XSS=0,...)`) — XSS score = **0**.
- **9/37** khớp chữ "XSS" nằm trong **payload** sqlmap echo ở `[data]` của rule CRS khác (vd 930100 LFI với
  payload `...<script>alert("XSS")</script>...`).
- **3/37** là XSS **thật**: CRS **941100** "XSS Attack Detected via libinjection" (payload UNION của sqlmap có
  vector `<script>`). Đây là đa-category hợp lệ trên cùng request SQLi.

→ 34/37 (~92%) là **false positive của chính rule Wazuh** (match quá lỏng), không phải CRS gán nhãn XSS. Vì
`100103 ∈ SOAR_EDR_RULE_IDS` (ADR-63 §5.4), FP này còn có thể kích hoạt **Active Response SAI**.

#### 4.3.3 Bản vá

```xml
  <match>id "941</match>   <!-- thay cho <match>XSS</match> -->
```

Chỉ khớp khi `full_log` chứa `[id "941...]` — tức CRS thật sự bắn rule category 941xxx (XSS). Tự loại dòng
980130 (id khác) và payload echo (không có `[id "941...]`). Chọn match theo **CRS id** thay vì text
`"XSS Attack"` vì text message dễ đổi giữa các bản CRS.

Validate `wazuh-analysisd -t` rc=0; deploy `sync-to-wazuh01.ps1 -RunRoot t034-run.sh` → manager active.

#### 4.3.4 Hồi quy thật (trước → sau)

| Kịch bản | Rule | Trước vá | Sau vá | Nhận xét |
|---|---|---|---|---|
| S1 (sqlmap thuần) | 100101 (SQLi) | 23 | **23** | không đổi; toàn CRS 942xxx, 0 từ 980130 |
| S1 | 100103 (XSS) | 37 | **3** | giảm ~92%; cả 3 đều `[id "941..."]` = XSS thật |
| S2 (XSS thật) | 100103 (XSS) | — | **20** | đều `[id "941..."]`; detection XSS vẫn nguyên |

`full_log` 3 alert S1 còn lại (xác nhận TP): `[id "941100"] msg "XSS Attack Detected via libinjection"
[data "...<script>alert(\x22XSS\x22)</script>..."]`.

#### 4.3.5 Bài học detection engineering (S2)

1. `<match>` của Wazuh là **so khớp chuỗi con trên toàn dòng log**, không phải "khớp theo trường" → một từ khoá
   quá chung (`XSS`) sẽ dính cả dòng điểm tổng hợp (980130 luôn in `XSS=<n>`) lẫn payload echo.
2. Khi muốn ánh xạ "đúng loại tấn công CRS", nên **neo theo CRS rule id** (`id "941`, `id "942`) thay vì tên
   category dạng text — ổn định hơn qua các bản CRS.
3. 100101 (`<match>SQL Injection</match>`) **không dính** lỗi này: dòng 980130 viết tắt `SQLI=`, không chứa cụm
   "SQL Injection"; đã xác nhận bằng hồi quy (23→23, không FP) nên giữ nguyên, không sửa khi không có bằng chứng FP.

### 4.4 Rule 100304 (S8 — thêm vào nhóm đặc quyền): `<field>` regex không anchor → false positive

Nguồn số liệu: `evidence/raw/s8-privgroup-audit-20261207.txt` (audit + hồi quy thật trên profile `ad`).

#### 4.4.1 Hiện tượng & chẩn đoán

Field `win.eventdata.targetUserName` bản gốc = `Domain Admins|Enterprise Admins|Administrators|Schema Admins`
**không** anchor `^$`. Matching của Wazuh (`<field>`/os_regex) là **chuỗi con** → nhánh `Administrators` khớp mọi
tên nhóm chứa "Administrators". Chạy S8 + các case kiểm chứng (dữ liệu field thật, không suy đoán):

| target (Group Name) | eventID | 100304 bản gốc | Ghi chú |
|---|---|---|---|
| Domain Admins | 4728 | bắn | true positive (đúng chủ đích) |
| Backup Administrators (custom) | 4728 | **bắn** | **FP** — chỉ chứa chuỗi con "Administrators" |
| Hyper-V Administrators (builtin) | 4732 | **bắn** | **FP** — nhóm mặc định mọi AD, SID `S-1-5-32-578` |
| Backup Operators | 4732 | không bắn | đúng (không chứa chuỗi khớp); Wazuh builtin 60176 vẫn bắt |

`full_log` FP builtin: `...A member was added to a security-enabled local group... Group Name: Hyper-V
Administrators  Group Domain: Builtin  SID: S-1-5-32-578 ...`, `eventdata.targetUserName="Hyper-V Administrators"`.
Field đúng (không đảo: `targetUserName`=nhóm, `subjectUserName`=người thực hiện) và không nhân bản (1 hành động →
1 alert); lỗi **chỉ** là match quá lỏng.

#### 4.4.2 Bản vá & lưu ý cú pháp os_regex

```xml
  <field name="win.eventdata.targetUserName">^Domain Admins$|^Enterprise Admins$|^Administrators$|^Schema Admins$</field>
```

**Không** dùng `^(Domain Admins|…|Schema Admins)$`: os_regex của Wazuh **không hỗ trợ nhóm `()`** và `|` tách ở
cấp cao nhất → `^(…)$` bị hiểu thành `^(Domain Admins` / `Enterprise Admins` / `Administrators` /
`Schema Admins)$`, vừa làm Domain Admins **không khớp** (false negative) vừa giữ `Administrators` **không anchor**
(FP còn nguyên). Phải anchor `^…$` cho **từng** tên — đúng kiểu field `eventID` `^4728$|^4732$|^4756$`.

#### 4.4.3 Hồi quy thật (4 case, sau vá) — `wazuh-analysisd -t` rc=0, deploy OK

| target | eventID | 100304 fired | kỳ vọng | verdict |
|---|---|---|---|---|
| Domain Admins | 4728 | True | True | **PASS** (TP giữ nguyên) |
| Backup Administrators | 4728 | False | False | **PASS** (FP hết) |
| Hyper-V Administrators | 4732 | False | False | **PASS** (FP hết) |
| Backup Operators | 4732 | False | False | **PASS** (negative) |

100305 (tạo user) vẫn bắn đủ cho mỗi user tạo, không ảnh hưởng. 100304 `∉ SOAR_EDR_RULE_IDS` nên vá chỉ giảm
nhiễu SIEM/sai phân loại, không liên quan Active Response.

#### 4.4.4 Bài học & hướng cải tiến

1. `<field>` của Wazuh cũng là **os_regex substring** — tên liệt kê phải anchor `^…$`, và **không** dùng `()`.
2. **Hướng B (chưa làm — quyết định có ý thức, ưu tiên thời gian)**: neo theo `win.eventdata.targetSid` theo
   well-known RID/SID (Domain Admins `…-512`, Enterprise Admins `…-519`, Schema Admins `…-518`, Administrators
   builtin `S-1-5-32-544`) — bền hơn nếu nhóm bị đổi tên; cần kiểm `targetSid` luôn hiện ở cả 4728/4732.

---

## 5. Hợp đồng tích hợp SOAR

Hai cơ chế: **push** (webhook — luồng chính) và **pull** (Indexer — đối soát); thêm **Active Response API** để
SOAR ra lệnh chặn IP. Nguồn: `specs/001-soc-infra-lab/contracts/webhook.md`, `.../active-response-api.md`,
`.../alert.schema.json`, và `docs/01-ky-thuat/decisions.md` (ADR-63). Repo hạ tầng chỉ chịu trách nhiệm phía `wazuh01`; nhóm
SOAR tự dựng endpoint, triage, phê duyệt (Four-Eyes — ngoài phạm vi repo này).

### 5.1 Webhook push (`contracts/webhook.md` + các mục Thay đổi)

- **Gửi**: `POST` tới `SOAR_WEBHOOK_URL` = `https://<SOAR_TAILNET_IP>/api/webhook/wazuh` (HTTPS **cổng 443**,
  `SOAR_WEBHOOK_PORT=443`), khi `rule.level ≥ 10`. IP nguồn phía SOAR thấy = IP tailnet của `wazuh01`
  (`<WAZUH_TAILNET_IP>`).
- **Body bọc `live`** (Thay đổi 2026-11-28): `{"source":"wazuh","source_mode":"live","alert":{<alert Wazuh gốc>}}`
  thay cho alert trần; `source_mode` luôn `"live"` (sự kiện thật do agent Wazuh phát hiện). Trường `alert` vẫn
  đúng `alert.schema.json`.
- **TLS**: `custom-socwebhook.py` kiểm chứng chỉ bằng **CA riêng của webhook** (`SOAR_WEBHOOK_CA` trong `.env` →
  `/var/ossec/etc/soar-webhook-ca.pem`), kiểm SAN theo host trong URL, TLS ≥ 1.2, **không bao giờ tắt verify**;
  thiếu CA → không gửi; lỗi chứng chỉ → không thử lại. Kiểm thử cục bộ: `tests/host/test_socwebhook_tls.py`.

#### 5.1.1 HMAC và header (trích nguyên văn các mục Thay đổi webhook.md)

- **`X-SOC-Signature: sha256=<hex>`** (V1) = HMAC-SHA256 trên **đúng bytes body đã gửi** (raw body đã bọc,
  serialize một lần, gửi nguyên chuỗi đó), khóa `SOAR_WEBHOOK_SECRET`. `X-SOC-Timestamp` (epoch giây, số nguyên)
  **không** nằm trong chuỗi ký V1.
- **`X-SOC-Signature-V2: <hex trần>`** (W-05, Thay đổi 2026-12-01) = HMAC-SHA256(secret,
  `"<X-SOC-Timestamp>" + "." + body`), gửi **song song** V1. Timestamp = đúng giá trị header `X-SOC-Timestamp`.
  **Không có tiền tố `sha256=`** — SOAR trả 401 nếu có. Bật bắt buộc V2 (`SOAR_WEBHOOK_HMAC_V2_REQUIRED`) do
  nhóm SOAR tự quyết.
- **`X-SOC-Webhook-Key: <SOAR_WEBHOOK_SECRET>`** (Thay đổi 2026-11-28, cùng khóa ký HMAC). Phía lab không ghi
  giá trị này vào log.
- Các header khác: `X-SOC-Timestamp`, `X-SOC-Alert-Id` (= `id` của alert), `X-SOC-Rule-Id`;
  `User-Agent: soc-lab-wazuh-webhook/1`.
- **Bên nhận phải**: kiểm **cả** `X-SOC-Webhook-Key` (= `SOAR_WEBHOOK_SECRET`, so sánh constant-time) **và**
  `X-SOC-Signature` (constant-time); thiếu/sai → `401`. Kiểm HMAC trên bytes thô trước khi parse. Trả `2xx`
  trong ≤ 5 s (xử lý bất đồng bộ nếu lâu). Không giả định thứ tự; dùng `timestamp` để sắp xếp.

#### 5.1.2 Retry policy (nguyên văn Thay đổi 2026-11-28)

- Thử lại khi **lỗi mạng, 429 hoặc 5xx** (khoảng chờ **2/4/8 s**); **4xx khác (gồm 401) không thử lại**. Timeout
  10 s mỗi lần.
- **Lệch còn lại** (webhook.md Thay đổi 2026-11-26): quyết định thiết kế ghi 1/5/15 s, code đang chạy
  (`custom-socwebhook.py`) chờ 2/4/8 s — bên nhận không phụ thuộc khoảng chờ.
- Lỗi gửi ghi `/var/ossec/logs/integrations.log`; alert vẫn còn trong Indexer để pull (FR-022b). Rule 100405
  DEFERRED (T086).
- Đo thật (Thay đổi 2026-11-28, đo S1/S5): SOAR trả **202 ngay lần 1** cho 90/90 alert.

#### 5.1.3 Dedup theo `X-SOC-Alert-Id`

Bên nhận **khử trùng lặp theo `X-SOC-Alert-Id`** (= `id` của alert; có thể nhận lại khi thử lại). Đây là khóa
duy nhất để chống xử lý trùng.

### 5.2 Pull đối soát (Indexer)

Nhóm SOAR dùng **một tài khoản dùng chung** `soar` (user Indexer, role `soar_read`): đọc `wazuh-alerts-*` → 200,
ghi → 403. Không cấp tài khoản Wazuh API cho pull, không RBAC pull (T081 DEFERRED; data-model §10).

### 5.3 Active Response API (`contracts/active-response-api.md`, contract **v1.1.0**, 2026-12-01)

SOAR gọi Wazuh API `:55000` để chặn một IP, bằng tài khoản **`soar_response`** (id 100, `allow_run_as=false`),
RBAC `rbac_mode=white`.

| Agent | OS | `agents_list` | `command` | Cơ chế chặn | Alert chặn / gỡ / lỗi |
|---|---|---|---|---|---|
| web01 | Ubuntu | `001` | `firewall-drop` (→ `firewall-drop900`) | iptables `INPUT` + `FORWARD` `-s <IP>/32 -j DROP` (chiều vào) | **651** / **652** / **100150** |
| dc01 | Windows Server 2022 | `002` | `netsh` (→ `netsh900`, `netsh.exe`) | Windows Firewall: 2 rule `WAZUH ACTIVE RESPONSE BLOCKED IP` (**In** + **Out**), `RemoteIP <IP>/32`, Block, mọi profile | **100151** / **100152** / **100150** |

RBAC `soar_response`:
- Policy `soar_response_ar_command` (id 100): `{"actions":["active-response:command"],"resources":["agent:id:001","agent:id:002"],"effect":"allow"}`
- Policy `soar_response_agent_read` (id 101): `{"actions":["agent:read"],"resources":["agent:id:001","agent:id:002"],"effect":"allow"}`

**Bắt buộc khi gọi** (contract §3):
- IP **phải** nằm ở `alert.data.srcip`. Đặt ở `arguments` thì không chặn được gì và sinh alert 100150.
- **Luôn truyền `agents_list`** (`001` = web01, `002` = dc01). Bỏ → Wazuh gửi tới cả hai agent (cấm dùng).
  **Mỗi lần gọi chỉ một agent**.
- `command` là `firewall-drop` (001) hoặc `netsh` (002). Không dùng dạng `!firewall-drop` / `!netsh.exe` (không
  timeout → không tự gỡ; firewall-drop gọi lặp làm rule iptables nhân đôi).
- URL kiểm bằng `root-ca.pem` (SHA-256
  `1C:48:2D:F7:1F:2B:B2:5D:2B:88:05:8F:FF:31:97:E2:CC:52:EA:A3:FC:97:6A:3A:6D:0E:EF:FB:AE:72:B9:65`),
  **không dùng `-k`**. Token JWT hết hạn sau 900 s.

**Auto-unblock**: Wazuh tự gỡ sau **900 s = 15 phút** (`<active-response>` không có `<level>/<rules_id>` → chỉ
chạy khi gọi API); hết giờ → 652 (web01) / 100152 (dc01). Gọi trùng khi đang chặn → `check_keys` → `abort`,
không tạo rule trùng, **đặt lại đồng hồ 900 s**, alert chặn vẫn bắn.

**Phản hồi (contract §4)**: `error:0` chỉ nghĩa là **đã gửi** tới agent. Để xác nhận đã chặn, SOAR phải thấy 651
(001) hoặc 100151 (002) **có** `data.srcip`, và không có 100150 cùng agent cùng giây. Agent offline → 200,
`error:1`, `failed_items` mã **1707**. Agent ngoài phạm vi (000, 003…) → **403**, `error:4000`.

### 5.4 ADR-63 — `SOAR_EDR_RULE_IDS` (trích nguyên văn, `docs/01-ky-thuat/decisions.md` 2026-12-03)

> | 2026-12-03 | **ADR-63 (phía SOAR) — Phạm vi Active Response mở rộng**: thay vì chỉ S4 (100120) + S7 (100301), giờ cũng bao gồm S1 (100101) + S2 (100103, 100110) → `SOAR_EDR_RULE_IDS` ghi **100101, 100103, 100110, 100120, 100301**. Quy tắc AR: timeout luôn **900 s = 15 phút** (firewall-drop trên web01, netsh trên dc01), trigger bằng API từ SOAR (giống S4/S7 cũ). **Lý do mở rộng**: chứng minh khả năng AR không chỉ brute-force mà còn detection dựa trên threshold (XSS nhiều/WAF block nhiều = AR → chặn source IP 15 phút). **Hạn chế**: S1 (SQLi lẻ, không trigger brute-force threshold), S5 (quét port WAN-sim, 100201/100202–100206, chỉ nguồn không gọi AR), S6 (port check từ kali, không có payload web). |

### 5.5 Schema alert chung (`contracts/alert.schema.json`)

Định dạng alert chung cho pull (Indexer `_source`) và push (webhook body) — là alert Wazuh nguyên văn; schema chỉ
cam kết các trường liệt kê, trường khác có thể xuất hiện thêm.

- **`required`** (cấp cao nhất): `timestamp`, `id`, `rule`, `agent`, `manager`.
- `rule.required`: `id`, `level`, `description`, `groups`. `rule.id` tùy chỉnh của lab nằm trong 100100–100499.
  `rule.level`: integer 0–15. `rule.mitre`: object có `id`/`tactic`/`technique` (mảng chuỗi).
- `agent.required`: `id`, `name`. `agent.id` `"000"` = chính manager (nguồn syslog firewall, log nội bộ
  wazuh01). `agent.name` enum: `["wazuh01", "web01", "dc01"]`.
- `data` (tùy nguồn): `srcip`, `dstip`, `srcport`, `dstport`, `protocol`, `action`, `url`; `data.modsec`
  (`rule_id`, `action` enum `["denied","warning"]`, `status`, `msg`); `data.win` (có với alert dc01):
  `win.system` (`eventID`, `computer`), `win.eventdata` (`targetUserName`, `subjectUserName`, `ipAddress`,
  `targetSid`).

> **Liên hệ case study**: schema `data.win.eventdata.ipAddress` chính là field mà rule 100301 dùng trong
> `<same_field>` (§3.4, §4.1) — IP nguồn thật của sự kiện 4625, trong khi `data.srcip` vắng mặt.

---

## Phụ lục — Trạng thái rule đã trích XML

| File XML | Rule đã trích nguyên văn |
|---|---|
| `100100-web.xml` | 100101, 100103, 100110, 100119, 100120 |
| `100150-active-response.xml` | 100150, 100151, 100152 |
| `100200-firewall.xml` | 100200, 100201, 100202, 100203, 100204, 100205, 100206 |
| `100300-ad.xml` | 100301, 100304, 100305 |

**Tổng: 18/18 rule yêu cầu đã trích XML thành công. Không có rule nào phải ghi TODO.**

---

*Tài liệu này mô tả trạng thái detection của hạ tầng tới commit gần nhất (2026-12-06). Mọi XML/số liệu trích
nguyên văn từ file thật trong repo. Quyết định kiến trúc chính thức: `docs/01-ky-thuat/decisions.md`. Kiến trúc tổng quan:
`docs/01-ky-thuat/architecture.md`.*
