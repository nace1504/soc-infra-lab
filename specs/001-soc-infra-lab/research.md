# Research: Hạ tầng SOC mô phỏng doanh nghiệp trên VMware

Mỗi mục có dạng **Decision** / **Rationale** / **Alternatives considered**. Mục "Rủi ro / cần xác minh
lúc dựng" là những điểm chưa thể khẳng định trên giấy; mỗi điểm có cách kiểm và phương án dự phòng, nên
không chặn việc bắt đầu triển khai.

---

## R-01. Ghim phiên bản

> **Thay đổi (2026-11-26)**: phiên bản cài thật ghi ở `docs/phu-luc/phien-ban-va-tien-do.md` (Wazuh 4.14.11 `apt-mark hold`, Tailscale 1.104.7 hold, OPNsense 26.7, CRS 3.3.2 gói Ubuntu); Sysmon không dùng.

- **Decision**: Chốt một bản cụ thể cho từng thành phần vào lúc dựng và ghi vào `docs/phu-luc/phien-ban-va-tien-do.md`:
  OPNsense, Wazuh (manager = indexer = dashboard = agent, cùng một bản minor), CRS, DVWA commit, Sysmon,
  cấu hình Sysmon, Kali, ISO Windows. Không nâng cấp giữa chừng nếu không có lý do và ghi changelog.
- **Rationale**: Constitution (Ràng buộc kỹ thuật) cấm "latest" mơ hồ. Plan viết trước khi tải bản cài
  nên không ghi số bản cụ thể ở đây được; ràng buộc tối thiểu là Wazuh 4.x và Tailscale cho Linux (gói
  apt chính thức) cài trong `wazuh01` (R-14).
- **Alternatives considered**: ghi số bản ngay trong plan — có nguy cơ ghi bản không còn tải được hoặc
  sai; dùng "latest" — vi phạm constitution.

## R-02. Cài gói / tải ISO khi lab phải cô lập

- **Decision**: **Cửa sổ NAT provisioning, từng VM một**.
  1. ISO (OPNsense, Ubuntu, Windows Server, Kali) và các file cài Windows (Sysmon *(Thay đổi 2026-11-26: bỏ)*, Wazuh agent MSI) được
     tải **trên host**; file cho Windows đưa vào VM bằng `vmrun CopyFileFromHostToGuest` (không cần mạng).
  2. VM Linux có thêm NIC thứ hai trên VMnet8 (NAT), `startConnected = FALSE`. Khi cần cài gói:
     `lab-provision.ps1 -Vm web01 -Open` (ngắt `wazuh01/ethernet1`, kết nối `web01/ethernet1`) → `apt install` / tải CRS, DVWA, gói Wazuh →
     `-Close` → snapshot. Script ghi thời gian mở/đóng vào `docs/01-ky-thuat/snapshots/<vm>.md`.
  3. Điều kiện trong lúc mở cửa sổ: chỉ 1 VM có NIC kết nối trên VMnet8 — **`wazuh01/ethernet1` phải đang
     ngắt** khi mở cửa sổ cho VM khác (VMnet8 là mạng NAT duy nhất, R-19); `kali01` tắt (trừ khi chính nó
     đang provision, khi đó nó không nối WAN-sim); trên `web01`, Nginx/Apache chưa bật DVWA.
  4. Riêng `wazuh01`: NIC NAT là NIC lâu dài (kênh tích hợp), nhưng `ufw` chặn outbound trừ `tailscaled`.
     Cửa sổ provisioning của `wazuh01` = `harden-egress.sh --open-apt` (cho phép tạm outbound 80/443 cho apt,
     log thời gian) → cài/cập nhật → `--close` → `egress-check.sh` PASS → snapshot.
  5. `tests/host/lab-netcheck.ps1 -Mode Provision -Vm <vm>` PASS trong cửa sổ (NIC kênh của `wazuh01` ngắt,
     chỉ `<vm>` trên VMnet8, `kali01` tắt); `-Mode Run` PASS (không NIC bridged; `wazuh01/ethernet1` kết nối
     và là NIC duy nhất trên VMnet8; không cửa sổ nào đang mở) là điều kiện bắt buộc để `lab-up.ps1` giữ
     profile chạy.
  6. Sau baseline, cập nhật gói chỉ làm lại theo đúng quy trình này.
- **Rationale**: Constitution I đã cho phép đúng cơ chế này ("NAT tạm thời trên một VM cụ thể, ghi lại,
  tắt trước attack-simulation") nên **không cần ngoại lệ mới**. Đi NAT trực tiếp từ VM (thay vì qua
  OPNsense) giữ cho firewall không bao giờ có đường ra Internet.
- **Alternatives considered**:
  - *Mirror offline (apt-mirror, repo Wazuh cục bộ)*: phải tải và lưu rất nhiều gói, cần thêm đĩa/VM,
    khó cập nhật — loại vì chi phí lớn so với một lab đồ án.
  - *Cho OPNsense có cổng NAT ra Internet và route tạm*: tạo đường từ mọi vùng ra ngoài, dễ quên đóng —
    loại.
  - *apt-offline / tải .deb thủ công*: phụ thuộc giải quyết dependency tay, không tái lập — loại.

## R-03. Mạng ảo VMware

- **Decision**: 4 VMnet custom: VMnet2 = WAN-sim, VMnet3 = DMZ, VMnet4 = Internal, VMnet5 = SOC/Mgmt. Tắt
  DHCP của VMware trên cả 4; chỉ VMnet5 có host virtual adapter (host = `10.10.40.1`). Địa chỉ đặt tĩnh.
  `fw01` có đúng 4 NIC (4 vùng); không có NIC bridged nào trong lab. VMnet8 (NAT của VMware) chỉ dùng
  cho NIC thứ hai của `wazuh01` (kênh tích hợp) và cửa sổ provisioning (R-02, R-19).
- **Rationale**: VMnet custom không có host adapter là L2 cô lập hoàn toàn; DHCP tắt để mọi địa chỉ có
  trong repo. Host adapter trên SOC cho phép xem dashboard (xem Complexity Tracking trong plan).
- **Alternatives considered**: host-only có adapter cho mọi VMnet — host trở thành cầu nối giữa các vùng,
  bỏ qua firewall — loại. LAN segment — không đặt host adapter được, không truy cập dashboard từ host — chỉ
  dùng nếu bỏ hẳn truy cập từ host.

## R-04. Firewall: OPNsense

- **Decision**: OPNsense, 1 vCPU / 2 GB. Rule theo interface, alias cho host/port, log mọi rule chặn và
  rule cho phép quan trọng. Trên interface WAN-sim **tắt** "Block private networks" và "Block bogon
  networks" (vì WAN-sim dùng dải RFC1918). GUI và SSH chỉ nghe trên SOC. Unbound làm DNS nội bộ (host
  override, không forward ra ngoài); NTP server cho mọi vùng (R-11).
