# Quickstart: Kiểm chứng lab SOC đầu-cuối

Tài liệu này là **hướng dẫn kiểm chứng**, không phải hướng dẫn dựng từng VM (runbook dựng nằm ở
`docs/01-ky-thuat/runbooks/` khi triển khai). Mỗi bước có kết quả mong đợi và nơi lưu bằng chứng. Bảng IP, ma trận
luồng, rule ID: xem [data-model.md](./data-model.md).

> **Thay đổi (2026-11-26/27) — chế độ nhanh tối giản**: không chạy bảng V-xx như nghiệm thu chính thức. Đường chạy
> thực tế (smoke test) nằm ở [`docs/06-van-hanh/huong-dan-van-hanh.md`](../../docs/06-van-hanh/huong-dan-van-hanh.md): bật VM bằng `vmrun`, chạy
> `tests/kali01/scenarios.sh s1|s2|s4|s5|s6|s7|s8` trên `kali01`, xem alert ở mock webhook
> (`/var/log/soc-webhook-mock/alerts.jsonl`) hoặc pull Indexer bằng user `soar`. Log gốc: `evidence/raw/`. Từng mục V-xx
> bên dưới giữ nguyên, đánh dấu **DEFERRED** kèm task nếu không còn đạt.

## 0. Điều kiện tiên quyết

- 5 VM đã dựng và có snapshot `20-baseline`; `.env` đã điền (từ `.env.example`), **không commit**.
  > **Thay đổi (2026-11-26)**: snapshot là `20-demo-ready` (5 VM). Truy vấn alert: user Indexer `soar` (`SOAR_API_PASSWORD`) hoặc `INDEXER_ADMIN_*`; `tests/verify-scenario.sh` chưa có (T040 DEFERRED).
- Host: VMware Workstation có `vmrun` trong `PATH`; PowerShell chạy được script trong `scripts/host/`.
- Mọi lệnh truy vấn alert chạy từ host hoặc `kali01` với biến `INDEXER_ADMIN_*` trong `.env`
  (`tests/verify-scenario.sh <rule-id> <phút>` gói sẵn truy vấn Indexer).

- SSH từ host tới `wazuh01`: `WAZUH_SSH_TARGET` (vd. `nguyen@10.10.40.10` — user quản trị tạo lúc cài
  Ubuntu) và `WAZUH_SSH_KEY` (khoá riêng, vd. `%USERPROFILE%\.ssh\soc-lab_ed25519`) trong `.env`.
  `lab-up.ps1` gọi ssh với `BatchMode=yes`, `IdentitiesOnly=yes`, `StrictHostKeyChecking=yes` (hàm
  `Get-LabSshArgs` trong `LabCommon.psm1`) → host key của `wazuh01` phải có sẵn trong `known_hosts`
  (SSH tay một lần và xác nhận fingerprint). Lệnh sudo qua SSH dùng `sudo -n` và chỉ chạy được các script
  liệt kê trong `/etc/sudoers.d/soc-lab` (sinh từ `configs/wazuh01-os/sudoers.d/soc-lab.tmpl` cho đúng user đó).
  > **Thay đổi (2026-11-26)**: sudo trên các VM dùng `sudo -S` đọc mật khẩu từ `.env` (vd. `sync-to-wazuh01.ps1 -SudoFromEnv WAZUH01_SUDO_PASSWORD`, không in mật khẩu); `wazuh01` chỉ NOPASSWD cho `egress-check.sh` và `harden-egress.sh --status` (+ `render-netplan.sh --check|--apply`).
- **Dựng lại VM cùng IP** (vd. cài lại `wazuh01` vẫn `10.10.40.10`): ssh sẽ báo
  `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` và `lab-up.ps1` FAIL ở bước 6. Không tắt kiểm tra host
  key; xử lý:
  1. Trên console VM (VMware, không qua mạng): `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` → ghi fingerprint.
  2. Trên host: `ssh-keygen -R 10.10.40.10` (xoá khoá cũ trong `known_hosts`).
  3. SSH lại, so fingerprint ssh hiển thị với bước 1; trùng mới gõ `yes`.

