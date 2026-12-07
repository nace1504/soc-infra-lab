# Triển khai chi tiết (how-to) — SOC infra lab

> Phụ lục báo cáo: **đã cấu hình cái gì, bằng lệnh/bước gì**. Không phải thiết kế (xem
> [`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md`](architecture.md)), không phải kết quả test (xem [`docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`](test-plan.md),
> [`docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md`](scenarios/)). Mỗi bước trích đúng tên script/file + dòng lệnh chính trong repo (không chép
> nguyên file dài). Thứ tự theo task gốc `specs/001-soc-infra-lab/tasks.md` (mã T0xx).

## 0. Mô hình triển khai chung

- **Script host (PowerShell)** ở [`scripts/host/`](../scripts/host/) điều khiển VMware qua `vmrun`; module chung
  [`LabCommon.psm1`](../scripts/host/LabCommon.psm1) (đọc `.env`, đường `.vmx`, SSH helper). Bí mật nằm ở `.env`
  (host) / `.env.wazuh01` (trên VM), **không** commit (`.env.example` là mẫu).
- **Nạp mã lên wazuh01**: [`scripts/host/sync-to-wazuh01.ps1`](../scripts/host/sync-to-wazuh01.ps1) scp cây
  `configs/ scripts/ tests/` + `.env.wazuh01` lên staging, rồi [`scripts/wazuh01/bootstrap-opt.sh`](../scripts/wazuh01/bootstrap-opt.sh)
  cài vào `/opt/soc-lab` (root:root), render `/etc/sudoers.d/soc-lab` (**NOPASSWD giới hạn** đúng các script cần).
- **Tên/ID cố định**: agent Wazuh **001 = web01**, **002 = dc01**; manager/Indexer `10.10.40.10`; fw01 các vùng
  `.254`. Rule tùy chỉnh ở [`configs/wazuh/rules/`](../configs/wazuh/rules/).

---

## 1. fw01 — OPNsense 26.7 (router/firewall)

Cấu hình **qua GUI/console** theo runbook [`docs/phu-luc/runbook-chi-tiet.md`](runbooks/T022-fw01.md) (dựng VM) và
[`docs/phu-luc/runbook-chi-tiet.md`](runbooks/T027-fw01.md) (T027+T028: danh tính, interface, rule, NTP, syslog). Trạng
thái chốt: [`docs/phu-luc/snapshot-he-thong.md`](snapshots/fw01.md) (`01-policy`).

1. **Dựng VM + NIC** (`vmx-nic-map.ps1 -Vm fw01 -SetStaticMac`): 4 NIC `e1000`, MAC tĩnh `00:50:56:0A:01:<VMnet>`,
   `rtc.diffFromUTC="0"` (FreeBSD coi RTC = UTC), **không** NIC NAT/bridged. *Mục đích*: 4 vùng tách biệt, giờ UTC.