- **Rationale**: xuất/nhập `config.xml` giúp tái lập, GUI rõ ràng để demo ma trận chính sách, filterlog
  cùng định dạng CSV như pfSense nên Wazuh có sẵn decoder, chạy tốt với 2 GB. (Kênh tích hợp không còn
  nằm trên OPNsense — R-14.)
- **Alternatives considered**: pfSense CE — tương đương, chọn OPNsense vì chu kỳ cập nhật và GUI; iptables/nftables trên Ubuntu — nhẹ hơn nhưng không có GUI để demo ma trận chính sách,
  tự viết nhiều hơn; VyOS — không có GUI.

## R-05. WAF: Nginx + ModSecurity v3 + OWASP CRS trên cùng `web01`

> **Thay đổi (2026-11-26)**: quyết định thực tế: **Nginx :80 reverse proxy → Apache `127.0.0.1:8080` + `mod_security2` + OWASP CRS 3.3.2 + DVWA**, thay cho Nginx + libmodsecurity3. CRS mặc định (`SecRuleEngine On`), không tinh chỉnh, không fail-closed riêng, không chuyển detect/block. Mỗi loại tấn công web có 1 rule Wazuh: 100101/100110 (SQLi), 100103 (XSS), 100120 (brute force). — lý do: Ubuntu 22.04 (jammy) không có gói `libnginx-mod-http-modsecurity`; `libapache2-mod-security2` + `modsecurity-crs` có sẵn.

- **Decision**: Nginx nghe `:80` (và `:443` tự ký nếu cần) làm reverse proxy tới Apache `127.0.0.1:8080`
  chạy DVWA; ModSecurity v3 (`libmodsecurity3` + `libnginx-mod-http-modsecurity` từ Ubuntu 22.04). CRS 4.x
  pin release, Paranoia Level 1, chế độ chấm điểm (anomaly scoring). Hai file cấu hình `mode-block`
  (`SecRuleEngine On`) và `mode-detect` (`SecRuleEngine DetectionOnly`), chuyển bằng `waf-mode.sh` + reload
  Nginx (FR-008). Audit log: `SecAuditEngine RelevantOnly`, `SecAuditLogFormat JSON`, `SecAuditLogType
  Serial` → mỗi transaction một dòng JSON. Fail-closed (FR-011): Apache chỉ nghe localhost; nếu Nginx
  chết thì cổng 80 không còn ai nghe — không có đường vòng tới DVWA.
- **Rationale**: gộp WAF với web server tiết kiệm 1 VM (≈ 1–2 GB) theo spec; nghe localhost đảm bảo mọi
  request từ WAN phải qua WAF.
- **Alternatives considered**: VM WAF riêng — đúng mô hình doanh nghiệp hơn nhưng vượt ngân sách RAM;
  Apache + mod_security2 — có thể chạy chung Apache với DVWA nhưng mất tính "reverse proxy đứng trước";
  SafeLine/BunkerWeb — nặng hơn, ít tài liệu về tích hợp Wazuh.
- **Rủi ro / cần xác minh lúc dựng**:
  - *(Thay đổi 2026-11-26: không dùng — xem đầu R-05; thực tế CRS 3.3.2 + mod_security2)* CRS 4.x với `libmodsecurity3` bản của Ubuntu 22.04 (khá cũ). Kiểm: `nginx -t` + chạy S1–S4. Dự phòng:
    dùng CRS 3.3.x (gói `modsecurity-crs` của Ubuntu).
  - Wazuh JSON decoder không trích tốt **mảng object** `transaction.messages[]`. Vì vậy thêm nguồn thứ hai:
    Nginx `error.log`, nơi ModSecurity ghi mỗi rule khớp thành một dòng
    `ModSecurity: Access denied with code 403 ... [id "942100"] ... [msg "..."]` (chế độ chặn) hoặc
    `ModSecurity: Warning. ...` (chế độ detect). Rule phân loại tấn công/chặn-hay-qua dựa trên dòng này
    (decoder regex tuỳ chỉnh `0110-modsecurity.xml`); audit JSON vẫn được thu để có dữ liệu gốc đầy đủ.

## R-06. Thu log về Wazuh

> **Thay đổi (2026-11-26)**: agent web01 thu Nginx `access.log` (syslog, dòng thô), Apache `error.log` (format `apache`, dòng ModSecurity) và Apache `access.log`; **không** thu ModSecurity audit JSON. dc01: kênh Security, không Sysmon. fw01: syslog TCP 514.

- **Decision**:
  - `fw01` → syslog **TCP 514** tới `wazuh01` (định dạng BSD/RFC3164), `ossec.conf` có `<remote>`
    `connection=syslog`, `protocol=tcp`, `allowed-ips=10.10.40.254`.
  - `web01`: agent đọc `/var/log/nginx/access.log` (`apache` log format — Wazuh dùng chung decoder
    web-accesslog), `/var/log/nginx/error.log` (`syslog`), `/var/log/modsec_audit.json` (`json`).
  - `dc01`: agent đọc kênh `Security`, `System`, `Microsoft-Windows-Sysmon/Operational`,
    `Directory Service`.
  - `wazuh01` (manager tự đọc): `/var/ossec/logs/api.log`, log audit của Indexer, log của integration.
- **Rationale**: TCP thay vì UDP để giảm mất log khi tải cao (edge case brute force/quét); agent có buffer
  và tự gửi lại.
- **Alternatives considered**: UDP 514 — đơn giản nhưng mất gói không biết; Wazuh agent trên OPNsense
  (plugin `os-wazuh-agent`) — thêm thành phần, filterlog vẫn phải đọc như syslog; Filebeat/Logstash — thêm
  tầng không cần thiết.
- **Rủi ro / cần xác minh lúc dựng**: decoder `pf`/filterlog có sẵn của Wazuh có khớp đúng header syslog
  của OPNsense bản đã chọn không. Kiểm: `wazuh-logtest` với dòng log thật. Dự phòng: decoder tuỳ chỉnh
  `0100-opnsense-filterlog.xml` tách CSV filterlog (interface, action, srcip, dstip, dstport).

## R-07. Rule/alert tuỳ chỉnh

- **Decision**: ID 100100–100499 chia theo nhóm (web, firewall, AD, kênh tích hợp), danh mục ở
  data-model §6. Viết bằng `<if_group>`/`<field>`/`<frequency>`+`<timeframe>`+`<same_srcip/>` (hoặc
  `<same_field>`), không phụ thuộc cứng vào SID của rule có sẵn trừ khi đã kiểm bằng `wazuh-logtest`. Mỗi
  rule gắn `mitre` ID tương ứng. Mức độ: hành vi đơn lẻ 5–8, lặp lại/tương quan 10, dấu hiệu bị chiếm
  (DMZ → Internal, thêm vào Domain Admins, xoá log) 12.