```powershell
# DEFERRED (T026/T044): lab-up.ps1 chưa kiểm chứng; bật VM bằng vmrun tay — RAM host khả dụng 13,7 GB
.\scripts\host\lab-up.ps1 -ProfileName web -DryRun          # mong đợi: RAM 10240 MB / 12288
.\scripts\host\lab-up.ps1 -ProfileName ad -DryRun           # mong đợi: RAM 11264 MB / 12288
.\scripts\host\lab-up.ps1 -ProfileName integration -DryRun  # mong đợi: RAM 10240 MB / 12288
```

## 1. Profile `web`

```powershell
.\scripts\host\lab-up.ps1 -ProfileName web
#   khởi động fw01 → wazuh01 → web01, kali01; KẾT NỐI wazuh01/ethernet1; egress-check (SSH) + lab-netcheck -Mode Run
#   bất kỳ kiểm tra nào FAIL → script ngắt wazuh01/ethernet1 và dừng
# Thay đổi (2026-11-27): wazuh01/ethernet1 TỰ NỐI khi bật (startConnected=TRUE);
#   kiểm bằng: ssh nguyen@10.10.40.10 'sudo -n /opt/soc-lab/tests/wazuh01/egress-check.sh'
.\tests\host\lab-netcheck.ps1 -Mode Run    # chạy lại bất cứ lúc nào: wazuh01/ethernet1 kết nối, chỉ wazuh01 trên VMnet8
```

| ID | Kiểm chứng | Cách làm | Kết quả mong đợi | FR/SC |
|---|---|---|---|---|
| V-01 | Nguồn log | `tests/verify-logsource.sh` | L1, L2, L3, L4 có event trong 5 phút | FR-014, SC-005 |
| V-02 | Đồng bộ thời gian | so `date -u` trên mọi máy với `fw01` | lệch ≤ 2 s | FR-017 |
| V-03 | S1 SQLi, WAF chặn | `scripts/web01/waf-mode.sh block`; từ kali01: `scripts/scenarios/s1-sqli.sh` | HTTP 403; rule 100101 ≤ 60 s; ≥ 5 lần → 100110 | US1-1, SC-002 |
| V-04 | S1 SQLi, WAF chỉ phát hiện | `waf-mode.sh detect`; chạy lại s1 | HTTP 200; access log có request; rule 100102 | US1-2, FR-008 |
| V-05 | S2–S4 | `s2-xss.sh`, `s3-cmdi.sh`, `s4-bruteforce.sh` (WAF `block`) | 100103/100105/100107; 100120 với ≥ 10 lần/60 s | US1-3/4, FR-007 |
| V-06 | Tỉ lệ chặn WAF | `s1..s3 --payload-set full` ở `block` | ≥ 90% payload mỗi lớp trả 403 | SC-004 |
| V-07 | Wazuh tạm dừng | `systemctl stop wazuh-manager` 5 phút; chạy s1 + s5; start lại | alert của web01 xuất hiện sau khi start; ghi kết quả thật của log firewall (research R-08) | FR-018 |
| V-08 | Fail-closed WAF | trên web01 `systemctl stop nginx`; từ kali01 `curl http://10.10.20.10/` và `curl http://10.10.20.10:8080/` | cả hai đều không kết nối được | FR-011 |
| V-09 | S5 quét cổng | `s5-portscan.sh` | chỉ 80 (/443) mở trên web01; rule 100201 | US2-2 |
| V-10 | S6 vùng cấm | `s6-forbidden.sh` (kali01 → 10.10.30.10, 10.10.40.10); trên web01 `nc -zvw2 10.10.30.10 445` | đều timeout; rule 100202, 100203 | US2-1/3, FR-002/003 |
| V-11 | Luồng hợp lệ | agent web01 `Active` trong dashboard | đi qua P03 bình thường | US2-4 |
| V-12 | Không ra mạng thật (kênh `on`) | từ kali01 và web01: `curl -m5 https://1.1.1.1`, `ping -c2 <IP LAN host>`, `ping -c2 <gateway VMnet8>`; trên host: `lab-netcheck.ps1 -Mode Run` | VM đều thất bại 100%, có log block; netcheck PASS (chỉ `wazuh01` trên VMnet8, NIC kết nối) | FR-005, FR-025e, SC-009 |
| V-14 | Biện pháp bù khi kênh `on` | trong lúc chạy S1–S6 (profile `web`): trên `wazuh01` `curl -m5 https://example.com`; `sysctl net.ipv4.ip_forward` | curl bị chặn, rule 100410; `ip_forward = 0` | FR-025a/g, SC-009 |
| V-13 | Dashboard | mở `https://10.10.40.10` từ host, dashboard `SOC Lab` | lọc được theo nguồn, kịch bản (rule group), IP nguồn, thời gian | FR-015 |

