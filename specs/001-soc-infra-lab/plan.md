# Implementation Plan: Hạ tầng SOC mô phỏng doanh nghiệp trên VMware

**Branch**: `001-soc-infra-lab` | **Date**: 2026-11-24 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/001-soc-infra-lab/spec.md`

> **Thay đổi (2026-11-26/27) — phạm vi "chế độ nhanh tối giản"**: chỉ 7 kịch bản S1, S2, S4–S8 (bỏ S3) chạy được và
> alert tới nhóm SOAR (push webhook chính + pull Indexer). Mỗi task chỉ smoke test, log gốc `evidence/raw/`. Nội dung
> plan gốc giữ nguyên; chỗ khác thực tế đánh dấu tại chỗ. Tổng hợp: `docs/phu-luc/phien-ban-va-tien-do.md`, `docs/phu-luc/nhat-ky-quyet-dinh.md`.

## Summary

Dựng một lab SOC 4 vùng (WAN-sim, DMZ, Internal, SOC/Mgmt) trên VMware Workstation, host 16 GB RAM /
8 luồng. OPNsense làm firewall trung tâm với chính sách default deny. DMZ có `web01` chạy Nginx +
ModSecurity v3 + OWASP CRS làm WAF/reverse proxy trước DVWA (Apache/PHP/MariaDB chỉ nghe localhost).
Internal có `dc01` (Windows Server 2022, AD DS) với Advanced Audit Policy + Sysmon. SOC/Mgmt có `wazuh01`
(Wazuh all-in-one). Log về Wazuh qua agent (web01, dc01) và syslog TCP 514 (OPNsense). Bộ decoder/rule
tuỳ chỉnh (ID 100100–100499) phủ 8 kịch bản tấn công và kênh tích hợp.

> **Thay đổi (2026-11-26)**: `web01` = **Nginx :80 → Apache `127.0.0.1:8080` + `mod_security2` + OWASP CRS 3.3.2 + DVWA** (thay Nginx + libmodsecurity3 — Ubuntu 22.04 không có gói ModSecurity cho Nginx); CRS mặc định, không tinh chỉnh. `dc01`: `corp.internal`, audit 4625/4720/4728/4732, chỉ agent Wazuh (**bỏ Sysmon**). Rule thực tế 100101–100120, 100200–100206, 100301/100304/100305 (không có 1004xx). Host RAM khả dụng 13,7 GB.

Nhóm SOAR/AI (máy khác) kết nối qua **Tailscale chạy trong `wazuh01`** (`tag:wazuh`). `wazuh01` có thêm
một NIC NAT trên VMnet8, VMnet mà chỉ nó dùng; `ufw` chặn mọi outbound mặc định, trên NIC NAT chỉ tiến
trình `tailscaled` được đi ra (khớp theo cgroup của service). `net.ipv4.ip_forward=0`, không subnet
router, không exit node, không `--accept-routes`. ACL tailnet (lưu trong repo, có `tests` + drift check)
chỉ cho `tag:soar → tag:wazuh:55000,9200` và `tag:wazuh → tag:soar:<webhook>`; `ufw` áp lại cùng allowlist
trên `tailscale0`. Webhook trỏ thẳng tên MagicDNS của máy SOAR. Wazuh thấy đúng IP tailnet của bên truy
cập. NIC NAT **kết nối trong mọi profile khi lab chạy** (kể cả lúc chạy kịch bản tấn công) và chỉ ngắt
trong cửa sổ provisioning; `lab-up.ps1` kết nối NIC rồi kiểm tra biện pháp bù, `lab-provision.ps1` ngắt NIC,
`lab-netcheck.ps1` kiểm tra trạng thái NIC theo từng chế độ.

Vì tổng RAM của mọi VM là 13 GB > 12 GB, lab chạy theo 3 run profile (Web/Network 10 GB, AD 11 GB,
Integration 10 GB) điều khiển bằng `vmrun`. Đổi kênh tích hợp không làm thay đổi ngân sách RAM.

Chi tiết quyết định: [research.md](./research.md). Thực thể, bảng IP, ma trận chính sách, danh mục rule:
[data-model.md](./data-model.md). Interface cho nhóm SOAR/AI: [contracts/](./contracts/). Kiểm chứng:
[quickstart.md](./quickstart.md).

## Technical Context

**Language/Version**: Bash (Ubuntu 22.04, Kali), PowerShell 5.1 (host Windows 11, Windows Server 2022),
Python 3 đi kèm Wazuh (script custom integration), Wazuh rule/decoder XML, cấu hình OPNsense (`config.xml`),
Tailscale policy file (HuJSON).

**Primary Dependencies** (phiên bản chính xác ghi ở `docs/phu-luc/phien-ban-va-tien-do.md` lúc dựng — xem research R-01):

| Thành phần | Phiên bản | Ghi chú |
|---|---|---|
| VMware Workstation | bản đang cài trên host (có `vmrun`) | VMnet8 (NAT) dành cho `wazuh01` |
| OPNsense | pin bản cụ thể (stable lúc dựng) | VM `fw01` |
| Wazuh manager/indexer/dashboard/agent | 4.x, một bản minor cố định cho mọi thành phần | VM `wazuh01`, agent trên `web01`, `dc01` |
| Tailscale (Linux, gói apt) | pin bản cụ thể | **trong `wazuh01`** (research R-14) |
| ufw (+ iptables `cgroup` match) | gói Ubuntu 22.04 | egress control của `wazuh01` (research R-18) |
| Ubuntu Server | 22.04 LTS | `wazuh01`, `web01` |
| Nginx + libmodsecurity3 + ModSecurity-nginx connector | gói Ubuntu 22.04 | `web01` |
| OWASP CRS | 4.x (release pin), dự phòng 3.3.x — research R-05 | `web01` |
| DVWA | pin theo commit/tag | `web01`, Apache + PHP + MariaDB từ gói Ubuntu |
| Windows Server 2022 Evaluation (Desktop Experience) | 180 ngày | `dc01` |
| Sysmon + cấu hình sysmon-config | pin phiên bản + commit cấu hình | `dc01` |
| Kali Linux | bản installer pin | `kali01` |
> **Thay đổi (2026-11-26)**: hàng WAF thực tế: Nginx (proxy :80) + Apache 2.4 + `libapache2-mod-security2` + `modsecurity-crs` **3.3.2** (gói Ubuntu 22.04) + DVWA; hàng Sysmon **bỏ**; Wazuh **4.14.11** (pin `apt-mark hold`), Tailscale 1.104.7, OPNsense 26.7 — xem `docs/phu-luc/phien-ban-va-tien-do.md`.

**Storage**: Wazuh Indexer (alert + archive), giữ 30 ngày bằng ISM policy. Repo git cho cấu hình/bằng chứng.

**Testing**:
- Kịch bản tấn công `scripts/scenarios/sN-*.sh` chạy từ `kali01`.
- Script kiểm chứng `tests/verify-*.sh` (curl + jq truy vấn Indexer theo `rule.id` và cửa sổ thời gian),
  `tests/wazuh01/egress-check.sh` (egress chỉ cho `tailscaled`, `ip_forward=0`, prefs Tailscale), và
  `tests/host/*.ps1` (cô lập mạng + độc quyền VMnet8: `lab-netcheck.ps1`; drift ACL/thiết lập tailnet:
  `tailscale-policy-drift.ps1`). Kiểm RAM của profile nằm trong `scripts/host/lab-up.ps1` (`-DryRun`).
- Bằng chứng lưu `evidence/<scenario-id>/<YYYYMMDD-HHMM>/`.

**Target Platform**: VMware Workstation trên Windows 11 host; khách: FreeBSD (OPNsense), Ubuntu 22.04,
Windows Server 2022, Kali.

**Project Type**: hạ tầng lab (infrastructure-as-files: cấu hình + script provisioning + runbook).

**Performance Goals**: alert xuất hiện ≤ 60 s sau hành vi (SC-002); webhook tới đích ≤ 60 s (SC-011);
mỗi profile sẵn sàng ≤ 10 phút (SC-012); khôi phục baseline ≤ 30 phút (SC-008).

**Constraints**: tổng RAM VM chạy đồng thời ≤ 12 GB (12288 MB); vCPU tổng ≤ 8 (không dành riêng); chỉ
`wazuh01` có đường ra Internet, chỉ qua NIC NAT, chỉ cho `tailscaled` (NIC kết nối mọi lúc lab chạy); host
không làm router/relay; không bí mật trong repo.

**Scale/Scope**: 5 VM, 4 vùng + 1 NIC egress (VMnet8), 2 agent + 1 nguồn syslog, 8 kịch bản tấn công,
1 nhóm tích hợp.

### Cấp phát tài nguyên & chứng minh ngân sách RAM (FR-029, FR-029a)

| VM | Vai trò | vCPU | RAM | Disk | NIC |
|---|---|---|---|---|---|
| `fw01` | OPNsense | 1 | 2 GB | 20 GB | 4 (WAN, DMZ, INT, SOC) |
| `wazuh01` | Wazuh all-in-one (indexer heap 1 GB) + `tailscaled` | 2 | 4 GB | 60 GB | 2 (SOC + NAT VMnet8) |
| `web01` | Nginx+ModSecurity+CRS, DVWA | 1 | 2 GB | 20 GB | 1 (DMZ) |
| `dc01` | AD DS, DNS, Sysmon, agent | 2 | 3 GB | 50 GB | 1 (INT) |
| `kali01` | attacker | 2 | 2 GB | 40 GB | 1 (WAN hoặc INT) |
> **Thay đổi (2026-11-26)**: `web01` = Nginx → Apache+mod_security2+CRS 3.3.2, DVWA; `dc01` không có Sysmon. RAM khả dụng host 13,7 GB (không phải 16 GB): chỉ một profile một lúc, không chạy 5 VM.

| Run profile | VM bật | NIC NAT `wazuh01` | RAM | vCPU | ≤ 12 GB? |
|---|---|---|---|---|---|
| `web` (S1–S6) | fw01 + wazuh01 + web01 + kali01@WAN | **kết nối** | 2+4+2+2 = **10 GB** | 6 | ✅ dư 2 GB |
| `ad` (S7–S8) | fw01 + wazuh01 + dc01 + kali01@Internal | **kết nối** | 2+4+3+2 = **11 GB** | 7 | ✅ dư 1 GB |
| `integration` (C1–C4; giống `web`, chỉ thêm thiết bị SOAR tham gia) | fw01 + wazuh01 + web01 + kali01@WAN | **kết nối** | 2+4+2+2 = **10 GB** | 6 | ✅ dư 2 GB |
| *(tham khảo)* tất cả cùng lúc | 5 VM | — | 2+4+2+3+2 = **13 GB** | 8 | ❌ vượt 1 GB → bắt buộc dùng profile |
> **Thay đổi (2026-11-26)**: profile `integration` = profile `web` + thiết bị SOAR trên máy riêng; C1–C4 DEFERRED trừ smoke push/pull. Bật/tắt bằng `vmrun` tay (`docs/06-van-hanh/huong-dan-van-hanh.md`).

**Ảnh hưởng của thay đổi kênh lên RAM**: không đổi tổng. `tailscaled` chạy trong `wazuh01` (~30–60 MB RSS),
nằm trong 4 GB của VM (heap Indexer 1 GB + manager + dashboard + OS ≈ 3–3,3 GB khi tải lab). Máy host được
giải phóng phần Tailscale + relay + agent của phương án trước. Nếu đo thấy `wazuh01` swap thường xuyên ở
profile `integration`, tăng lên 4,5 GB vẫn trong ngân sách (10,5 GB) — không tăng được ở profile `ad`
(sẽ thành 11,5 GB, vẫn ≤ 12 GB nhưng chỉ dư 0,5 GB; ghi lại trong `docs/phu-luc/phien-ban-va-tien-do.md` nếu áp dụng).

`scripts/host/lab-up.ps1` đọc `memsize` trong các `.vmx` và từ chối khởi động nếu tổng > 12288 MB (đã viết,
xem bên dưới). Trạng thái NIC không ảnh hưởng RAM: ngân sách giữ nguyên.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.* — Đối chiếu constitution v4.1.0.

| Nguyên tắc | Kết quả | Thiết kế đáp ứng |
|---|---|---|
| I. Lab cô lập | ✅ (ghi nhận ở Complexity Tracking) | 4 VMnet custom không DHCP, không host adapter (trừ VMnet SOC). Không VM nào Bridged/port-forward. Host không làm router/relay/VPN: không cài Tailscale cho lab trên host. `tests/host/lab-netcheck.ps1` quét mọi `.vmx`: không bridged; VMnet8 có tối đa **một** NIC kết nối, và ngoài cửa sổ provisioning thì đó chỉ có thể là `wazuh01/ethernet1`. |
| I. Ngoại lệ hẹp — chỉ `wazuh01`, chỉ Tailscale | ✅ | **NIC NAT**: `wazuh01/ethernet1` → VMnet8, **kết nối trong mọi profile** (`lab-up.ps1` → `vmrun connectNamedDevice`), chỉ ngắt trong cửa sổ provisioning của VM khác (`lab-provision.ps1`). `lab-up.ps1` chạy `egress-check.sh` trong `wazuh01` (qua SSH) và `lab-netcheck.ps1 -Mode Run`; FAIL → ngắt NIC và dừng (constitution: thiếu biện pháp bù thì phải ngắt). **Chỉ `tailscaled` ra ngoài**: `ufw default deny outgoing`; trên `${WAZUH_NAT_IFACE}` (NAT) chỉ ACCEPT gói thuộc cgroup `system.slice/tailscaled.service`; outbound bị chặn được log (R-18). **Không định tuyến**: `net.ipv4.ip_forward=0` (sysctl.d), `tailscale up --advertise-tags=tag:wazuh --accept-routes=false --advertise-exit-node=false --ssh=false`, không `--advertise-routes`. **Mã hoá/xác thực**: WireGuard của Tailscale + khoá thiết bị + tag; API/Indexer TLS, tài khoản riêng, Indexer read-only. **ACL**: `configs/tailscale/policy.hujson` (2 rule accept + `tests`), áp bằng `tailscale-policy-apply.ps1`, drift check bằng `tailscale-policy-drift.ps1`; `ufw` trên `tailscale0` chỉ cho vào 55000/9200 và ra cổng webhook (phòng thủ hai lớp). **Vùng khác**: không VM nào khác trên VMnet8; `fw01` P15 chặn + log tới `100.64.0.0/10` và `${NAT_VMNET_CIDR}`. **Log**: `api.log`, audit Indexer, `integrations.log`, log `tailscaled`, `ufw.log` → Wazuh (rule 1004xx). |
| I. Cài gói / tải ISO | ✅ | Cửa sổ provisioning từng VM một (R-02) qua `lab-provision.ps1 -Vm <vm> -Open/-Close`. VM khác `wazuh01`: script ngắt `wazuh01/ethernet1`, kết nối `<vm>/ethernet1`, chạy `lab-netcheck.ps1 -Mode Provision`. `wazuh01`: NIC của chính nó giữ nguyên, mở tạm `ufw` cho apt (`harden-egress.sh --open-apt`) rồi đóng. `lab-up.ps1` từ chối bật profile khi cửa sổ còn mở. |
| II. Tái lập | ✅ | `configs/`, `scripts/`, `docs/`; snapshot theo quy ước + `docs/01-ky-thuat/snapshots/<vm>.md`; `config.xml` OPNsense đã che bí mật; `ufw` rules, `sysctl.d`, policy tailnet là file trong repo. |
| III. Log về Wazuh | ✅ (1 rủi ro ở R-08, spike SP6) | 4 nguồn lab + nguồn của kênh (L7–L12). Thành phần chỉ DONE khi `tests/verify-logsource.sh` thấy event. `kali01` được miễn theo constitution v4.1.0 (attacker bên ngoài tổ chức): không mở luồng log từ WAN/Internal vào SOC; bằng chứng phía attacker = output có mốc UTC + pcap lưu tay trong `evidence/`. |
| IV. Bằng chứng | ✅ | S1–S8, C1–C4 có script, rule ID kỳ vọng, thư mục `evidence/`. |
| V. Interface | ✅ | `contracts/` → `docs/01-ky-thuat/interface/`: kênh tích hợp, pull API, webhook, alert schema, bảng IP/port, changelog. |
| VI. Bảo mật | ✅ | `.env` gitignored + `.env.example`; đổi mật khẩu mặc định; auth key Tailscale, API token, chứng chỉ, hash không vào repo (policy ACL commit được); DVWA chỉ sau WAF trong DMZ, Apache nghe `127.0.0.1`. |
| VII. Tài nguyên | ✅ | Bảng ngân sách trên — không đổi. |
| VIII. Ngôn ngữ | ✅ | Tài liệu tiếng Việt; lệnh/config tiếng Anh. |
> **Thay đổi (2026-11-27)**: NIC NAT `wazuh01/ethernet1` **tự nối khi bật** (`startConnected = "TRUE"`, ngoại lệ có chủ đích cho chế độ ổn định) thay vì `lab-up.ps1` nối; bù bằng ufw chặn chiều ra (chỉ `tailscaled` theo cgroup), `ip_forward=0`, netfilter-mode off. `lab-up/lab-netcheck/lab-provision` (T042–T045) DEFERRED; kiểm bằng `egress-check.sh`. Bằng chứng/drift ACL (IV, V) chỉ ở mức smoke — xem spec.

**Kết quả gate (trước Phase 0)**: PASS — các điểm cần biện minh ghi ở Complexity Tracking.

**Đánh giá lại sau Phase 1**: PASS. ACL chỉ 2 rule accept, có test deny cho SSH/dashboard/agent port của
`tag:wazuh` và cổng khác của `tag:soar`; `ufw` của `wazuh01` khớp ACL; data-model §4 không có đường từ
WAN/DMZ/Internal tới VMnet8 hay tailnet; quickstart có C2 (ngoài allowlist bị chặn), C3 (các vùng không
tới được kênh), C4 (egress không phải Tailscale từ `wazuh01` bị chặn + alert).

### Đánh đổi: Tailscale trong `wazuh01` so với Tailscale subnet router trên host

| Khía cạnh | Trong `wazuh01` (chọn) | Subnet router trên host (bản plan trước) |
|---|---|---|
| Định tuyến | Không có: `wazuh01` là điểm cuối, `ip_forward=0` | Host định tuyến tailnet → `10.10.40.10/32`; còn nghi vấn về IP forwarding của Windows |
| IP nguồn ở Wazuh | Đúng IP tailnet của thiết bị SOAR → alert theo cả tài khoản lẫn nguồn | Luôn là `10.10.40.1` (SNAT), chỉ quy trách nhiệm theo tài khoản |
| Webhook | Gửi thẳng tới MagicDNS của SOAR qua `tailscale0` | Cần relay `portproxy` trên host + `/etc/hosts` trick |
| Log lưu lượng bị ACL chặn | Log `tailscaled` nằm ngay trên `wazuh01` → đọc local, không cần agent trên host | Phải cài agent Wazuh lên host |
| Vai trò host | Chỉ là trạm quản trị (dashboard, provisioning) | Thành router vào SOC — tin cậy đặt vào host cao hơn |
| **VM có Internet** | **`wazuh01` có đường ra Internet** (NIC NAT) — đi ngược tinh thần "lab không có Internet"; phải siết egress bằng cgroup và cô lập VMnet8 | Không VM nào có Internet |
| **Hậu quả nếu `wazuh01` bị chiếm** | Kẻ tấn công ở trên máy có đường ra (bị `ufw` chặn trừ `tailscaled`, nhưng root có thể sửa `ufw`) → cần alert outbound bị chặn + FIM trên cấu hình `ufw`/`sysctl`/Tailscale | Kẻ tấn công trên `wazuh01` không có đường ra trực tiếp |
| Chứng chỉ TLS | Cần thêm SAN cho tên MagicDNS + IP tailnet của `wazuh01` | Giữ SAN `10.10.40.10` |
| Phụ thuộc VMware | VMnet8 (NAT) — VMware Workstation chỉ có một mạng NAT, nên phải chia sẻ có kiểm soát với cửa sổ provisioning | Không |
| Tài nguyên | ~50 MB trong `wazuh01` | ~50–100 MB trên host |

Kết luận: chọn Tailscale trong `wazuh01` vì bỏ hẳn định tuyến (cả host lẫn VM), cho log/alert có IP nguồn
thật và đơn giản hoá webhook. Bù cho việc `wazuh01` có Internet bằng: (1) NIC NAT chỉ kết nối ở profile
`integration`; (2) egress chỉ cho cgroup `tailscaled`, mọi outbound khác bị chặn + log + alert (100410);
(3) `ip_forward=0` + FIM (syscheck) trên `/etc/ufw/`, `/etc/sysctl.d/`, cấu hình `tailscaled` → alert
khi bị sửa (100411); (4) VMnet8 độc quyền, kiểm bằng `lab-netcheck.ps1`; (5) ACL + `ufw` hai lớp.

### Đánh đổi: NIC NAT kết nối suốt lúc lab chạy (constitution v4.0.0)

| | Kết nối mọi profile (chọn) | Chỉ kết nối ở profile `integration` (v3.0.0) |
|---|---|---|
| Nhóm SOAR/AI | Nhận alert thật của mọi kịch bản (S1–S8) ngay khi chạy, không phụ thuộc lịch bật kênh | Chỉ nhận alert khi chạy profile `integration`; alert S7–S8 chỉ pull bù được sau |
| Thời gian `wazuh01` có đường ra | **Suốt lúc lab chạy, gồm cả lúc kẻ tấn công giả lập đang hoạt động** — đây là khoảng `wazuh01` dễ bị nhắm nhất (nhận log do attacker tạo) | Chỉ trong phiên tích hợp |
| Vận hành | Một quy trình duy nhất (`lab-up.ps1`), ít bước tay | Phải nhớ bật/tắt kênh theo profile |

Bù cho thời gian có đường ra dài hơn — **luôn bật, được `lab-up.ps1` kiểm tra trước khi giữ NIC kết nối**:
(1) egress theo cgroup chỉ cho `tailscaled` (R-18); (2) `ip_forward=0`; (3) VMnet8 chỉ `wazuh01` khi lab
chạy (`lab-netcheck.ps1 -Mode Run`); (4) ACL tailnet deny-all + `tests` + drift check; (5) alert 100410
(outbound bị chặn), 100411 (cấu hình egress/forwarding/Tailscale bị sửa), 100412 (tailnet chạm cổng không
được phép). Thiếu một biện pháp → script ngắt NIC.

## Project Structure

### Documentation (this feature)

```text
specs/001-soc-infra-lab/
├── plan.md              # File này
├── research.md          # Phase 0: quyết định công nghệ, phương án đã loại, rủi ro
├── data-model.md        # Phase 1: thực thể, bảng IP, ma trận chính sách, danh mục rule/kịch bản
├── quickstart.md        # Phase 1: hướng dẫn kiểm chứng đầu-cuối
├── contracts/           # Phase 1: interface cho nhóm SOAR/AI
│   ├── integration-channel.md
│   ├── pull-api.md
│   ├── webhook.md
│   └── alert.schema.json
├── checklists/requirements.md
└── tasks.md             # Phase 2 (/speckit-tasks — chưa tạo)
```

### Source Code (repository root)

```text
.env.example                    # (đã tạo, phần host) biến placeholder: VMRUN, ISO_DIR, VM_DIR, WAZUH_SSH_TARGET, ...; sẽ thêm SOAR_*, TS_*
.gitignore                      # (đã tạo) .env, .lab-state/, *.key, *.pem, evidence/**/raw-secrets
configs/
├── opnsense/
│   ├── config.sanitized.xml    # export đã che mật khẩu/khoá
│   └── aliases.md              # alias host/port dùng trong rule (gồm TAILNET 100.64.0.0/10, NAT_VMNET)
├── tailscale/
│   ├── policy.hujson           # ACL tailnet + tests (không chứa bí mật) — nguồn sự thật
│   └── tailnet-settings.md     # thiết lập tailnet làm trên GUI: MagicDNS, hạn khoá thiết bị, duyệt thiết bị mới, thời hạn auth key
├── wazuh/
│   ├── manager/ossec.conf.tmpl # remote syslog, localfile (api.log, integrations.log, tailscaled, ufw.log), syscheck, <integration>
│   ├── decoders/               # 0100-opnsense-filterlog.xml (nếu cần), 0110-modsecurity.xml, 0120-wazuh-api.xml, 0130-soar-webhook.xml, 0140-tailscaled.xml
│   ├── rules/                  # 100100-web.xml, 100200-firewall.xml, 100300-ad.xml, 100400-channel.xml
│   ├── integrations/custom-soar-webhook.py
│   │   # Thay đổi (2026-11-26): tên thật custom-socwebhook.py + webhook-mock.py
│   ├── indexer/                # roles.yml, roles_mapping.yml, ism-retention-30d.json, audit.yml
│   ├── api/rbac-soar-ro.json   # policy/role read-only cho Wazuh API
│   │   # DEFERRED: không làm (T081) — SOAR chỉ dùng user Indexer `soar` (role soar_read)
│   ├── certs/config.yml.tmpl   # wazuh-certs-tool: SAN gồm 10.10.40.10 + ${WAZUH_TAILNET_FQDN} + ${WAZUH_TAILNET_IP}
│   └── dashboard/soc-lab.ndjson# saved objects: dashboard theo nguồn/kịch bản/IP/thời gian
├── wazuh01-os/
│   ├── netplan/50-lab.yaml.tmpl # ${WAZUH_MGMT_IFACE}: 10.10.40.10/24, KHÔNG default route, route 10.10.{10,20,30}.0/24 via 10.10.40.254;
│   │                           #   ${WAZUH_NAT_IFACE}: IP TĨNH ${WAZUH_NAT_IP} ngoài dải DHCP VMnet8, dhcp4: false, default route duy nhất via ${NAT_VMNET_GW}
│   ├── sysctl.d/90-no-forward.conf # net.ipv4.ip_forward=0, net.ipv6.conf.all.forwarding=0
│   ├── ufw/                    # user.rules, before.rules (cgroup match cho tailscaled), ufw.conf (logging on)
│   └── tailscale-up.args       # --advertise-tags=tag:wazuh --accept-routes=false --advertise-exit-node=false --ssh=false --accept-dns=true
├── web01/
│   ├── nginx/                  # site dvwa (reverse proxy → 127.0.0.1:8080), log format
│   ├── modsecurity/            # modsecurity.conf (audit JSON), crs-setup.conf, mode-block / mode-detect
│   ├── apache/ports.conf       # Listen 127.0.0.1:8080
│   └── dvwa/config.inc.php.tmpl
├── dc01/
│   ├── audit-policy.csv        # auditpol /backup
│   ├── sysmon/sysmonconfig.xml
│   │   # Thay đổi (2026-11-26): bỏ Sysmon
│   └── ad-seed.json            # OU, user mẫu, nhóm (không chứa mật khẩu)
└── kali01/nm-profiles/         # wan-sim.nmconnection, internal.nmconnection
scripts/
├── host/                       # PowerShell trên host
│   ├── LabCommon.psm1          # (đã viết) đọc .env/.vmx, vmrun, state cửa sổ provisioning, snapshot notes
│   ├── lab-up.ps1              # (đã viết) bật profile: RAM ≤ 12288 MB, kali01 VMnet, start, KẾT NỐI wazuh01/ethernet1,
│   │                           #   egress-check qua SSH, lab-netcheck -Mode Run; FAIL → ngắt NIC. -Stop, -DryRun
│   ├── lab-provision.ps1       # (đã viết) -Vm <vm> -Open/-Close: NGẮT wazuh01/ethernet1, kết nối NIC provisioning,
│   │                           #   lab-netcheck -Mode Provision, ghi docs/01-ky-thuat/snapshots/<vm>.md
│   ├── lab-snapshot.ps1        # tạo/khôi phục snapshot theo quy ước
│   │   # DEFERRED (T095); snapshot làm tay bằng vmrun: 20-demo-ready
│   ├── tailscale-policy-apply.ps1 # đẩy policy.hujson qua Tailscale API (tests chạy phía server)
│   │   # DEFERRED (T078): ACL quản lý tay trong admin console
│   ├── sync-to-wazuh01.ps1     # copy configs/scripts/tests cần cho wazuh01 vào /opt/soc-lab + .env.wazuh01
│   ├── sanitize-opnsense.ps1   # che bí mật trong config.xml export của OPNsense
│   └── new-evidence.ps1        # tạo evidence/<id>/<YYYYMMDD-HHMM>/ với meta.md
├── wazuh01/ install.sh, configure.sh, create-integration-accounts.sh, harden-egress.sh, tailscale-join.sh, gen-certs.sh
├── web01/   install.sh, waf-mode.sh (block|detect)
│   # Thay đổi (2026-11-26): thực tế tests/web01/t046-run.sh; không có waf-mode.sh
├── dc01/    01-promote-dc.ps1, 02-audit-policy.ps1, 03-sysmon-agent.ps1, 04-seed-ad.ps1
│   # Thay đổi (2026-11-26): chạy qua vmrun guest ops, không có script trong repo; không Sysmon
└── scenarios/ s1-sqli.sh … s8-priv-group.sh, repeat-latency.sh (chạy lặp + đo độ trễ), payloads/
    # Thay đổi (2026-11-26): thực tế tests/kali01/scenarios.sh s1|s2|s4|s5|s6|s7|s8 (không S3)