- **Rationale**: dải ID 100000+ dành cho rule người dùng; dùng group/field bền hơn khi Wazuh đổi SID nội bộ.
- **Alternatives considered**: chỉ dùng rule có sẵn — không phân biệt "WAF chặn" vs "WAF cho qua", không có
  brute force DVWA, không có alert cho kênh tích hợp.

## R-08. Không mất log khi Wazuh tạm dừng (FR-018)

> **DEFERRED (không làm trong phạm vi này)**: kiểm FR-018 (T011 SP6, T102 V-07).

- **Decision**: Agent (`web01`, `dc01`): bật `<client_buffer>` (mặc định) và tăng `queue_size` đủ cho 10 phút.
  OPNsense: syslog-ng gửi TCP sẽ giữ tạm trong bộ đệm bộ nhớ khi mất kết nối.
- **Rationale / rủi ro**: Với agent, FR-018 được đáp ứng. Với syslog của OPNsense, bộ đệm syslog-ng là
  bộ nhớ và có giới hạn — **không đảm bảo tuyệt đối** cho firewall. FR-018 được giữ nguyên; phương án dự
  phòng được kiểm trước ở **spike SP6** (Phase 0 của tasks): plugin `os-wazuh-agent` trên OPNsense đọc
  filterlog cục bộ và có buffer như agent khác. Quyết định cuối (syslog TCP hay agent) ghi ở V-07 dựa trên
  kết quả SP6.
- **Alternatives considered**: agent Wazuh trên OPNsense (`os-wazuh-agent`) — phương án dự phòng, kiểm ở SP6;
  nới FR-018 cho firewall ("tra cứu được tại nguồn") — chỉ dùng nếu cả SP6 lẫn V-07 đều thất bại, qua
  `/speckit-specify`.

## R-09. Active Directory `dc01`

> **Thay đổi (2026-11-26)**: bản gọn: `corp.internal` (NetBIOS `CORP`), 3 user mẫu (alice, bob, carol) + `it_admin`; audit 4625/4720/4728/4732; chỉ agent Wazuh (**bỏ Sysmon**); S7 chỉ brute force **SMB** (bỏ Kerberos), S8 `net rpc` thêm user vào Domain Admins; rule 100301 (≥ 8 × 4625/120 s), 100304, 100305. Không có rule khoá tài khoản (4740). Evaluation hết hạn ~2027-05-24 — gia hạn trước hạn (T107). — lý do: phạm vi tối giản.

- **Decision**: Windows Server 2022 Evaluation, **Desktop Experience**, 2 vCPU / 3 GB. Forest `corp.internal`
  (NetBIOS `CORP`). Advanced Audit Policy (Success + Failure): Credential Validation, Kerberos Authentication
  Service, Kerberos Service Ticket Operations, Logon, Account Lockout, User Account Management, Security
  Group Management, Audit Policy Change. Lockout: ngưỡng 8 lần sai, thời gian 15 phút (alert brute force
  ở 5 lần sai xảy ra trước khi khoá, để thấy cả hai — US3). Sysmon với cấu hình sysmon-config đã pin.
  Event ID theo dõi: 4624, 4625, 4740, 4720, 4722, 4725, 4726, 4728, 4732, 4756, 4768, 4769, 4771, 1102.
- **Rationale**: Desktop Experience cho phép demo bằng ADUC/Event Viewer; 3 GB vẫn trong ngân sách profile
  `ad` (11 GB).
- **Alternatives considered**: Server Core (≈ 1 GB ít hơn) — nhẹ hơn nhưng khó demo trực quan cho hội đồng;
  có thể chuyển nếu thiếu RAM. Samba AD trên Linux — không sinh Windows Security Event, không sát doanh nghiệp.

## R-10. Attacker `kali01` và kịch bản

> **Thay đổi (2026-11-26)**: 7 kịch bản trong `tests/kali01/scenarios.sh` (S1, S2, S4–S8); S3 bỏ. Công cụ: curl, sqlmap, hydra, nmap, netexec, samba `net rpc`.

- **Decision**: Kali 2 vCPU / 2 GB. Hai profile NetworkManager `wan-sim` (10.10.10.66, gw 10.10.10.254) và
  `internal` (10.10.30.66, gw 10.10.30.254, DNS 10.10.30.10); `lab-up.ps1` sửa `ethernet0.vnet` trong
  `.vmx` (VMnet2 ↔ VMnet4) khi VM tắt. Công cụ: `curl`, `sqlmap`, `hydra`, `nmap`, `netexec`/`crackmapexec`,
  `impacket`, `kerbrute`. Mỗi kịch bản là một script tham số hoá, in ra lệnh và mốc thời gian để đưa vào
  evidence.
- **Rationale**: assume breach cho AD (spec) mà không mở WAN → Internal.
- **Alternatives considered**: hai VM attacker (WAN + Internal) — tốn thêm 2 GB; Kali hai NIC đồng thời —
  Kali thành cầu nối WAN ↔ Internal bỏ qua firewall — loại.

> **Thay đổi (2026-11-30) — đảo quyết định trên**: kali01 **dual-homed** (`ethernet0` VMnet2 `10.10.10.66`,
> `ethernet2` VMnet4 `10.10.30.66`, NM `lab-vmnet2`/`lab-vmnet4`), không chuyển VMnet theo profile nữa. Rủi ro "cầu nối"
> được khoá bằng `net.ipv4.ip_forward=0` + `net.ipv6.conf.all.forwarding=0` (`/etc/sysctl.d/99-soc-no-forward.conf`):
> kali không chuyển tiếp gói giữa 2 vùng. Lý do đổi: việc đổi IP + `.vmx` bằng tay để lẫn cấu hình (2026-11-29/30 kali
> mang IP AD trên VMnet2 → lab-netcheck FAIL → kênh SOAR bị ngắt). Hệ quả: lưu lượng kali → `10.10.30.0/24` đi thẳng L2,
> **không qua fw01** (xem `docs/phu-luc/nhat-ky-quyet-dinh.md`). → Sửa cùng ngày: `lab-vmnet4` autoconnect=no, **chỉ bật ở profile `ad`**
> (`lab-up.ps1`), profile `web` tắt → S6 tới dc01 lại đi qua fw01 (100202).

## R-11. Đồng bộ thời gian (FR-017)

> **DEFERRED (không làm trong phạm vi này)**: chrony wazuh01 (T037), V-02 (T102), resync sau khi host ngủ (T108) — đồng hồ VM có thể lệch (đo được dc01 ~+5 s).