2. **Gán interface** (T027 §3): WAN `em0` 10.10.10.254/24, DMZ `em1` 10.10.20.254/24, INT `em2` 10.10.30.254/24,
   SOC `em3` 10.10.40.254/24; **WAN bỏ tick** *Block private networks*/*Block bogon networks* (WAN-sim là RFC1918
   → nếu để tick sẽ chặn hết kali01 trước mọi rule); IPv6 tắt.
3. **Danh tính + quản trị** (T027 §1–2): hostname `fw01`, domain `lab.local`, timezone `Etc/UTC`; GUI HTTPS 443 +
   SSH **chỉ nghe vùng SOC**, SSH root **chỉ khoá** (`soc-lab_ed25519`), redirect HTTP tắt, **console có mật khẩu**.
4. **Tắt DHCP/Dnsmasq + Outbound NAT** (T027 §4): lab dùng IP tĩnh, không NAT giữa các vùng → mọi lưu lượng lộ rõ.
5. **Alias** (T027 §5 → [`configs/opnsense/aliases.md`](../configs/opnsense/aliases.md)): `LAB_WAN/DMZ/INT`,
   `HOST_MGMT=10.10.40.1`, `WAZUH`, `WEB01`, `DC01`, `TAILNET=100.64.0.0/10`, `P_AGENT=1514,1515`… (16 alias).
6. **Ma trận chính sách P01–P15** (T027 §6–10): rule theo vùng, mỗi interface kết thúc bằng **block-all có log**;
   P15 floating `quick` chặn `TAILNET`/`NAT_VMNET` từ WAN/DMZ/INT (đứng trước mọi rule). Bảng
   **UUID ↔ Pxx ↔ pf#** + bằng chứng: [`docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`](network/policy-matrix.md). Ví dụ: P01 (WAN→WEB01
   tcp 80/443), P02 (WAN block-all + log), P03 (web01→wazuh01 1514/1515), P05 (DMZ→INT block → nguồn alert 100204),
   P15 (block TAILNET). *Mục đích*: default-deny giữa vùng; filterlog của block là nguồn rule 100200–100206.
7. **NTP + syslog** (T027 §11): Network Time phục vụ DMZ/INT/SOC bằng **refclock LOCAL `127.127.1.0` + orphan 12**
   (không có NTP Internet → xoá `*.opnsense.pool.ntp.org`); *System → Logging → Remote*: TCP 514 **BSD/RFC3164**
   (bỏ tick RFC5424) tới `10.10.40.10`. *Mục đích*: cấp giờ nội bộ + đẩy `filterlog` về Wazuh (decoder `pf`).
8. **Timesync tự động** (2026-12-05, [`scripts/host/lab-up.ps1`](../scripts/host/lab-up.ps1) bước 9): sau khi VM lên,
   host so `date -u +%s` của fw01; lệch ≥ 5 s → `ssh root@… "date -u -f %s <epoch>"`. *Mục đích*: fix drift sau host
   sleep (NTP `.LOCL.` không tự sửa — xem `threat-model.md` R-OPS1).

## 2. wazuh01 — Ubuntu 22.04 + Wazuh 4.14.11 all-in-one + Tailscale

Cài bằng script `/opt/soc-lab/scripts/wazuh01/` (chạy root, idempotent). Trạng thái:
[`docs/phu-luc/snapshot-he-thong.md`](snapshots/wazuh01.md).

### 2.1 OS, mạng, biện pháp bù egress
1. **Netplan** [`render-netplan.sh --apply`](../scripts/wazuh01/render-netplan.sh): render `/etc/netplan/50-lab.yaml`
   từ template + `.env.wazuh01` (`WAZUH_MGMT_IFACE` SOC 10.10.40.10, `WAZUH_NAT_IFACE` NIC NAT VMnet8), tắt cấu hình
   mạng cloud-init. *Mục đích*: cố định mgmt + NIC NAT riêng cho Tailscale.
2. **Egress hardening** [`harden-egress.sh --apply`](../scripts/wazuh01/harden-egress.sh): áp
   `configs/wazuh01-os/` — `ufw` (before.rules/user-rules), drop-in systemd `tailscaled` (`10-soc-egress.conf`),
   `sysctl` `net.ipv4.ip_forward=0`, Tailscale `--netfilter-mode=off`. Chỉ cho **cgroup `tailscaled`** ra
   `tailscale0` (TCP 443 + DNS tới dải tailnet `100.64.0.0/10`); vào chỉ 55000/9200. Gài **dead-man 240 s** tự hoàn
   tác nếu mất SSH. *Mục đích*: wazuh01 là VM **duy nhất** ra ngoài, và chỉ Tailscale mới ra được.
3. **Cửa sổ apt** `harden-egress.sh --open-apt --minutes N`: tạm mở TCP 80/443 + DNS cho mọi tiến trình để cài gói,
   **tự đóng** sau N phút. *Mục đích*: cài Wazuh/Tailscale cần Internet, nhưng có kiểm soát thời gian.

### 2.2 Cài Wazuh (T031–T033)
4. **Cert SAN** [`gen-certs.sh`](../scripts/wazuh01/gen-certs.sh): ký lại 3 cert node trong
   `wazuh-install-files.tar` để SAN gồm `IP:10.10.40.10, IP:$WAZUH_TAILNET_IP, DNS:$WAZUH_TAILNET_FQDN, DNS:wazuh01`
   (giữ nguyên khoá + subject). *Mục đích*: SOAR kiểm TLS qua tailnet bằng root CA, không `-k`.
5. **Cài** [`install.sh`](../scripts/wazuh01/install.sh): tải `wazuh-install.sh` bản 4.x mới nhất, cài từng thành
   phần `--wazuh-indexer`/`--wazuh-server`/`--wazuh-dashboard -i`; heap Indexer `-Xms1g -Xmx1g`, `network.host:
   0.0.0.0` publish `10.10.40.10`; thay cert API bằng `wazuh-server.pem` (SAN T031); `apt-mark hold` + tắt repo.
6. **Đổi mật khẩu + ISM** [`secure.sh`](../scripts/wazuh01/secure.sh): `wazuh-passwords-tool.sh` đặt mật khẩu
   admin/kibanaserver/API wazuh/wazuh-wui từ `.env.wazuh01`; PUT ISM `soc-lab-alerts-30d` (xoá `wazuh-alerts-*` sau
   30 ngày); `logall_json → no`. Kiểm: admin mặc định → 401, admin `.env` → 200. *Mục đích*: FR-028 + giữ dung lượng.

### 2.3 Rule, Active Response, webhook (T034/T084/T085) — [`configure.sh`](../scripts/wazuh01/configure.sh)
7. **`<remote>` syslog** TCP 514 chỉ từ `10.10.40.254` (fw01); tắt `vulnerability-detection` (cần feed Internet).
8. **Cài rule/decoder lab**: copy `configs/wazuh/rules/*.xml` → `/var/ossec/etc/rules/`. Bộ rule:
   - [`100100-web.xml`](../configs/wazuh/rules/100100-web.xml): **100101** SQLi (`<if_sid>30401</if_sid><match>SQL
     Injection</match>`), **100103** XSS (`<match>XSS</match>`), **100110** WAF 403 (`if_sid 30411`), **100119** POST
     /login.php → **100120** (`frequency=10 timeframe=60 ignore=60 same_source_ip`).
   - [`100200-firewall.xml`](../configs/wazuh/rules/100200-firewall.xml): **100200** (`if_sid 87701`), **100201**
     quét cổng (`frequency=15 timeframe=60`, `<srcip>10.10.10.0/24</srcip>` chỉ nguồn WAN), **100202–100206** vi phạm
     vùng (mỗi cặp `srcip`/`dstip`).
   - [`100300-ad.xml`](../configs/wazuh/rules/100300-ad.xml): **100301** brute force SMB (`if_matched_sid 60122`,
     `frequency=8 timeframe=120`), **100304** (lv12, eventID 4728/4732/4756 + nhóm đặc quyền), **100305** (4720).
   - [`100150-active-response.xml`](../configs/wazuh/rules/100150-active-response.xml): **100150** AR lỗi srcip
     (`if_sid 650`), **100151/100152** netsh add/delete (`if_sid 657`).
9. **Integration webhook** (chèn vào `ossec.conf`): hai khối `custom-socwebhook` → `SOAR_WEBHOOK_URL` — khối 1
   `<level>10</level>`, khối 2 `<rule_id>651,652,100150,100151,100152</rule_id>` (kết quả AR). HTTPS → verify bằng
   `soar-webhook-ca.pem`. Sender [`custom-socwebhook.py`](../configs/wazuh/integrations/custom-socwebhook.py) ký
   HMAC (V1 + V2) + retry 2/4/8 s.
10. **Active Response** (chèn vào `ossec.conf`): hai khối `<active-response>` **không** `<level>/<rules_id>` (chỉ
    chạy khi SOAR gọi API) — `firewall-drop`→agent **001**, `netsh`→agent **002**, `timeout 900`. Kiểm cú pháp
    `wazuh-analysisd -t` trước khi restart. *Mục đích*: cung cấp API chặn/gỡ IP cho SOAR (xem
    `contracts/active-response-api.md`).
11. **Mock receiver** (nếu `SOAR_WEBHOOK_MOCK=1`): systemd `soc-webhook-mock` chạy
    [`webhook-mock.py`](../configs/wazuh/integrations/webhook-mock.py) trên `127.0.0.1`, `Restart=always`.

### 2.4 Tailscale + RBAC
12. **Join tailnet** [`tailscale-join.sh`](../scripts/wazuh01/tailscale-join.sh) (trong cửa sổ provisioning, auth
    key qua **stdin** — không ghi đĩa/không tty): cài từ repo apt chính thức, `tailscale up` với cờ cố định
    (= [`configs/wazuh01-os/tailscale-up.args`](../configs/wazuh01-os/tailscale-up.args)): `--advertise-tags=tag:wazuh
    --advertise-routes= --accept-routes=false --ssh=false --netfilter-mode=off`. *Mục đích*: chỉ 1 VM vào tailnet,
    không làm router/exit node.
13. **ACL tailnet** [`configs/tailscale/policy.hujson`](../configs/tailscale/policy.hujson): default-deny, đúng 3
    luồng — `tag:soar→tag:wazuh:55000,9200` (T01/T02), `tag:wazuh→tag:soar:$SOAR_WEBHOOK_PORT` (T03) + khối `tests`
    accept/deny (render bằng [`tailscale-policy-render.ps1`](../scripts/host/tailscale-policy-render.ps1), dán tay vào
    admin console).
14. **RBAC `soar_response`** [`soar-response-rbac.sh`](../scripts/wazuh01/soar-response-rbac.sh): tạo user
    `soar_response` (`allow_run_as=false`), 2 policy — `active-response:command` + `agent:read` — **chỉ** trên
    `agent:id:001`, `agent:id:002`; `rbac_mode=white`. *Mục đích*: SOAR gọi AR với quyền tối thiểu theo agent (giới
    hạn: không khoá được theo tên lệnh — `threat-model.md` R-AR1).

## 3. web01 — Ubuntu 22.04 + Nginx→Apache mod_security2 + CRS 3.3.2 + DVWA (agent 001)

Dựng VM: [`docs/phu-luc/runbook-chi-tiet.md`](runbooks/T023-web01.md). Cấu hình WAF/DVWA/agent:
[`tests/web01/t046-run.sh`](../tests/web01/t046-run.sh) (chạy root trong cửa sổ provisioning).

1. **Khoá SSH + NIC NAT** [`scripts/web01/t023-finish.sh`](../scripts/web01/t023-finish.sh): tắt
   `PasswordAuthentication` (drop-in `10-soc-nopass.conf`, có **hoàn tác tự động** nếu phiên khoá mới không vào được);
   bật link `ens33` không địa chỉ để đọc carrier (lab-netcheck).
2. **Gói**: `apt-get install nginx apache2 libapache2-mod-php php-mysql php-gd libapache2-mod-security2
   modsecurity-crs mariadb-server` (Ubuntu 22.04 **không** có ModSecurity cho Nginx → WAF đặt ở Apache).
3. **DVWA**: `git clone` DVWA vào `/var/www/dvwa`, `config.inc.php` (db `127.0.0.1`, `default_security_level=low`),
   tạo DB MariaDB. *Mục đích*: ứng dụng bia cho S1/S2/S4.
4. **WAF**: `SecRuleEngine On` (`/etc/modsecurity/modsecurity.conf`), CRS mặc định; Apache nghe `127.0.0.1:8080`
   (`Listen 127.0.0.1:8080`), vhost DVWA bật `security2 remoteip headers` + `RemoteIPHeader X-Forwarded-For`
   (ModSecurity thấy IP client thật). *Mục đích*: chặn/log SQLi/XSS, ghi IP nguồn.
5. **Nginx reverse proxy** `:80 → 127.0.0.1:8080` (`proxy_set_header X-Forwarded-For $remote_addr`). *Mục đích*:
   mọi request web qua WAF, không có đường vòng (Apache chỉ nghe localhost).
6. **Agent Wazuh** (`WAZUH_MANAGER=10.10.40.10 WAZUH_AGENT_NAME=web01`), `apt-mark hold`; thêm `<localfile>`:
   `/var/log/nginx/access.log` (syslog), `/var/log/apache2/error.log` (apache = dòng ModSecurity),
   `/var/log/apache2/access.log`. `Restart=always` cho mọi dịch vụ. *Mục đích*: đẩy log WAF/web về SIEM.

## 4. dc01 — Windows Server 2022, AD `corp.internal` (agent 002)

Dựng VM: [`docs/phu-luc/runbook-chi-tiet.md`](runbooks/T024-dc01.md). Trạng thái AD:
[`docs/phu-luc/snapshot-he-thong.md`](snapshots/dc01.md) (`20-demo-ready`).

1. **VM + OS** (T024): Win Server 2022 Eval build 20348.587, 1 NIC `e1000e` VMnet4 `10.10.30.10/24` gw
   `10.10.30.254`, DNS tự trỏ `10.10.30.10`; **không** NIC NAT; `tools.syncTime=FALSE`, timezone trùng host; RDP 3389
   bật (`fDenyTSConnections 0` + `Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'`). Mật khẩu Administrator đổi.
2. **Promote AD** (T070–T075, "chế độ nhanh"): `Install-WindowsFeature AD-Domain-Services` + promote rừng
   `corp.internal`; DNS AD; 3 user mẫu (`alice/bob/carol`) + `it_admin`. *Mục đích*: domain mô phỏng cho S7/S8.
3. **Audit policy**: bật **4625** (đăng nhập thất bại), **4720** (tạo user), **4728/4732** (thêm nhóm) — theo
   `docs/phu-luc/snapshot-he-thong.md` ("auditpol bật 4625/4720/4728/4732"); **bỏ** 4740 (khoá tài khoản) và Sysmon.
4. **Agent Wazuh** 4.14.11 → `10.10.40.10`, kênh **Security (eventchannel)**. *Mục đích*: đẩy event AD về SIEM cho
   rule 100301/100304/100305.
5. **Active Response `netsh`**: do khối `<active-response>` trên manager (agent 002) — Windows Firewall tạo 2 rule
   In+Out khi SOAR gọi API; `netsh.exe` có sẵn trong `ossec.conf` mặc định (xem §2.3 bước 10).

> **TODO**: các bước 2–3 (promote AD + `auditpol`) được ghi trong runbook/snapshot nhưng **không có script dạng
> file** trong repo (làm thủ công "chế độ nhanh"); nếu báo cáo cần lệnh PowerShell nguyên văn (vd dòng `auditpol
> /set /subcategory:…`) thì **cần bổ sung — không tìm thấy nguồn trong repo**.

## 5. kali01 — Kali 2024.4 (máy tấn công, dual-homed)

Dựng VM + mạng: [`docs/phu-luc/snapshot-he-thong.md`](snapshots/kali01.md). **Miễn trừ log Wazuh** (không agent —
constitution III).

1. **Dual-NIC** (2026-11-30): `eth0` VMnet2 `10.10.10.66/24` (WAN-sim, luôn bật); `eth2` VMnet4 `10.10.30.66/24`
   (Internal, **autoconnect=no** — chỉ bật ở profile `ad`); `ethernet1` NAT `startConnected=FALSE`;
   `net.ipv4.ip_forward=0` (`/etc/sysctl.d/99-soc-no-forward.conf`). *Mục đích*: tấn công web từ WAN (S1–S6) và AD từ
   Internal (S7–S8) mà không làm router.
2. **Bật/tắt eth2 theo profile**: [`lab-up.ps1`](../scripts/host/lab-up.ps1) bước 8 → `nmcli connection up/down
   lab-vmnet4` (qua `/etc/sudoers.d/soc-lab-nmcli` NOPASSWD hẹp). *Mục đích*: profile `web` → kali qua fw01 (sinh
   100202); profile `ad` → kali chạm thẳng Internal.
3. **SSH chỉ khoá**, mật khẩu user `kali` đã đổi. SSH từ host qua rule fw01 **P10k** (`HOST_MGMT → KALI01:22`).
4. **Công cụ tấn công** dùng trong [`tests/kali01/scenarios.sh`](../tests/kali01/scenarios.sh): `curl`+`sqlmap`
   (S1), `curl` (S2), `hydra` (S4), `nmap` (S5), `/dev/tcp` (S6), `netexec/nxc` (S7), `net rpc` (S8). Chi tiết lệnh
   từng kịch bản: [`docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md`](scenarios/).

---

*Mọi IP trong tài liệu là dải lab RFC1918 (10.10.x.x); giá trị tailnet thật/mật khẩu nằm ở `.env` (không commit) và
đã redact khỏi repo — xem `docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md` §6.4.*