tests/
├── verify-logsource.sh         # mỗi nguồn có event trong N phút
├── verify-scenario.sh          # rule.id kỳ vọng xuất hiện ≤ 60 s
├── wazuh01/egress-check.sh     # ip_forward=0; curl ra ngoài bị chặn; tailscale prefs đúng; ufw khớp repo
├── logtest/                   # dòng log mẫu cho từng rule ID (wazuh-logtest)
├── integration/channel-accept-deny.sh # chạy trên thiết bị tag:soar: accept 55000/9200, deny phần còn lại
└── host/ lab-netcheck.ps1 (đã viết: -Mode Run|Provision), tailscale-policy-drift.ps1 (ACL + thiết lập tailnet)
tools/
└── mock-soar-receiver/         # receiver.py + README: nhận webhook, kiểm HMAC, ghi JSONL (chạy ngoài lab)
docs/
├── architecture.md, versions.md
├── network/ ip-plan.md, policy-matrix.md
├── interface/                  # bản xuất bản của contracts/ + CHANGELOG.md
├── runbooks/                   # dựng từng VM, khôi phục baseline, provisioning-window, demo
├── scenarios/                  # S1–S8, C1–C4: mục tiêu, bước, kết quả mong đợi, link evidence
│   # DEFERRED (T062/T069/T077): chưa có docs/01-ky-thuat/scenarios/
├── spikes/                     # SP1–SP6: kết luận spike Phase 0
├── snapshots/<vm>.md           # snapshot notes
├── evidence-template.md, compliance-matrix.md, constitution-history.md
evidence/<id>/<YYYYMMDD-HHMM>/  # ảnh, alerts.json (đã redact), commands.txt, pcap/ (phía attacker), meta.md
```

**Structure Decision**: repo là "hạ tầng dạng file", không có ứng dụng. Tách `configs/` (trạng thái mong
muốn), `scripts/` (cách áp dụng), `tests/` (cách kiểm chứng), `docs/` (tiếng Việt), `evidence/` (bằng
chứng) theo nguyên tắc II và IV. Cấu hình chứa bí mật luôn ở dạng `*.tmpl` + `.env`. Không còn
`configs/host/` hay script chạy Tailscale trên host.

## Complexity Tracking

| Điểm lệch / cần biện minh | Vì sao cần | Phương án đơn giản hơn bị loại vì |
|---|---|---|
| `wazuh01` có NIC NAT ra Internet (VM duy nhất), dual-homed giữa SOC và VMnet8 | Tailscale cần kết nối dịch vụ điều phối/DERP; constitution v4.0.0 cho phép đúng trường hợp này | (a) Subnet router trên host (v2.0.0): host thành router, SNAT che IP nguồn, cần relay webhook, nghi vấn IP forwarding Windows — người dùng chọn bỏ. (b) WireGuard trên OPNsense: cần NIC bridged + UDP mở ra LAN, chỉ dùng trong cùng LAN. (c) VM gateway riêng chạy Tailscale: thêm ≥ 0,5 GB và lại phải định tuyến/proxy vào `wazuh01`. **Kiểm soát**: NIC kết nối suốt lúc lab chạy nên các biện pháp bù luôn bật và được `lab-up.ps1` kiểm tra mỗi lần bật profile: egress chỉ cgroup `tailscaled`; `ip_forward=0`; VMnet8 độc quyền; ACL deny-all + tests; alert 100410–100412; FAIL → ngắt NIC. |
| VMnet8 dùng chung giữa `wazuh01` và cửa sổ provisioning của VM khác | VMware Workstation chỉ cho một mạng NAT (cần xác minh, R-19) | Mirror offline: tốn đĩa/công. **Kiểm soát**: `lab-provision.ps1` ngắt `wazuh01/ethernet1` trước khi kết nối NIC provisioning của VM khác; `lab-netcheck.ps1 -Mode Provision` FAIL nếu NIC kênh còn kết nối hoặc có VM thứ ba trên VMnet8; `-Mode Run` FAIL nếu VM nào khác `wazuh01` có NIC NAT kết nối (hoặc sẽ tự kết nối khi khởi động). |
| Host Windows có virtual adapter trên VMnet SOC/Mgmt (`10.10.40.1`) | Người đánh giá xem Wazuh Dashboard / OPNsense GUI từ host; chạy provisioning (SSH/WinRM) | VM quản trị riêng có GUI: tốn ≥ 2 GB, vượt ngân sách profile `ad`. **Kiểm soát**: chỉ VMnet SOC có host adapter; host không chạy Tailscale/relay cho lab; IP forwarding của Windows tắt; GUI OPNsense chỉ nghe trên SOC. |
| Cửa sổ NAT provisioning lặp lại trên nhiều VM (không phải vi phạm — ghi để kiểm toán) | Cài gói cần Internet | Mirror offline — như trên. **Kiểm soát**: từng VM một, `startConnected = FALSE`, `kali01` tắt và DVWA chưa chạy, ghi snapshot note, `lab-netcheck.ps1` PASS trước profile tấn công. |