- **Decision**: `fw01` chạy NTP server (không upstream; dùng đồng hồ cục bộ, đồng bộ từ host qua VMware
  Tools lúc khởi động). Linux dùng `chrony` trỏ về gateway vùng mình; `dc01` là nguồn thời gian của domain,
  `w32tm /config /manualpeerlist:10.10.30.254 /syncfromflags:manual /reliable:yes`. Múi giờ mọi máy: UTC
  trong log, dashboard hiển thị Asia/Ho_Chi_Minh.
- **Alternatives considered**: mỗi VM đồng bộ với host qua VMware Tools — không có một nguồn duy nhất trong
  lab, DC vẫn cần NTP cho Kerberos.

## R-12. Interface cho SOAR/AI: pull

> **Thay đổi (2026-11-26)**: pull **chỉ** Wazuh Indexer `https://<wazuh01 tailnet>:9200`, index `wazuh-alerts-*`, **một** tài khoản dùng chung `soar` (role `soar_read`: đọc 200, ghi 403; role `readall` là reserved nên tạo role riêng). Không tạo user API `soar_ro`, không RBAC Wazuh API (T081 DEFERRED). Pull dùng để đối soát; push là luồng chính.

- **Decision**:
  - **Wazuh API** (`https://10.10.40.10:55000`, JWT): user `soar_ro`, role tuỳ chỉnh chỉ có action đọc
    (`agent:read`, `rules:read`, `decoders:read`, `manager:read`, `cluster:read`). Lưu ý: Wazuh API **không
    trả về alert**; alert lấy từ Indexer.
  - **Wazuh Indexer** (`https://10.10.40.10:9200`, basic auth): internal user `soar_reader`, role
    `soar_alerts_read` chỉ có `read`/`search` trên `wazuh-alerts-4.x-*`, `cluster_composite_ops_ro`; không
    đọc `wazuh-archives-*`, không ghi.
  - TLS: chứng chỉ tự ký do bộ cài Wazuh sinh; `root-ca.pem` (công khai) được giao cho nhóm SOAR/AI cùng
    gói bí mật, không commit (sinh lại mỗi lần dựng).
  - Indexer mặc định chỉ nghe localhost ở cài all-in-one → đặt `network.host: 10.10.40.10`.
  - Indexer và API nghe trên mọi interface (`network.host: 0.0.0.0` cho Indexer; API `host: 0.0.0.0`) vì IP
    tailnet chỉ có sau khi `tailscaled` lên; phạm vi truy cập do `ufw` giới hạn theo interface (R-18).
  - Chứng chỉ: sinh lại bằng `wazuh-certs-tool` với SAN gồm `10.10.40.10`, `${WAZUH_TAILNET_IP}`,
    `${WAZUH_TAILNET_FQDN}` (tên MagicDNS `wazuh01.<tailnet>.ts.net`); chứng chỉ của Wazuh API
    (`/var/ossec/api/configuration/ssl/`) ký bằng cùng root CA với cùng SAN. Nhờ vậy nhóm SOAR gọi bằng tên
    MagicDNS mà vẫn kiểm chứng chứng chỉ (`--cacert`), không cần `-k`.
  - Vì Tailscale chạy ngay trên `wazuh01` (không SNAT), `api.log` và audit Indexer ghi **IP tailnet thật**
    của thiết bị SOAR. Alert quy trách nhiệm theo cả tài khoản lẫn nguồn (data-model §6, rule 100406/
    100407/100409).
- **Rationale**: least privilege; Indexer là nơi có alert để truy vấn theo thời gian/rule.
- **Alternatives considered**: cấp tài khoản `admin` — vi phạm nguyên tắc V/VI; proxy API riêng — thêm
  thành phần phải viết và duy trì.

## R-13. Interface cho SOAR/AI: push (webhook)

> **Thay đổi (2026-11-26)**: integration `custom-socwebhook` (level ≥ 10). Header **`X-SOC-Signature: sha256=<hex HMAC-SHA256(SOAR_WEBHOOK_SECRET, raw body)>`, `X-SOC-Timestamp`, `X-SOC-Alert-Id`, `X-SOC-Rule-Id`** (thay `X-Lab-*`). Thử lại 3 lần khi lỗi mạng/5xx (thiết kế 1/5/15 s; **code đang chạy: 2/4/8 s** sau lần gửi đầu — xem `docs/phu-luc/phien-ban-va-tien-do.md`), 4xx không thử lại; bên nhận khử trùng theo `X-SOC-Alert-Id`. URL = `SOAR_WEBHOOK_URL` trong `.env` (đề xuất path `/wazuh`), HTTP qua tailnet. Hiện trỏ mock `127.0.0.1:8443/wazuh`.

- **Decision**: Wazuh `<integration>` với `name=custom-soar-webhook` (script Python trong
  `/var/ossec/integrations/`), `hook_url=${SOAR_WEBHOOK_URL}` (trỏ thẳng tên MagicDNS của thiết bị SOAR;
  `wazuh01` phân giải qua MagicDNS `100.100.100.100` nhờ `--accept-dns=true`; gói đi ra `tailscale0`), `level=${SOAR_WEBHOOK_MIN_LEVEL}` (mặc định
  8), `alert_format=json`, `api_key=${SOAR_WEBHOOK_SECRET}`. Script POST nguyên alert JSON, thêm header
  `X-Lab-Signature: sha256=<HMAC(secret, body)>` và `X-Lab-Alert-Id`; timeout 5 s, thử lại 3 lần; lỗi ghi
  vào `/var/ossec/logs/integrations.log` → rule 100405. `ossec.conf` được sinh từ template bằng
  `configure.sh` đọc `.env` (Wazuh không tự đọc biến môi trường).
- **Rationale**: integratord có sẵn, không thêm dịch vụ; HMAC cho phía nhận xác thực nguồn; rule lỗi webhook
  có level 7 < ngưỡng 8 nên không gây vòng lặp gửi alert về lỗi gửi alert.
- **Alternatives considered**: Shuffle/n8n trong lab — thuộc phạm vi SOAR của nhóm khác và tốn RAM;
  Logstash output HTTP — thêm thành phần JVM nặng.

## R-14. Kênh tích hợp: Tailscale trong `wazuh01`

> **Thay đổi (2026-11-26)**: T078 (`tailscale-policy-apply.ps1`) DEFERRED: ACL quản lý **tay** trong admin console; thiết bị nhóm SOAR (`soar-virtual-machine`) vào tailnet bằng auth key gắn `tag:soar`. T006 (kiểm ACL thực tế) chưa chạy. Không ghi IP thật / auth key vào tài liệu.

### Lịch sử quyết định