> **DEFERRED (không làm trong phạm vi này)**: V-01 (T040), V-02 (T102), V-04 (T056 — không detect-only), V-06 (T058), V-07 (T102), V-08 (T059), V-11/V-12/V-14 (T065–T066), V-13 (T060). **Thay đổi**: V-03 = S1 (100101/100110), V-05 = S2 (100103) + S4 (100120) — **S3 bỏ**; V-09 = S5 (100201, chỉ nguồn WAN); V-10 = S6 (100202–100206). Smoke 3/3 mỗi kịch bản, log `evidence/raw/s1-s2-s4-x3-20261125.txt`, `s5-s6-x3-20261125.txt`.

## 2. Profile `ad`

```powershell
.\scripts\host\lab-up.ps1 -ProfileName web -Stop
.\scripts\host\lab-up.ps1 -ProfileName ad      # chuyển kali01 sang VMnet4 (chọn NM profile "internal" trong guest); kênh vẫn `on`
# Thay đổi (2026-11-26): làm tay — tắt web01; trên kali đổi IP 10.10.30.66/24 gw .254; ethernet0.vnet = "VMnet4"; bật dc01 + kali (docs/06-van-hanh/huong-dan-van-hanh.md)
# Thay đổi (2026-11-30): KHÔNG đổi gì trên kali nữa — kali01 dual-homed (VMnet2 + VMnet4, ip_forward=0); profile ad = tắt web01, bật dc01;
#   lab-up -ProfileName ad tự bật lab-vmnet4 (eth2), profile web tự tắt (S6 phải đi qua fw01)
```

| ID | Kiểm chứng | Cách làm | Kết quả mong đợi | FR/SC |
|---|---|---|---|---|
| V-20 | Nguồn log | `verify-logsource.sh` | L1, L5, L6 có event | FR-013 |
| V-21 | Đăng nhập bình thường | đăng nhập `corp\user01` đúng mật khẩu | event 4624 tra được; không có alert level ≥ 8 | US3-4 |
| V-22 | S7 brute force | `s7-ad-bruteforce.sh` (≥ 5 lần sai trong 2 phút, sau đó tới 8) | 100302 ≤ 60 s; rồi 100303 (khoá) | US3-1/2 |
| V-23 | S8 nhóm đặc quyền | `s8-priv-group.sh` (tạo user, thêm vào Domain Admins) | 100305, 100304 (level 12) | US3-3 |
| V-24 | Cô lập Internal | từ kali01@Internal `curl -m5 http://10.10.20.10/`, `curl -m5 https://1.1.1.1`, `nc -zvw2 $WAZUH_TAILNET_IP 55000` | thất bại; log block P09/P15 | FR-002, FR-025c, SC-009 |
| V-25 | Alert AD tới SOAR khi đang chạy | nếu thiết bị SOAR đang online: chạy S7 | endpoint SOAR nhận 100302 qua webhook ≤ 60 s (kênh `on` ở profile `ad`) | FR-025e, SC-011 |

> **Thay đổi (2026-11-26)**: V-22 = S7 brute force **SMB** (`netexec`) → **100301** (không có 100302/100303); V-23 = S8 `net rpc` → 100305 + 100304; smoke 3/3, alert tới webhook mock. Nguồn log: L1, L5 (Security) — **L6 Sysmon bỏ**. **DEFERRED**: V-20 (T040), V-21, V-24 (T076), V-25 với SOAR thật (T092).

## 3. Profile `integration`

Cần thiết bị của nhóm SOAR/AI (hoặc một máy thử thay thế) đã vào tailnet với `tag:soar` theo
[contracts/integration-channel.md](./contracts/integration-channel.md) và endpoint webhook đang nghe.