| Lần | Phương án | Vì sao bỏ |
|---|---|---|
| 1 (constitution 1.1.0) | WireGuard trên OPNsense, NIC bridged ra LAN, UDP 51820 | Phải mở NIC bridged + cổng UDP ra LAN thật; chỉ dùng được khi nhóm SOAR ở cùng LAN |
| 2 (constitution 2.0.0) | Tailscale subnet router trên host Windows, quảng bá `10.10.40.10/32`, relay `portproxy` cho webhook, agent trên host đọc log `tailscaled` | Host thành router vào SOC; SNAT làm Wazuh chỉ thấy `10.10.40.1`; cần relay + `/etc/hosts` trick cho webhook; chưa chắc subnet router trên Windows có cần bật IP forwarding không (phải spike); phải cài agent Wazuh lên máy cá nhân |
| **3 (constitution 3.0.0, chọn)** | **Tailscale trong `wazuh01`, NIC NAT riêng, egress chỉ cho `tailscaled`** | — |

### Decision

- **Tailnet & tag**: tailnet do nhóm hạ tầng quản trị (nên là tailnet riêng cho đồ án). `wazuh01` mang
  `tag:wazuh`; thiết bị SOAR mang `tag:soar`. Cả hai đăng ký bằng auth key có tag, dùng một lần, hết hạn
  ngắn, không commit. Máy host **không** tham gia tailnet của lab.
- **NIC**: `wazuh01/ethernet1` (`${WAZUH_NAT_IFACE}`) trên VMnet8 (NAT) với **IP tĩnh `${WAZUH_NAT_IP}` nằm ngoài dải DHCP**
  của VMnet8 (`dhcp4: false`, gateway `${NAT_VMNET_GW}`): không có DHCP client nào phải đi ra `${WAZUH_NAT_IFACE}`, vì
  gói DHCP do `systemd-networkd` gửi không thuộc cgroup `tailscaled` và sẽ bị rule egress chặn (gia hạn
  lease thất bại → mất IP), đồng thời trái constitution I ("chỉ `tailscaled` đi ra"). **Kết nối trong mọi profile
  khi lab chạy** (constitution v4.0.0): `lab-up.ps1` gọi `vmrun connectNamedDevice wazuh01.vmx ethernet1`
  sau khi khởi động; chỉ `lab-provision.ps1 -Open` cho VM khác mới ngắt (`disconnectNamedDevice`).
  Định tuyến: `${WAZUH_MGMT_IFACE}` (SOC) **không có default route** — chỉ route tĩnh `10.10.10.0/24`, `10.10.20.0/24`,
  `10.10.30.0/24` qua `10.10.40.254` (`fw01`); `${WAZUH_NAT_IFACE}` (NAT) giữ **default route duy nhất** qua
  `${NAT_VMNET_GW}`. Khi NIC2 ngắt (mất carrier), `systemd-networkd` gỡ cấu hình của link nên không còn
  default route nào — `wazuh01` khi đó chỉ tới được các vùng lab. Kiểm bằng `ip route` ở T003. `ufw` mới là
  lớp quyết định ai được ra ngoài (R-18).
- **Tailscale**: `tailscale up --authkey=… --advertise-tags=tag:wazuh --accept-routes=false
  --advertise-exit-node=false --ssh=false --accept-dns=true` (không `--advertise-routes`). Kiểm bằng
  `tailscale debug prefs` trong `egress-check.sh`: `AdvertiseRoutes=[]`, `RouteAll=false`, `RunSSH=false`.
- **Không định tuyến**: `/etc/sysctl.d/90-no-forward.conf`: `net.ipv4.ip_forward=0`,
  `net.ipv6.conf.all.forwarding=0`. Lưu ý: tài liệu Tailscale khuyên bật forwarding **chỉ khi** làm subnet
  router/exit node — ở đây không làm, nên tắt là đúng và không ảnh hưởng truy cập tới chính `wazuh01`.
- **ACL** (`configs/tailscale/policy.hujson`, mẫu trong contracts): thay policy mặc định allow-all bằng 2
  rule accept — `tag:soar → tag:wazuh:55000,9200`, `tag:wazuh → tag:soar:${SOAR_WEBHOOK_PORT}` — cộng `tests`
  (accept 3 luồng; deny 22/443/1514/1515/514 của `tag:wazuh`, cổng khác của `tag:soar`, `tag:wazuh → tag:soar:22`).
  Không có `autoApprovers` (không còn route nào). Áp bằng `tailscale-policy-apply.ps1` *(DEFERRED T078 — áp tay trong admin console)* (Tailscale API, token
  trong `.env`); server từ chối policy nếu test fail; `tailscale-policy-drift.ps1` so bản đang chạy với repo
  trước mỗi phiên.
- **Webhook**: `hook_url` = `https://${SOAR_TAILNET_FQDN}:${SOAR_WEBHOOK_PORT}/wazuh/alerts` (hoặc HTTP —
  tailnet đã mã hoá). Gói đi `tailscale0`; `ufw` chỉ cho outbound trên `tailscale0` tới `100.64.0.0/10` cổng
  `${SOAR_WEBHOOK_PORT}`. Nếu MagicDNS gặp sự cố, dùng IP tailnet của thiết bị SOAR (ổn định với thiết bị đã
  đăng ký).
- **Log về Wazuh** (manager tự đọc local): `api.log` (user, IP, endpoint, mã trạng thái), audit Indexer
  (`AUTHENTICATED`, `FAILED_LOGIN`, `remote_address`), `integrations.log`, log `tailscaled` (journald →
  `<localfile><log_format>journald</log_format>` nếu bản Wazuh đã pin hỗ trợ, nếu không thì rsyslog ghi ra
  `/var/log/tailscaled.log`), `/var/log/ufw.log`. FIM (`syscheck`, realtime) trên `/etc/ufw/`,
  `/etc/sysctl.d/`, `/etc/default/tailscaled`, unit override của `tailscaled` (không theo dõi
  `/var/lib/tailscale/` vì `tailscaled.state` đổi thường xuyên; prefs Tailscale do `egress-check.sh` kiểm).

### Rationale

Không có thành phần nào định tuyến giữa lab và bên ngoài; `wazuh01` là điểm cuối duy nhất nên Wazuh thấy
IP tailnet thật, webhook đi thẳng, log `tailscaled` nằm sẵn trên máy được giám sát. Máy host chỉ còn vai
trò trạm quản trị. Gói Tailscale Linux là nền tảng được hỗ trợ tốt nhất, bỏ được rủi ro "subnet router trên
Windows".

### Alternatives considered

- *Subnet router trên host* (lần 2) và *WireGuard trên OPNsense* (lần 1): xem bảng lịch sử.
- *VM gateway riêng (Alpine) chạy Tailscale, proxy vào `wazuh01`*: Wazuh không thấy IP nguồn thật (proxy),
  tốn thêm RAM, lại có một máy làm cầu nối — loại.
- *Tailscale userspace-networking (`--tun=userspace-networking`) + SOCKS*: không tạo `tailscale0`, khó áp
  `ufw` theo interface và Wazuh API/Indexer không nhận kết nối trực tiếp — loại.

### Đánh đổi so với phương án host-router

Bảng chi tiết ở plan.md, mục "Đánh đổi". Tóm tắt: **được** — không định tuyến, IP nguồn thật, webhook đơn
giản, không cài gì lên host; **mất** — `wazuh01` trở thành VM có đường ra Internet, nên nếu `wazuh01` bị
chiếm (ví dụ qua lỗi xử lý log độc hại) thì kẻ tấn công ở trên một máy có NIC ra ngoài. Biện pháp bù: xem
R-21 (NIC kết nối suốt lúc lab chạy).

### Rủi ro / cần xác minh lúc dựng

- Định dạng/đường dẫn log `tailscaled` và việc bản Wazuh đã pin có đọc được journald hay không (dự phòng:
  rsyslog ra file).
- Dòng `Drop:` của bộ lọc gói `tailscaled` bị giới hạn tần suất và định dạng không cam kết ổn định →
  rule 100408 chỉ là best-effort (constitution: SHOULD); bảo đảm chính là `tests` của ACL + `ufw` trên
  `tailscale0`.
- Phụ thuộc bên thứ ba: dịch vụ điều phối Tailscale thấy metadata (tên thiết bị, IP); nội dung mã hoá
  đầu-cuối. Nếu dịch vụ/Internet gián đoạn, lab vẫn chạy; nhóm SOAR pull bù sau.

## R-17. (Đã bỏ) Agent Wazuh trên host đọc log `tailscaled`

Thuộc phương án host-router (lần 2). Không còn cần: `tailscaled` chạy trong `wazuh01`, log đọc local (R-14).

## R-18. Kiểm soát egress của `wazuh01`: chỉ `tailscaled` được ra ngoài

- **Decision**: `ufw` với `default deny incoming`, `default deny outgoing`, `logging medium`.
  - **`${WAZUH_NAT_IFACE}` (NAT)**: `ufw` không lọc được theo tiến trình, nên thêm vào `/etc/ufw/before.rules` (chain
    `ufw-before-output`) rule iptables khớp cgroup v2 của service:
    `-A ufw-before-output -o ${WAZUH_NAT_IFACE} -m cgroup --path system.slice/tailscaled.service -j ACCEPT`,
    sau đó `-A ufw-before-output -o ${WAZUH_NAT_IFACE} -j LOG --log-prefix "[UFW EGRESS BLOCK] "` và `-j DROP`.
    Inbound trên `${WAZUH_NAT_IFACE}`: chỉ `ESTABLISHED,RELATED` (Tailscale tự đục NAT bằng kết nối đi ra).
  - **DNS cho `tailscaled`**: resolver hệ thống (`systemd-resolved`) **không** có upstream trên `${WAZUH_NAT_IFACE}` (DNS
    hệ thống trỏ `fw01`, vốn không forward ra ngoài). Khi không phân giải được, `tailscaled` dùng bootstrap
    DNS/địa chỉ dự phòng tích hợp sẵn để tới dịch vụ điều phối. Truy vấn DNS do chính tiến trình
    `tailscaled` gửi thì khớp cgroup và được phép.
  - **`tailscale0`**: in — chỉ TCP 55000, 9200 từ `100.64.0.0/10`; out — chỉ TCP `${SOAR_WEBHOOK_PORT}` tới
    `100.64.0.0/10` (cộng `ESTABLISHED,RELATED`).
  - **`${WAZUH_MGMT_IFACE}` (SOC)**: in — 1514/1515 từ `10.10.20.10`, `10.10.30.10`; 514/tcp từ `10.10.40.254`; 443, 22,
    55000, 9200 từ `10.10.40.1` (host quản trị). Out — 53/123 tới `10.10.40.254`; còn lại chỉ `ESTABLISHED`.
  - Áp bằng `scripts/wazuh01/harden-egress.sh` từ file trong `configs/wazuh01-os/ufw/`; `egress-check.sh` so
    rule đang chạy (`ufw status verbose`, `iptables-save`) với repo.
- **Rationale**: đáp ứng đúng "chỉ cho Tailscale ra ngoài" ở tầng kernel, kể cả với tiến trình chạy root
  (apt, curl) — miễn là kẻ tấn công không sửa được `ufw` (phát hiện bằng FIM, 100411).
- **Alternatives considered**: chỉ mở theo cổng (UDP 41641, 3478, TCP 443) — `curl https://…` của bất kỳ
  tiến trình nào cũng đi được, không đạt yêu cầu; allowlist IP của dịch vụ điều phối/DERP — danh sách thay
  đổi, khó duy trì; `iptables -m owner --uid-owner` — `tailscaled` chạy root nên không phân biệt được với apt.
- **Rủi ro / cần xác minh lúc dựng**:
  - `xt_cgroup` với `--path` (cgroup v2) hoạt động qua `iptables-nft` của Ubuntu 22.04 và đường dẫn cgroup
    đúng là `system.slice/tailscaled.service` (kiểm `systemctl show -p ControlGroup tailscaled`).
    Dự phòng: rule nftables thuần với `socket cgroupv2 level 2 "system.slice/tailscaled.service"`.
  - `tailscaled` kết nối được khi DNS hệ thống không ra ngoài. Dự phòng: cho phép UDP/TCP 53 từ cgroup
    `systemd-resolved.service` tới gateway VMnet8 và ghi rủi ro "kênh DNS" vào tài liệu.
- **Cập nhật T007 (2026-11-24, chi tiết `docs/phu-luc/nghien-cuu-kha-thi.md`)**:
  - Đã xác minh: cgroup v2, path `system.slice/tailscaled.service`, `iptables-nft` 1.8.7 nạp được `-m cgroup --path`.
  - Luật cgroup **không** nằm trong `before.rules`: xt_cgroup gắn với cgroup lúc nạp (path chưa có → lỗi nạp →
    ufw fail-open lúc boot; restart tailscaled → cgroup mới không khớp). `before.rules` chỉ có chain rỗng
    `ufw-soc-tailscaled-out` + LOG/DROP (fail-closed); chain được nạp bởi `tailscaled-egress-refresh.sh` ở
    `ExecStartPre` của tailscaled (drop-in, `Requires=ufw.service`) và sau `ufw reload`.
  - Luật cgroup giới hạn thêm theo cổng: UDP sport 41641, UDP 3478, TCP 443, DNS 53 chỉ tới gateway VMnet8;
    TCP 80/ICMP/NTP bị chặn. IPv6: DROP mọi egress v6 trên NIC NAT (+ netplan không có địa chỉ v6).
  - `logging low` (không `medium`); log egress do luật riêng (prefix `[UFW EGRESS BLOCK] `, giới hạn 6/phút).
  - NIC mgmt: tạm **accept vào/ra như trước ufw** (không khoá SSH/Wazuh); lọc chặt theo nguồn/cổng như mục trên
    hoãn sang task riêng. Mặc định nằm ở `/etc/default/ufw` (không phải `ufw.conf`).
  - Rủi ro mới: chain `ts-input` của tailscaled (netfilter mode) có thể accept mọi thứ trên `tailscale0` trước ufw.