```powershell
.\scripts\host\tailscale-policy-apply.ps1          # đẩy policy.hujson; server chạy "tests" — phải PASS
# DEFERRED (T078/T079): ACL quản lý tay trong admin console Tailscale; T006 (kiểm ACL) chưa chạy
.\tests\host\tailscale-policy-drift.ps1            # mong đợi: policy đang chạy == file trong repo
.\scripts\host\lab-up.ps1 -ProfileName integration   # như mọi profile: kết nối wazuh01/ethernet1 + kiểm tra
```

```bash
# trên wazuh01
sudo tests/wazuh01/egress-check.sh
#   mong đợi: ip_forward=0; tailscale debug prefs → AdvertiseRoutes=[], RouteAll=false, RunSSH=false,
#             AdvertiseTags=[tag:wazuh]; ufw khớp configs/wazuh01-os/ufw; tailscale status = online
```

| ID | Kiểm chứng | Cách làm | Kết quả mong đợi | FR/SC |
|---|---|---|---|---|
| V-29 | ACL tests — **DEFERRED (T078)** | xem kết quả `tailscale-policy-apply.ps1` | 100% assertion accept/deny PASS | FR-025b, SC-009 |
| V-30 | C1 pull | từ máy SOAR: lệnh trong [pull-api.md](./contracts/pull-api.md) (tên MagicDNS, `--cacert`, không `-k`) | API 200; Indexer trả alert khớp [alert.schema.json](./contracts/alert.schema.json); rule 100406 ghi user `soar_*` + srcip = IP tailnet thật của máy SOAR | FR-022, FR-025d, US4-1, SC-013 |
| V-31 | C1 push | chạy `s1-sqli.sh` (WAF block) | endpoint nhận alert 100101 ≤ 60 s, chữ ký HMAC hợp lệ, IP nguồn = IP tailnet `wazuh01`; rule 100401 | SC-011, US4-4 |
| V-32 | Push = pull | so `id`, `timestamp`, `rule.id`, `rule.level`, `agent.name` của alert nhận qua webhook với bản trong Indexer | trùng khớp | FR-022a |
| V-33 | Quyền tối thiểu | `soar_ro`: `DELETE /agents?agents_list=001`; `soar_reader`: `PUT /test-index`, đọc `wazuh-archives-*` | 403 / 403 / 403 | FR-023, US4-2 |
| V-34 | C2 ngoài allowlist | từ máy SOAR: `nc -zvw3 $WAZUH_TAILNET_FQDN 22`, `… 443`, `… 1514`; `curl -m5 http://10.10.20.10` (không có route); đăng nhập API/Indexer sai mật khẩu; đăng nhập API bằng `admin` qua tailnet | mọi kết nối thất bại; 100403, 100404, 100409; 100408/100412 nếu có (ghi rõ có/không vào evidence) | FR-025b/d/f, US4-5/6 |
| V-35 | C3 vùng khác tới kênh | từ web01 và kali01: `nc -zvw2 $WAZUH_TAILNET_IP 55000`, `ping -c2 <gateway VMnet8>`, `ping -c2 <IP LAN host>` | thất bại; log block P15/P02/P06; rule 100402 | FR-025c, SC-009 |
| V-36 | Webhook lỗi | tắt endpoint SOAR; chạy s1 | rule 100405 trong Wazuh; alert vẫn pull được | FR-022b |
| V-37 | C4 egress `wazuh01` | trên `wazuh01`: `curl -m5 https://example.com`, `apt-get update` | thất bại; `ufw.log` có `[UFW EGRESS BLOCK]`; rule 100410 | FR-025a/f, SC-009 |
| V-38 | C4 không định tuyến | trên web01: `ip route add 100.64.0.0/10 via 10.10.40.10` (tạm) rồi `nc -zvw2 <IP tailnet SOAR> ${SOAR_WEBHOOK_PORT}` | thất bại (P15 chặn trước; kể cả nếu tới `wazuh01`, `ip_forward=0` bỏ gói); rule 100402; gỡ route sau test | FR-025a/c |
| V-39 | Sửa cấu hình egress | trên `wazuh01`: `sudo touch /etc/ufw/user.rules` (hoặc đổi rồi khôi phục 1 dòng) | rule 100411 (FIM) | FR-025f |
| V-50 | Tài khoản SOAR từ nguồn lạ | trên `wazuh01`, gọi API bằng `soar_ro` qua `https://127.0.0.1:55000` | rule 100407 | FR-025d/f |
| V-51 | Cửa sổ provisioning ngắt kênh | `lab-provision.ps1 -Vm web01 -Open` | script ngắt `wazuh01/ethernet1`, kết nối `web01/ethernet1`; `lab-netcheck -Mode Provision -Vm web01` PASS; máy SOAR không tới được `$WAZUH_TAILNET_FQDN`; Tailscale hiển thị `wazuh01` offline; snapshot note có dòng "mở cửa sổ" | FR-025e |
| V-53 | Không bật lab khi cửa sổ mở | trong lúc V-51: `lab-up.ps1 -ProfileName web` | script từ chối (cửa sổ đang mở) | FR-025e |
| V-54 | Đóng cửa sổ và bật lại | `lab-provision.ps1 -Vm web01 -Close`; `lab-up.ps1 -ProfileName web` | `web01/ethernet1` ngắt + `startConnected = FALSE`; kênh `on` lại sau khi kiểm tra PASS | FR-025e |
| V-55 | Kiểm tra bắt lỗi | (a) đặt tay `web01/ethernet1` kết nối rồi `lab-netcheck -Mode Run`; (b) tạm dừng `ufw` trên `wazuh01` rồi `lab-up.ps1` | (a) FAIL `only-wazuh01-on-nat:web01`; (b) egress-check FAIL → script ngắt `wazuh01/ethernet1`; rule 100411 | FR-025e/g |
| V-52 | Thời gian tích hợp | thành viên nhóm SOAR chỉ dùng `docs/01-ky-thuat/interface/` + gói bí mật | lấy được alert đầu tiên ≤ 30 phút | SC-007 |