## R-19. VMware chỉ có một mạng NAT (VMnet8)

- **Decision**: Coi VMnet8 là "mạng egress", mặc định chỉ `wazuh01/ethernet1` dùng. Cửa sổ provisioning
  của VM khác: `lab-provision.ps1` ngắt `wazuh01/ethernet1` trước; `lab-netcheck.ps1 -Mode Provision` FAIL
  nếu NIC kênh còn kết nối hoặc có VM thứ ba trên VMnet8; `-Mode Run` FAIL nếu bất kỳ VM nào khác `wazuh01`
  có NIC NAT kết nối (VM đang chạy) hoặc `startConnected = TRUE` (VM đang tắt, sẽ tự gắn khi khởi động).
- **Rationale**: Virtual Network Editor của VMware Workstation trên Windows chỉ cho một VMnet ở chế độ NAT
  (cần xác minh trên bản đang cài). Nếu bản cài cho phép thêm mạng NAT, chuyển `wazuh01` sang VMnet NAT riêng
  và để VMnet8 cho provisioning — chỉ cần sửa `.vmx` và bảng IP.
- **Lưu ý**: VMnet8 có host virtual adapter mặc định → `wazuh01` thấy host trên VMnet8; `ufw` chặn mọi
  outbound không phải `tailscaled` nên không dùng được đường này.

## R-20. Đọc trạng thái kết nối NIC lúc chạy bằng `vmrun`

- **Decision**: `lab-netcheck.ps1` đọc trạng thái NIC của VM đang chạy bằng
  `vmrun readVariable <vmx> runtimeConfig ethernetN.startConnected`; với VM đang tắt, đọc
  `ethernetN.startConnected` trong `.vmx`. Nếu không đọc được giá trị runtime, script coi NIC là **đang
  kết nối** (giả định an toàn) và ghi một mục FAIL riêng.
- **Rủi ro / cần xác minh lúc dựng**: chưa chắc `connectNamedDevice`/`disconnectNamedDevice` cập nhật biến
  runtime đó trên bản VMware đang cài. Kiểm: ngắt/kết nối `wazuh01/ethernet1` rồi đọc lại; đối chiếu với
  `ip -br link show ${WAZUH_NAT_IFACE}` (trạng thái carrier) trong guest. Dự phòng: `lab-netcheck.ps1` hỏi trạng thái
  carrier của `${WAZUH_NAT_IFACE}` qua SSH (cùng kênh `lab-up.ps1` đã dùng cho `egress-check.sh`).

- **Cập nhật T010 (SP5, 2026-11-24 — KHÔNG ĐẠT, đã áp dự phòng)**: `readVariable runtimeConfig ethernetN.startConnected`
  chỉ trả giá trị `.vmx` tĩnh (connect → carrier 1 nhưng vẫn FALSE; `ethernetN.connected` luôn rỗng). Nguồn sự thật = carrier
  trong guest qua SSH (`Get-LabNicCarrier`); `lab-netcheck.ps1` dùng carrier cho VM đang chạy, `.vmx` cho VM tắt, và kiểm riêng
  `startConnected = FALSE` cho mọi NIC NAT. Power cycle tuân theo `.vmx`; reset/reboot guest giữ trạng thái; suspend chưa thử
  (không dùng). Chi tiết `docs/phu-luc/nghien-cuu-kha-thi.md`.

## R-21. NIC NAT của `wazuh01` kết nối suốt lúc lab chạy (constitution v4.0.0)

> **Thay đổi (2026-11-27)**: NIC NAT **tự nối khi bật máy** (`ethernet1.startConnected = "TRUE"`) — ngoại lệ có chủ đích cho chế độ ổn định (trước đây `FALSE` + `lab-up.ps1` nối). Các VM khác giữ `FALSE`. Bù: ufw chặn chiều ra (chỉ `tailscaled`), không forwarding, cgroup `tailscaled`; kiểm `egress-check.sh` PASS 2026-11-27. Script kiểm NIC tự động (T042–T045) DEFERRED.

- **Decision**: NIC kênh tích hợp kết nối trong mọi profile (`web`, `ad`, `integration`), kể cả lúc chạy
  kịch bản tấn công; chỉ ngắt trong cửa sổ provisioning của VM khác. Ba script thực thi:
  - `scripts/host/lab-up.ps1 -ProfileName <p>`: từ chối nếu cửa sổ provisioning đang mở hoặc VM ngoài
    profile còn chạy; kiểm RAM ≤ 12288 MB; khởi động; **kết nối** `wazuh01/ethernet1`; chạy
    `egress-check.sh` trong `wazuh01` qua SSH; chạy `lab-netcheck.ps1 -Mode Run`. Bất kỳ bước kiểm tra nào
    FAIL → **ngắt** NIC và dừng.
  - `scripts/host/lab-provision.ps1 -Vm <vm> -Open|-Close`: `-Open` **ngắt** `wazuh01/ethernet1`, kết nối NIC
    provisioning của `<vm>`, ghi state `.lab-state/provision.json` + snapshot note, chạy
    `lab-netcheck.ps1 -Mode Provision`; `-Close` ngắt NIC provisioning, đặt `startConnected = FALSE`, xoá
    state. Không tự kết nối lại kênh — phải đi qua `lab-up.ps1` để các kiểm tra chạy lại.
  - `tests/host/lab-netcheck.ps1 -Mode Run|Provision [-Vm <vm>]`: xem R-19, R-20.
- **Rationale**: Nhóm SOAR/AI cần alert thật của mọi kịch bản (gồm S7–S8 ở profile `ad`) khi kịch bản đang
  diễn ra, và một quy trình bật lab duy nhất ít sai sót hơn việc nhớ bật/tắt kênh theo profile.