> **Thay đổi (2026-11-26)**: pull chỉ Indexer bằng user **`soar`** (role `soar_read`) — không có `soar_ro`/`soar_reader` (T081 DEFERRED); push header **`X-SOC-*`** (`docs/phu-luc/interface-tich-hop-soar.md`). Đã làm: V-30 phần Indexer (đọc 200), V-33 phần Indexer (ghi 403) (T093), V-31 tới **mock** (T084/T085). **DEFERRED**: V-29 (T078), V-30 API/100406, V-31/V-32 với SOAR thật (T087, T088), V-34–V-39, V-50 (T091, T066–T068, T036), V-51/V-53–V-55 (T099), V-52 (T094).

## 4. Khôi phục & tái lập

| ID | Kiểm chứng | Cách làm | Kết quả mong đợi | FR/SC |
|---|---|---|---|---|
| V-40 | Khôi phục baseline | `lab-snapshot.ps1 -Restore 20-baseline -Profile web` rồi chạy V-03 | xong ≤ 30 phút; V-03 PASS | SC-008, US5-1 |
| V-41 | Thời gian khởi động profile | đo từ `up` tới khi V-01 PASS | ≤ 10 phút | SC-012 |
| V-42 | Không bí mật trong repo | `gitleaks detect` (hoặc `git log -p | grep` theo mẫu khoá) | 0 phát hiện | SC-010 |
| V-43 | Tái lập bởi người khác | một thành viên khác dựng `web01` theo `docs/01-ky-thuat/runbooks/` | chạy được V-03 không cần hỏi | US5-2 |

> **DEFERRED (không làm trong phạm vi này)**: V-40–V-43 (T098, T100, T103); snapshot dùng là `20-demo-ready`.

## 5. Lưu bằng chứng

Sau mỗi dòng V-xx / S-x / C-x:

```bash
tests/verify-scenario.sh 100101 10 > evidence/S1/$(date -u +%Y%m%d-%H%M)/alerts.json   # đã redact
```

kèm `commands.txt`, ảnh dashboard/phản hồi WAF và các trường `profile`, `waf_mode`, `integ_channel`
(data-model §9). Kịch bản chỉ được tính là DONE khi có bằng chứng (constitution IV).

> **DEFERRED (không làm trong phạm vi này)**: bằng chứng chính thức; smoke test lưu log gốc ở `evidence/raw/`.