- **Đánh đổi**: thời gian `wazuh01` có đường ra Internet kéo dài từ "chỉ phiên tích hợp" thành "suốt lúc lab
  chạy", **gồm cả lúc kẻ tấn công giả lập đang hoạt động** — đúng thời điểm `wazuh01` nhận nhiều log do
  attacker tạo nhất (bề mặt tấn công vào decoder/manager lớn nhất). Bù bằng các biện pháp luôn bật, được
  `lab-up.ps1` kiểm tra mỗi lần bật profile:
  1. Egress theo **cgroup** chỉ cho `tailscaled` trên `${WAZUH_NAT_IFACE}` (R-18) — không phải lọc theo cổng.
  2. `net.ipv4.ip_forward=0` — `wazuh01` không thể làm cầu nối cho VM khác.
  3. **VMnet NAT chỉ `wazuh01`** khi lab chạy — kiểm bằng `lab-netcheck.ps1 -Mode Run`.
  4. **ACL tailnet deny-all** với 2 rule accept + `tests` + drift check; `ufw` áp lại trên `tailscale0`.
  5. **Alert 100410** (outbound không phải Tailscale bị chặn), **100411** (cấu hình egress/forwarding/
     Tailscale bị sửa — FIM), **100412** (lưu lượng tailnet chạm cổng không được phép).
  Hạn chế còn lại: nếu kẻ tấn công lấy được root trên `wazuh01` thì có thể gỡ `ufw` trước khi FIM kịp báo;
  khi đó 100411 vẫn sinh alert (thay đổi file đã xảy ra) nhưng không ngăn được. Ghi rõ trong tài liệu interface.
- **Alternatives considered**: giữ v3.0.0 (chỉ bật ở profile `integration`) — an toàn hơn nhưng nhóm SOAR/AI
  không thấy alert của profile `ad` lúc diễn ra và phụ thuộc lịch bật kênh — người dùng chọn bỏ; bật kênh
  nhưng tạm ngắt trong lúc chạy mỗi kịch bản — mất đúng dữ liệu nhóm SOAR cần, phức tạp hơn.

## R-22. Đồng hồ VM khi host ngủ (Modern Standby) — resync từ host

> **DEFERRED (không làm trong phạm vi này)**: T108 (`lab-timesync.ps1`).

- **Phát hiện** (T027, 2026-11-25): `fw01` lệch **−2400.6 s** sau khi host vào Modern Standby 2 lần (40.3 phút,
  Kernel-Power 506/507). VM bị dừng khi host ngủ; khi chạy lại, đồng hồ guest **không tự bắt kịp**: không có VMware Tools
  time sync (`tools.syncTime=FALSE` mọi VM; OPNsense không có open-vm-tools), `fw01` không có upstream NTP (không ra
  Internet). Mọi VM bị như nhau → chrony nội bộ từ `fw01` (T037) giữ các VM khớp **nhau** nhưng cả lab lệch khỏi UTC
  thật → mốc giờ evidence (lấy từ host) không khớp log, FAIL V-02 (FR-017).
- **Decision** (chủ dự án, 2026-11-25): (1) **không cho host ngủ** khi lab chạy (`powercfg /change standby-timeout-ac 0`,
  cắm sạc); (2) **resync từ host**: `scripts/host/lab-timesync.ps1` (T108) đặt giờ từng VM theo UTC của host qua SSH
  (dc01: guest ops), chạy cuối `lab-up.ps1` và mỗi khi host vừa ngủ dậy; in lệch trước/sau. T037 giữ nguyên (chrony →
  fw01); nguồn giờ gốc = host qua bước resync.
- **Alternatives considered**: host làm NTP server cho `fw01` (Windows Time `NtpServer`, mở UDP 123 vào VMnet5) — **loại**:
  thêm luồng vào host, trái vai trò "host chỉ là trạm quản trị" trong data-model; bật `tools.syncTime` — **loại**: OPNsense
  không có Tools, và VM có Tools sẽ có hai nguồn giờ tranh nhau với chrony.
- **Rủi ro / cần xác minh**: đồng hồ host lúc phát hiện **không** đồng bộ NTP (`w32tm`: `Local CMOS Clock`), lệch so với
  header `Date` HTTPS ≈ −0.4 s ± 1 s — chủ dự án bật *Set time automatically* / `w32tm /resync` để giữ host đúng giờ;
  resync bằng `date` có độ phân giải 1 s (canh đầu giây, đo được −0.006 s ± 0.065 s); dc01 cần mật khẩu cho guest ops.

## R-15. Điều khiển VM và snapshot

> **Thay đổi (2026-11-26)**: snapshot thực tế: **`20-demo-ready`** cho cả 5 VM (tắt, không RAM); wazuh01 còn `00-os-installed`, `05-egress-hardened` (đã xoá `03-tailscale-joined`); web01 `pre-T046`, kali01/dc01 `pre-ad`. Không có `10-provisioned`/`20-baseline`; `lab-snapshot.ps1` DEFERRED (T095). Tắt wazuh01 bằng `systemctl poweroff` qua SSH (`vmrun stop soft` → halt không cắt nguồn).

- **Decision**: `vmrun -T ws` (start/stop/snapshot/revertToSnapshot/connectNamedDevice/
  disconnectNamedDevice/CopyFileFromHostToGuest). Đường dẫn `.vmx` cấu hình trong `.env`
  (`VM_DIR`; ISO ở `ISO_DIR`). Quy ước snapshot: `<NN>-<state>`: `00-os-installed`, `10-provisioned`, `20-baseline`,
  `30-…` cho thay đổi sau; mỗi snapshot có một mục trong `docs/01-ky-thuat/snapshots/<vm>.md` (ngày, trạng thái, thay
  đổi, cửa sổ NAT nếu có). Khôi phục lab = `lab-snapshot.ps1 -Restore 20-baseline -Profile <p>`.
- **Alternatives considered**: Vagrant + plugin VMware — plugin trả phí/thêm utility, OPNsense/Windows box
  kém ổn định; Packer — hợp lý cho giai đoạn sau nhưng quá công cho 5 VM.

## R-16. Lưu trữ 30 ngày & tài nguyên Wazuh

> **Thay đổi (2026-11-26)**: ISM `soc-lab-alerts-30d`, heap Indexer 1g, mật khẩu trong `.env` — đã áp (T031–T034).

- **Decision**: Heap Indexer `-Xms1g -Xmx1g`; ISM policy xoá `wazuh-alerts-*` sau 30 ngày; tắt
  `logall_json` (archive) mặc định, bật tạm khi cần gỡ lỗi decoder; swap 2 GB trên `wazuh01`.
- **Rationale**: 4 GB là mức tối thiểu cho all-in-one; heap 1 GB chừa RAM cho manager và dashboard.
- **Alternatives considered**: 6 GB cho Wazuh — profile `ad` thành 13 GB, vượt ngân sách.
