# Phụ lục B — Phiên bản Phần mềm & Nhật ký Tiến độ

> Tài liệu này gộp nội dung từ 4 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/phu-luc/phien-ban-va-tien-do.md -->

# Phiên bản phần mềm đã pin

Mỗi dòng: thành phần, phiên bản cài thật, nguồn, cách giữ (pin/hold), task, bằng chứng. Nâng cấp chỉ làm trong
cửa sổ provisioning và cập nhật bảng này (constitution: không dùng "latest").

| Thành phần | Máy | Phiên bản | Nguồn | Pin | Task | Bằng chứng |
|---|---|---|---|---|---|---|
| VMware Workstation Pro | host | 17.6.4 build-24832109 | — | — | T001 | `evidence/SPIKE-SP3/20261124-0412/vmware-version.txt` |
| Ubuntu Server | `wazuh01` | 22.04 LTS (jammy), kernel 5.15.0-119-generic | ISO | — | T003 | `evidence/ISO/20261124-0440/sha256.txt`, `evidence/T005/20261124-1008/machines-wazuh01.png` |
| Ubuntu Server | `web01` | 22.04.5 LTS, kernel 5.15.0-119-generic; snap nền có sẵn: core20 20240416, lxd 5.0.3-80aeff7, snapd 2.63 (không chọn thêm) | ISO `ubuntu-22.04.5-live-server-amd64.iso` (cài offline) | — (chưa apt update — không có mạng lúc cài) | T023 | `evidence/T023/20261124-1727/console-facts.png`, `docs/phu-luc/snapshot-he-thong.md` |
| Kali Linux | `kali01` | **2024.4** (Kali Rolling, ảnh VMware amd64 ngày 2024-11-30) | ảnh dựng sẵn `kali-linux-2024.4-vmware-amd64` (kali.org) | chưa cập nhật (NAT ngắt) | T025 | `evidence/T025/20261125-1117/vmx-prep.txt` |
| Windows Server | `dc01` | 2022 Standard **Evaluation** (Desktop Experience), build **20348.587**; Licensed eval 180 ngày từ 2026-11-25 (→ ~2027-05-24), rearm còn 6 | ISO `SERVER_EVAL_x64FRE_en-us.iso` (SHA-256 `evidence/ISO/20261124-0440/sha256.txt`) | không Windows Update (không có mạng) | T024 | `evidence/T024/20261125-1144/os-facts.png`, `slmgr-activated.png`, `docs/phu-luc/snapshot-he-thong.md` |
| OPNsense | `fw01` | **26.7** (amd64), base **FreeBSD 15.1-RELEASE-p1** | ISO `OPNsense-26.7-dvd-amd64.iso` (SHA-256 `evidence/ISO/20261124-0440/sha256.txt`) | chưa cập nhật (không có đường ra Internet; cập nhật = gói tải trên host, T011/SP6) | T022 | `evidence/T022/20261124-1650/shell-checks.png` (`uname -r` = `15.1-RELEASE-p1`), `assign-interfaces.png` (`OPNsense 26.7 (amd64)`) |
| Wazuh (indexer, manager, dashboard) + Filebeat | `wazuh01` | **4.14.11-1** (filebeat 7.10.2-2) | installer `packages.wazuh.com/4.14/wazuh-install.sh` (assisted, từng thành phần) | `apt-mark hold`; repo Wazuh tắt sau cài | T032 | `evidence/T031-T033/20261125-1951/services.txt` |
| Tailscale | `wazuh01` | **1.104.7** (long `1.104.7-tfb3b9b296-g0651cc45e`, go1.27.4) | apt `https://pkgs.tailscale.com/stable/ubuntu jammy/main` | `apt-mark hold tailscale` | T005 | `evidence/T005/20261124-1008/t005-verify.txt` |

## Khoá ký repo apt

| Repo | Keyring | Fingerprint |
|---|---|---|
| pkgs.tailscale.com (stable) | `/usr/share/keyrings/tailscale-archive-keyring.gpg` | `2596 A99E AAB3 3821 893C 0A79 458C A832 957F 5868` (Tailscale Inc. Package repository signing key, rsa4096 2020-02-25) |

## Ghi chú

- `tailscale` đang **hold**: `apt upgrade` / unattended-upgrades không nâng. Nâng cấp = `apt-mark unhold` trong
  cửa sổ provisioning → cài bản cụ thể → `apt-mark hold` → cập nhật bảng.
- Repo Tailscale được thêm qua `scripts/wazuh01/tailscale-join.sh` (`apt-get update` chỉ đọc list của repo này).


---

<!-- Nguồn gốc: docs/phu-luc/phien-ban-va-tien-do.md -->

# Báo cáo tiến độ Tuần 1–6 — soc-infra-lab

> **Nguồn dữ liệu**: toàn bộ `git log --all` của repo (118 commit — chốt tại thời điểm commit `6f5c13f`; các
> commit tài liệu nộp bài sau đó, gồm chính các file docs/ này, không nằm trong đếm này; xem `git log --oneline`
> để biết tổng số commit hiện tại). Nội dung mỗi tuần
> chỉ dựa trên commit thật — không bịa, không diễn giải ngoài message/nội dung commit.
>
> **Cách chia tuần**: khoảng thời gian **có commit thật** (24/11 → 05/12/2026, đúng 12 ngày)
> được chia thành 6 giai đoạn báo cáo bằng nhau, **mỗi giai đoạn 2 ngày**. Mỗi commit được
> xếp vào giai đoạn theo **ngày commit thật** của nó (không sửa ngày commit). Đây là ranh giới
> *báo cáo*, không phải tuần lịch.
>
> **Hash**: dạng ngắn, theo lịch sử hiện tại (đã rewrite để dọn IP/tên tailnet thật — xem
> `.gitignore` và các commit ngày 05/12).

| Tuần | Khoảng ngày | Số commit |
|---|---|---|
| Tuần 1 | 24–25/11/2026 | 37 |
| Tuần 2 | 26–27/11/2026 | 54 |
| Tuần 3 | 28–29/11/2026 | 9 |
| Tuần 4 | 30/11–01/12/2026 | 8 |
| Tuần 5 | 02–03/12/2026 | 1 |
| Tuần 6 | 04–05/12/2026 | 9 |
| **Tổng** | 24/11–05/12/2026 | **118** |

---

## Tuần 1 — 24–25/11/2026 (37 commit)

**Tóm tắt việc đã làm:**

Khởi tạo repo và đặt nền hạ tầng lab SOC. Hai mảng chính:

- **Spike & biện pháp bù kênh tích hợp (24/11)**: thiết lập policy tailnet và cài Tailscale
  1.104.7 trên wazuh01 (join `tag:wazuh`); dựng bộ lọc egress theo cgroup của `tailscaled`
  (T007/T008) — chốt luật R1+R3, recheck 17/17, phân loại log chặn; script host đo trạng thái
  NIC (T010, kết luận SP5 không đạt nên `lab-netcheck` đọc carrier qua SSH thay vì
  `vmrun readVariable`); spike DNS/MagicDNS (T009/SP2 đạt: `tailscaled` online cả khi không có
  DNS, tắt logtail).
- **Dựng máy ảo & firewall (24–25/11)**: chuẩn bị và hoàn tất `.vmx` cho fw01 (T022: MAC tĩnh,
  RTC `diffFromUTC=0`, e1000), web01 (T023: SSH chỉ khoá), dc01 (T024: Windows Server 2022 Eval
  20348.587), kali01 (T025: IP tĩnh 10.10.10.66, Kali 2024.4); mỗi máy chụp snapshot
  `00-os-installed`. Bắt đầu cấu hình OPNsense (T027): fw01 đặt UTC, GUI/SSH chỉ LAN, SSH root
  chỉ khoá — **phát hiện lệch giờ −2401 s do host Modern Standby** và resync từ UTC host; WAN bỏ
  `blockpriv/blockbogons`, tắt Dnsmasq/DHCP, 15 alias khớp pfctl (15 lúc bước 5; 16 sau khi thêm `P_DNSNTP` ở bước 6b), rule SOC + tắt default-allow
  LAN, tắt anti-lockout (P11 PASS). Sang T028: P15 floating chặn+log TAILNET/NAT_VMNET, WAN
  P01/P02.

**Danh sách commit:**

- `d61fcc5` Khởi tạo repo: thiết kế lab SOC, script host/wazuh01, bằng chứng SP3/T002/T003
- `e7eaa14` T004: policy tailnet, thiết lập Tailscale, bằng chứng SP4
- `adf6b33` T005: cài Tailscale 1.104.7 trên wazuh01, join tag:wazuh
- `a8fa5bd` T007: bản nháp ufw egress theo cgroup tailscaled (SP1)
- `19aee28` T008: chuẩn bị script áp bộ lọc egress và test plan (chưa chạy)
- `7a9158c` T008: chốt luật R1+R3, sửa lỗi ufw reload/C08/C09/encoding, bằng chứng
- `fdf0a05` T008 xong: recheck 17/17, phân loại log chặn, AccuracySec=1s cho timer
- `1aa948f` T010: script host đo trạng thái NIC (vmrun vs carrier), power cycle, Q1/Q2
- `5ae3491` T010 xong (SP5 không đạt): lab-netcheck dùng carrier qua SSH thay readVariable
- `2e971ac` T009: chuẩn bị script SP2 (DNS, logtail, MagicDNS); so sánh Q4; sửa C16
- `603ad40` T009 xong (SP2 đạt): tailscaled online khi không có DNS, tắt logtail, C19
- `f6f2d7e` T022 chuẩn bị: runbook fw01, vmx-nic-map.ps1 (thứ tự card, MAC tĩnh)
- `f430ec0` T022 bước 3: fw01 rtc.diffFromUTC=0, MAC tĩnh 00:50:56:0A:01:<VMnet>, e1000
- `e02bde5` T022: kiểm fw01 từ host, bảng MAC tĩnh, phiên bản OPNsense, việc cho T027
- `17f306a` T022: ghi chú dnsmasq DHCP và ảnh WAN trước Apply cho T027
- `2ba4833` T023 chuẩn bị: web01 .vmx (RTC, startConnected, MAC tĩnh), runbook cài Ubuntu
- `333cf04` T022: xác nhận em0..em3 = MAC :02..:05 bằng ifconfig trên console
- `51c950c` T022 xong: snapshot fw01 00-os-installed (tắt, không RAM), snapshot note
- `f840e20` T023 bước 10 chuẩn bị: script tắt SSH mật khẩu + bật link ens33 trên web01
- `804b208` T023 xong: web01 SSH chỉ khoá, ens33 đọc được carrier, snapshot 00-os-installed
- `c9cf93a` T025 chuẩn bị: kali01.vmx (2 vCPU/2 GB, VMnet2 + NAT tắt, MAC tĩnh, RTC UTC), ghi chú dựng + phiên bản Kali 2024.4
- `dafd55a` T025 xong: kali01 IP tĩnh 10.10.10.66 (NM), eth1 NAT không địa chỉ, snapshot 00-os-installed; T027 ghi đường SSH host→kali01
- `8696f49` T024 chuẩn bị: runbook dựng dc01 (wizard VMware, cài Windows Server 2022, IP tĩnh, Tools, nghiệm thu)
- `f0db790` T024 bước B: dc01.vmx (MAC tĩnh 00:50:56:0A:04:04 VMnet4, syncTime off, sound/bt/hgfs off, Secure Boot, ISO autoconnect)
- `4f4d17e` T024 xong: dc01 Windows Server 2022 Eval 20348.587, D1 CopyFileFromHostToGuest PASS, snapshot 00-os-installed; ghi ngoại lệ NAT kích hoạt + T107 rearm trước 2027-05-24
- `c27508e` T027 chuẩn bị: runbook fw01 (B–12, GUI/CLI, khôi phục), chốt Q1–Q5, thêm P10k host→kali01:22 vào data-model §4.1
- `0c04d85` T027 bước B: hash backup config fw01; đính chính WAN blockpriv/blockbogons vẫn bật (T022), ghi cờ trigger_initial_wizard
- `40be1b9` T027 bước 1–2 PASS: fw01.lab.local UTC, GUI/SSH chỉ LAN, SSH root chỉ khoá, console có mật khẩu; ghi host key; phát hiện lệch giờ −2401 s do host Modern Standby
- `8cec3ef` T027: resync giờ fw01 từ UTC host (−2400.6 s → −0.006 s); kế hoạch lab-timesync.ps1 (T108), rủi ro R-22, ghi chú T037/T102
- `6dcb885` T027 bước 3 PASS: WAN bỏ blockpriv/blockbogons, mô tả SOC/DMZ/INT, IPv6 tắt (không cần reboot); backup after-step3
- `58742db` T027: sửa đường dẫn backup after-step3 trong backup.txt
- `b6fd889` T027 bước 4 PASS: Dnsmasq/DHCP tắt, Source NAT disabled, Unbound còn :53; backup after-step4
- `0deed2a` T027 bước 5 PASS: 15 alias trên fw01 khớp pfctl/config.xml; configs/opnsense/aliases.md; backup after-step5
- `4f0c37a` T027 bước 6 PASS: route host VMnet5, rule SOC P11/P10/P10k/P12/P13, tắt default allow LAN; SSH kali01 bằng khoá, lab-netcheck kali01 PASS; backup after-step6
- `239920f` T027 xong: anti-lockout tắt (P11 PASS), kali01 SSH chỉ khoá, route host vào vmnet-config.md; backup after-step6b
- `d82ae27` T028 bước 7 PASS: P15 floating (TAILNET, NAT_VMNET) chặn + log từ WAN/DMZ, đứng trước mọi rule interface; backup after-step7
- `652afe7` T028 bước 8 PASS: WAN P01 (→ web01 80/443) pass + log, P02 default deny + log; backup after-step8

---

## Tuần 2 — 26–27/11/2026 (54 commit)

**Tóm tắt việc đã làm:**

Giai đoạn nhiều việc nhất — gồm đợt chạy **"chế độ nhanh" xuyên đêm 26/11** đưa toàn bộ chuỗi
end-to-end lên hoạt động. Các mảng:

- **Hoàn tất firewall OPNsense (T028/T029)**: DMZ P03–P06, INT P07–P09, P10 host→dc01 RDP;
  chẩn đoán và sửa ntpd (dừng vì Time servers rỗng → dùng refclock LOCAL `127.127.1.0` + orphan),
  syslog TCP 514 tới wazuh01; chốt `policy-matrix` P01–P15 ↔ UUID/pf#, snapshot fw01 `01-policy`;
  `sanitize-opnsense.ps1` + `config.sanitized.xml` (23 giá trị REDACTED).
- **ufw mgmt allow-list wazuh01 (T013–T018)**: bỏ `[M1] accept-all`, thêm `10-soc-nopass` +
  C20/C21; `sync-to-wazuh01.ps1 -Apply/-Verify`; sửa loạt lỗi vận hành không người (treo
  `iptables-restore`, BOM UTF-8 + CR do PowerShell 5.1 khi pipe mật khẩu sudo); cửa sổ apt theo
  tiêu chí nội dung; `egress-check --require-online` 21/21; snapshot wazuh01 `05-egress-hardened`.
- **Cài Wazuh 4.14.11 (T031–T033)**: `config.yml.tmpl`, `gen-certs.sh` (SAN mgmt+tailnet),
  `install.sh`, `secure.sh` (mật khẩu từ `.env`, ISM 30d, logall_json) — hoàn tất all-in-one.
- **Đường log & rule (T034/T038/T039/T063/T064)**: fw01 → Wazuh → webhook; rule 100200–100203
  (filterlog fw01); **S5, S6 đạt 3/3**.
- **web01 WAF**: Nginx :80 → Apache mod_security2 + CRS + DVWA + agent (jammy không có module
  ModSecurity cho Nginx); rule web 100101/100103/100110/100119/100120; **S1/S2/S4 đạt 3/3**
  (T046–T054).
- **Giao diện SOAR & AD**: T093 user Indexer `soar` chỉ đọc + role riêng `soar_read` +
  `docs/phu-luc/interface-tich-hop-soar.md`; T084/T085 webhook HMAC + mock; T070–T075 AD `corp.internal`, rule
  100301/100304/100305, **S7/S8 đạt 3/3** (100201 giới hạn chỉ nguồn WAN để bỏ alert giả từ dc01).
- **Chốt trạng thái (27/11)**: snapshot `20-demo-ready` cả 5 VM; NIC NAT wazuh01 tự nối khi bật;
  đồng bộ specs/tasks/docs với cấu hình thật (`CHANGES-vs-design.md`, `decisions.md`), đánh dấu
  DEFERRED theo phạm vi rút gọn.

**Danh sách commit:**

- `fc6b42b` T028 bước 9 PASS: DMZ P03–P06, Unbound chỉ DMZ/SOC + override lab.local; backup after-step9
- `450732c` T028 bước 10 PASS: INT P07–P09, P15 trên em2, P10 host→dc01 RDP; backup after-step10
- `d4465dd` T028 bước 11 chẩn đoán: ntpd dừng vì Time servers rỗng (ntpd_enabled cần timeservers) → dùng refclock LOCAL 127.127.1.0
- `c1e424c` T028 bước 11 PASS: ntpd (LOCAL + orphan 12) phục vụ DMZ/INT/SOC, dc01 lệch −0.48 s, syslog TCP 514 tới wazuh01; backup after-step11
- `00db9c9` T028 xong: policy-matrix P01–P15 ↔ UUID/pf#, pf-rules.txt, snapshot fw01 01-policy; P04 giữ UDP (theo dõi TCP 53)
- `82512ff` T029 xong: sanitize-opnsense.ps1 + configs/opnsense/config.sanitized.xml (từ backup 01-policy, 23 giá trị REDACTED, tự kiểm PASS)
- `774e7bd` Ghi hiện trạng wazuh01 (chỉ đọc): egress-check PASS bản cũ, lệch repo, NIC NAT ngắt
- `18bc72c` T013/T014/T017 viết: user.rules allow-list NIC mgmt (bỏ [M1] accept-all), Q4-A, 10-soc-nopass + C20/C21, sync-to-wazuh01.ps1 -Apply
- `b150cc2` T013/T014: sửa treo nạp thử (iptables-restore -w FILE bỏ qua file, đọc tty) — stdin redirect, timeout mọi bước; thử thật netns PASS
- `2a783c1` T013/T014: bằng chứng lần chạy -Apply bị treo (trước khi sửa)
- `f2faa4e` T013/T014: C21 kiểm nghĩa (ufw viết lại user.rules từ tuple), E06 = policy + LOG ufw; C16 chấp nhận NoState khi NIC NAT ngắt; sync -Verify + Invoke-Native (hết NativeCommandError)
- `21a1f98` egress-check C21: in thêm dấu hiệu ufw đã viết lại user.rules (chú thích/LOG thô còn hay mất)
- `ff86515` sync-to-wazuh01: kỳ vọng thử cổng (OrderedDictionary khoá số = chỉ số), bước wazuh01 vào t017-verify.sh (hết mất dấu "), egress-check trong phiên ssh -t sau sudo -v (không dựa NOPASSWD)
- `992e2a0` T013 xong (mgmt allow-list, Q4-A, C21 PASS); T014 phần lớn; thêm tests/wazuh01/t015-t016.sh cho T015/T014 cửa sổ/T016
- `d943bf0` t015-t016.sh: tiêu chí cửa sổ apt theo nội dung (Get/Hit vs Failed to fetch; apt trả 0 với cảnh báo W), thêm pha window
- `d291d7a` T014/T015/T016/T017 xong: cửa sổ apt (tiêu chí nội dung), egress-check --require-online 21/21, kiểm âm C01/C11/C12/C09; nhật ký NIC NAT wazuh01
- `41f562f` T031–T033 viết: config.yml.tmpl + gen-certs.sh (ký lại SAN mgmt+tailnet, giữ khoá/subject), install.sh (installer 4.x mới nhất, pin hold, heap 1g, bind 0.0.0.0, cert API), secure.sh (mật khẩu từ .env, ISM 30d, logall_json); sync -RunRoot/-Nat; T012 xong; đánh dấu DEFERRED US3/US5/T089/T090/T094/Polish
- `ca9f024` T018 xong: wazuh01 snapshot 05-egress-hardened (tắt, không RAM), xoá 03-tailscale-joined; ghi phát hiện stop soft → halt không cắt nguồn
- `071c479` t031-t033-run: ghi journal lần boot trước + fsck (điều tra halt không cắt nguồn ở T018)
- `8cda561` sync-to-wazuh01: -SudoFromEnv (sudo -S qua stdin, chạy không người)
- `cf0c85f` tasks: phạm vi qua đêm — DEFERRED theo danh sách, kích hoạt lại T070–T075 bản gọn
- `8900b4c` sudo-run.sh: bỏ CR của PowerShell khi đưa mật khẩu sudo qua stdin (lần -SudoFromEnv đầu bị sudo từ chối)
- `de030ca` sudo-run/sync: bỏ BOM UTF-8 + CR mà PowerShell thêm khi pipe mật khẩu
- `41a7ee3` sudo-run: bỏ BOM UTF-8 + CR mà PowerShell 5.1 thêm khi pipe vào exe
- `17c3be0` sudo-run: một lần sudo -S chạy script (cache sudo theo PID cha khi không tty); configure.sh T034/T084/T085 + integration HMAC + mock
- `f04eaf0` web01 t046-run.sh (Nginx+ModSecurity+CRS+DVWA+agent trong cửa sổ NAT), kali01 scenarios.sh (S1,S2,S4–S8)
- `39e31f2` T031–T033 xong: Wazuh 4.14.11 all-in-one, SAN tailnet, mật khẩu .env, ISM 30d
- `4320754` T034/T039/T063/T064: rule 100200–100203 (filterlog fw01), t034-run.sh; sync đưa SOAR_WEBHOOK_* vào .env.wazuh01
- `5687f4a` rule S6: điều kiện nguồn khẳng định theo vùng (srcip ! không phải phủ định); tắt vulnerability-detection
- `d955e47` T034/T038/T039/T063/T064 xong: fw01 → Wazuh → webhook; S5, S6 đạt 3/3
- `efbc3f7` web01 agent: log nginx dạng syslog (dòng thô), bỏ modsec_audit JSON
- `bf610c3` web01 t046: giữ route SOC qua fw01 khi mở cửa sổ NAT (SSH của host bị reset do bất đối xứng)
- `1e381cf` web01: WAF = Apache mod_security2 + CRS sau Nginx :80 (jammy không có libnginx-mod-http-modsecurity), remoteip
- `dcef306` web01: sửa sed cấu hình DVWA (không dùng $_DVWA)
- `5182772` web01: sed DVWA giữ \1 (thay ký tự \x01 do escape)
- `af3bcd0` rule web 100101/100103/100110/100119/100120 (S1, S2, S4)
- `3dd4151` morning.md: trạng thái dừng do hết quota (S5/S6 đạt, S1 đang chạy, còn S2/S4/T093/AD)
- `1a89cbc` morning.md: S1 đạt 3/3
- `b1d3e6e` morning.md: S2 đạt 3/3
- `1c2dedf` T046–T054 xong: web01 WAF + agent, S1/S2/S4 đạt 3/3
- `f8de7e3` T093: t093-run.sh tạo user Indexer soar chỉ đọc
- `616a247` T093: role soar_read riêng (readall reserved)
- `02672a6` T093: docs/phu-luc/interface-tich-hop-soar.md (pull Indexer user soar, push webhook HMAC, mẫu alert) + root-ca.pem
- `5b7ba25` T084/T085/T093 xong
- `1eaec57` T074 rule AD 100301/100304/100305; S8 dùng net rpc
- `2d2f7e2` T070–T075 xong: AD corp.internal, S7/S8 đạt 3/3; 100201 chỉ nguồn WAN (bỏ alert giả từ dc01)
- `44b9ff9` morning.md: S1, S2, S4–S8 đạt 3/3 + smoke cuối PASS; T093 xong
- `dc2944c` morning.md: S1, S2, S4–S8 đạt 3/3 + smoke cuối PASS
- `04e9871` snapshots: 20-demo-ready cho fw01/wazuh01/web01/kali01/dc01 (tắt lab sau chế độ nhanh)
- `ba1a678` wazuh01: NIC NAT tự nối khi bật (ngoại lệ có chủ đích cho chế độ ổn định)
- `e47b22f` specs: đánh dấu Thay đổi/DEFERRED theo quyết định thực tế (chế độ nhanh tối giản)
- `959c07c` tasks: chú thích phạm vi rút gọn + danh sách DEFERRED; tick T019–T021
- `d6e5e8c` docs: đồng bộ interface/runbook/snapshot/network với cấu hình thật
- `fd30653` docs: CHANGES-vs-design.md (thiết kế | thực tế | lý do) và decisions.md

---

## Tuần 3 — 28–29/11/2026 (9 commit)

**Tóm tắt việc đã làm:**

Chuyển webhook từ mock sang **SOAR thật qua HTTPS cổng 443**: egress [T2] chỉ cho ra dải tailnet,
ACL khớp admin console, kiểm TLS bằng CA riêng (`SOC-AIsoar-Lab-CA`), và **dọn IP/tên tailnet thật
khỏi tài liệu**. Thêm header `X-SOC-Webhook-Key` → nhận **202 ngay lần 1**, kéo trung vị độ trễ
**S1 147 s → 19 s, S5 327 s → 29 s**; body được bọc `{"source":"wazuh","source_mode":"live",
"alert":…}`. Chụp snapshot `30-soar-connected` (5 VM). Bắt đầu **Active Response**: firewall-drop
cho web01 (timeout 900 s) + rule 100150 + webhook báo kết quả AR. Đưa thư mục evidence có IP tailnet
thật của SOAR vào `.gitignore`.

**Danh sách commit:**

- `6885332` wazuh01: webhook SOAR cổng 443 (HTTPS), egress [T2] chỉ tới dải tailnet
- `a26a378` webhook SOAR HTTPS 443: tài liệu, ACL khớp console, kiểm TLS bằng CA riêng
- `6653977` webhook thật sang SOAR (HTTPS + CA SOC-AIsoar-Lab-CA); dọn IP/tên tailnet thật khỏi tài liệu
- `e461600` snapshot 30-soar-connected (5 VM, tắt mềm, không RAM); bằng chứng SOAR 500 lần đầu
- `8bf5b60` webhook SOAR: thêm header X-SOC-Webhook-Key; retry 429, 4xx khác không thử lại
- `c05f039` Kết quả kênh SOAR sau X-SOC-Webhook-Key: 202 ngay lần 1; S1 trung vị 147 s → 19 s, S5 327 s → 29 s
- `1385aa8` webhook SOAR: body bọc {"source":"wazuh","source_mode":"live","alert":…}; đo lại S1/S5
- `b97afa1` Active Response firewall-drop cho web01 (timeout 900 s) + rule 100150 + webhook kết quả AR
- `87f5f97` gitignore: bỏ evidence/T034/20261129-1616 (log có IP tailnet thật của SOAR)

---

## Tuần 4 — 30/11–01/12/2026 (8 commit)

**Tóm tắt việc đã làm:**

Mở rộng Active Response và củng cố vận hành. Thêm tài khoản Wazuh API `soar_response` (RBAC AR
trên agent 001/002) kèm contract `active-response-api`; AR `netsh` cho dc01 (agent 002, timeout
900 s) với rule 100151/100152 — 100150 trở thành script AR dùng chung. Về mạng: kali01
**dual-homed** (VMnet2 + VMnet4, `ip_forward=0`), `lab-vmnet4` (eth2) chỉ bật ở profile `ad`, và
đổi mật khẩu mặc định user kali (T025). Sửa `lab-up`/`Set-LabKaliInternal` để vòng chờ SSH không
bị dừng vì stderr của `ssh.exe` (PowerShell 5.1), rồi mở rộng cách chờ SSH sang web01/kali01 trước
`lab-netcheck`. Dọn 4 user test `soc_bd*` sau S8 (disable + gỡ Domain Admins, giữ object để demo
lại). Thêm **W-05**: webhook sender ký thêm `X-SOC-Signature-V2` (HMAC timestamp + "." + body),
chạy song song V1.

**Danh sách commit:**

- `ecafec3` Tài khoản Wazuh API soar_response (RBAC AR trên agent 001/002) + contract active-response-api
- `e203c90` kali01 dual-homed (VMnet2 + VMnet4, ip_forward=0); lab-netcheck miễn startConnected của kênh wazuh01
- `6984e1a` kali01: lab-vmnet4 (eth2) chỉ bật ở profile ad; đổi mật khẩu mặc định user kali (T025)
- `e21a600` lab-up/Set-LabKaliInternal: vòng chờ SSH không dừng vì stderr ssh.exe (PS 5.1)
- `2196cfd` lab-up: chờ SSH mọi VM trước lab-netcheck (mở rộng fix e21a600 sang web01/kali01)
- `044cb1e` Active Response netsh cho dc01 (agent 002, timeout 900) + rule 100151/100152; 100150 dùng chung mọi script AR
- `3dbebcb` dọn 4 soc_bd* test user sau S8, disable + gỡ Domain Admins, giữ lại object để demo lại nếu cần
- `06839f8` W-05: webhook sender ký thêm X-SOC-Signature-V2 (HMAC timestamp + "." + body), song song V1

---

## Tuần 5 — 02–03/12/2026 (1 commit)

**Tóm tắt việc đã làm:**

Giai đoạn **ít việc nhất** — chỉ có **1 commit**, và là commit tài liệu (không thay đổi code/cấu
hình chạy). Nội dung: ghi lại **sự cố host ngủ ngày 02/12** (VMware tắt cứng mọi VM, wazuh01
offline) và việc fw01 lệch giờ **−20,57 giờ** sau đó. Ngày 03/12 **không có commit** nào.

Không có hoạt động nào khác được ghi nhận qua git trong giai đoạn này.

**Danh sách commit:**

- `7c4e237` docs: ghi sự cố host ngủ 2026-12-02 (VM tắt cứng, wazuh01 offline) + chỉnh giờ fw01 lệch −20,57 h

---

## Tuần 6 — 04–05/12/2026 (9 commit)

**Tóm tắt việc đã làm:**

Tài liệu hoá, chẩn đoán lỗi và vá vận hành. Ghi **ADR-63** mở rộng phạm vi Active Response
(S1/S2/S4/S7, timeout 900 s). Một chu trình **BUG/FIX log_format 651/652** được ghi lại trung thực
cả quá trình: thử sửa (`active-responses.log` log_format json cho decoder `ar_log_json`), ghi bug,
rồi **revert bản sửa**, và cuối cùng **đính chính — bác bỏ chẩn đoán log_format sai kèm bằng
chứng**; kèm ghi nhận rủi ro mất alert khi restart `wazuh-manager` lúc hàng đợi `integratord` còn
tồn đọng. Hai vá cuối cho `lab-up`: thêm `-i soc-lab_ed25519` vào lệnh SSH fw01 (sửa publickey
rejection) và **tự chỉnh giờ fw01 sau khi VM lên** (NTP WAN-sim chỉ `.LOCL.`, không tự sửa drift).
Cuối cùng đưa `gitleaks-report.json` vào `.gitignore`.

**Danh sách commit:**

- `4138159` docs: ADR-63 phạm vi Active Response mở rộng (S1/S2/S4/S7, timeout 900s)
- `f3b902d` fix: active-responses.log log_format json para decoder ar_log_json
- `73c5d9b` docs: BUG/FIX log_format log 651/652 mất sau host reboot
- `08d06dc` Revert "fix: active-responses.log log_format json para decoder ar_log_json"
- `566c520` docs: đính chính BUG/FIX 651/652 — chẩn đoán log_format sai, bác bỏ kèm bằng chứng
- `c925bd0` docs: ghi nhận rủi ro mất alert khi restart wazuh-manager lúc hàng đợi integratord tồn đọng
- `c50f1b1` docs: thêm -i soc-lab_ed25519 vào lệnh ssh fw01 trong morning.md (sửa publickey rejection)
- `5abeb43` feat(lab-up): tự chỉnh giờ fw01 sau khi VM lên (NTP WAN-sim chỉ .LOCL., không tự sửa drift)
- `9eafa1f` chore: ignore gitleaks-report.json

## Tuần 7 — 06–07/12/2026 (53 commit, tính tới hết phiên tài liệu hoá)

Hai mảng việc: (1) hoàn tất hồi quy/vá nốt các rule còn FP phát hiện trong kiểm thử trước đó (100103, 100304),
gộp bản vá vào `data-model.md`, chạy hồi quy đầy đủ 7/7 kịch bản + kiểm riêng dedup 100204–206; (2) xây dựng lại
toàn bộ bộ tài liệu dự án theo khung chuẩn 8-phase CNTT/ATTT (Project Charter → Closure), phản ánh đúng thực tế
đã triển khai, theo yêu cầu tổng hợp tài liệu cho mục đích bảo vệ đồ án.

**Mốc kỹ thuật chính:**
- `354f608`/`a2f2f39` — vá 100301 (S7, gom theo IP) và 100202–100206 (S6, dedup per-source) — thực hiện trước
  đó trong cùng đợt dọn FP.
- `4a00ca9` — vá 100103 (S2 XSS FP), `592e0de` — vá 100304 (S8 privilege-group FP, anchor tên nhóm).
- `14c7420` — cập nhật `data-model.md` §6 khớp 4 bản vá; `acc72a8`/`59a76dc` — hồi quy cuối cùng 7/7 kịch bản
  + kiểm riêng dedup 100204-206.
- `3db4102` — redact IP tailnet SOAR thật bị lộ trong case study LLD.md (phát hiện qua rà soát tài liệu, không
  phải qua gitleaks lần đầu — bài học bổ sung cho `docs/06-van-hanh/huong-dan-van-hanh.md`).
- `4f40f26` — bộ tài liệu thiết kế chuẩn (HLD/LLD/SDD/Runbook) ban đầu.

**Mốc tài liệu hoá (phiên làm việc này):** toàn bộ Phase 1–8 + tài liệu xuyên suốt theo khung chuẩn (~61 mục
catalog), xem chi tiết từng commit `docs(pm)`, `docs(requirements)`, `docs(design)`, `docs(network)`,
`docs(adr)`, `docs(testing)`, `docs(golive)`, `docs(ops)`, `docs(closure)` trong lịch sử git — không liệt kê
lại từng dòng ở đây vì số lượng lớn, xem `git log --oneline` để đối chiếu đầy đủ.


---

<!-- Nguồn gốc: docs/phu-luc/phien-ban-va-tien-do.md -->

# Ghi chú dựng VM (áp dụng ngay lúc tạo mỗi VM)

Các phát hiện trong lúc dựng VM mà mọi VM sau phải áp dụng từ đầu. Mỗi mục: phát hiện ở đâu, áp cho VM nào,
cách làm, cách kiểm.

## 1. Đồng hồ RTC của guest phải là UTC — `rtc.diffFromUTC = "0"`

- **Phát hiện**: T003 (`wazuh01`), 2026-11-24. Bằng chứng: `evidence/T003/20261124-0907/netplan-check.txt`
  (trước), `evidence/T003/20261124-0907/after-rtc-reboot.txt` (sau).
- **Triệu chứng**: `date -u` trong guest lệch **+7 giờ** so với UTC của host (đúng bằng múi giờ host UTC+7);
  `timedatectl` báo `RTC in local TZ: no`, `System clock synchronized: no`. VMware Workstation cấp RTC cho guest
  theo giờ địa phương của host, còn guest Linux đọc RTC như UTC. Lab không có NTP ra ngoài (NTP nội bộ ở
  `fw01`, chưa có), nên guest không tự sửa được → sai dấu thời gian log, FAIL V-02 (lệch ≤ 2 s).
- **Cách làm** (VM phải tắt; script kiểm không có VM khác đang chạy, sao lưu `.vmx`, idempotent):

  ```powershell
  .\scripts\host\vmx-set-rtc-utc.ps1 -Vm <vm> -Start
  ```

- **Áp cho**:

  | VM | Áp? | Ghi chú |
  |---|---|---|
  | `wazuh01` | ✅ đã áp (T003) | lệch sau khi sửa: 0 s |
  | `web01` (Ubuntu) | ✅ ngay sau khi tạo VM, **trước** khi cài OS | |
  | `kali01` (Kali) | ✅ ngay sau khi tạo VM | Linux coi RTC là UTC |
  | `fw01` (OPNsense 26.7 = FreeBSD 15.1) | ✅ **áp trước khi cài** (chốt 2026-11-24) | FreeBSD coi RTC là UTC (không có `/etc/wall_cmos_clock`); kiểm `date -u` sau khi cài (runbook T022) |
  | `dc01` (Windows) | ❌ không áp | Windows mặc định coi RTC là giờ địa phương → giữ mặc định của VMware; kiểm `w32tm /stripchart` / giờ UTC sau khi cài |

- **Kiểm** (ghi vào evidence của task tạo VM): so epoch `date -u +%s` trong guest với host, lệch ≤ 2 s;
  `grep rtc.diffFromUTC <vm>.vmx` = `"0"`.
- **Hệ quả phụ**: file tạo khi đồng hồ còn lệch có mtime ở tương lai cho tới khi giờ thật vượt qua; vô hại,
  nhưng nên áp sửa **trước khi cài OS** để tránh hẳn.

- **Bổ sung T027 (2026-11-25) — host ngủ**: `rtc.diffFromUTC=0` chỉ đúng **lúc boot**. Khi host vào Modern Standby,
  VM bị dừng và đồng hồ guest tụt đúng bằng thời gian ngủ (fw01 −2400.6 s sau 40 phút) — không có Tools time sync/NTP
  upstream để bắt kịp. Cách xử lý: không cho host ngủ khi lab chạy; resync giờ từ host (`lab-timesync.ps1`, T108;
  research R-22).

## 2. web01 (T023, 2026-11-24) — ghi chú khi dựng

| Mục | Giá trị / ghi chú |
|---|---|
| Hostname / user | `web01` / `nguyen` (đăng nhập SSH chỉ bằng khoá `soc-lab_ed25519`; mật khẩu user chỉ trong trình quản lý mật khẩu) |
| NIC | `ens32` = ethernet0 VMnet3 (MAC `00:50:56:0a:03:03`) `10.10.20.10/24`, gw `10.10.20.254`; `ens33` = ethernet1 NAT (MAC `00:50:56:0a:03:08`), `startConnected=FALSE` |
| Fingerprint host key ed25519 | `SHA256:b4lg41PvQT8/SKQWm3jsYtKCU0nY3LQu3u05E8nDCTM` (lấy từ máy; ký tự sau `KCU` là số **0**) |
| Kernel / OS | 5.15.0-119-generic / Ubuntu 22.04.5 LTS |
| Snap | `core20`, `lxd`, `snapd` có sẵn trong bản cài mặc định (không chọn thêm ở "Featured Server Snaps"); gỡ hay giữ quyết định ở task hardening web01 |
| Bộ cài báo `apt update` / mirror lỗi | **Bình thường**: cài offline, VM không có Internet (NIC NAT ngắt) — gói cập nhật làm trong cửa sổ provisioning |
| Ổ đĩa | LVM, `ubuntu-lv` 18.2 GB (đã chỉnh Max; mặc định bộ cài chỉ ~10 GB) |
| SSH mật khẩu | **tắt** bằng `/etc/ssh/sshd_config.d/10-soc-nopass.conf` (đứng trước `50-cloud-init.conf` do bộ cài tạo — với sshd, giá trị đầu tiên thắng) — `scripts/web01/t023-finish.sh` |
| `ens33` admin-down | bộ cài chọn *Disabled* → link không UP → không đọc được `carrier` (`Invalid argument`) → lab-netcheck FAIL `nat-state-readable`. Sửa: `/etc/netplan/60-soc-web01-nat.yaml` bật link **không địa chỉ, không DHCP** (giống wazuh01). Áp dụng cho kali01: NIC NAT phải UP-không-địa-chỉ |
| Đường SSH từ host | route host `10.10.20.0/24 via 10.10.40.254` (admin, `-p`) + luật mặc định "LAN → any" của fw01 (T028 sẽ thay bằng luật cụ thể cho `10.10.40.1 → 10.10.20.10:22`) |
| Đồng hồ | `rtc.diffFromUTC=0` trước khi cài; lệch so với host +0.58…+0.71 s (sai số ≤ RTT/2 ≈ 0.27 s); NTP chưa đồng bộ (chặn — chrony tới fw01 ở T037) |
| CD/DVD | `sata0:1.startConnected = FALSE`; đã `vmrun disconnectNamedDevice sata0:1` lúc chạy (`sr0` báo 2097151 sector = giá trị giữ chỗ khi không có đĩa) |

## 3. kali01 (T025, 2026-11-25) — chuẩn bị `.vmx` từ ảnh VMware dựng sẵn

Không cài từ ISO: dùng ảnh chính thức `kali-linux-2024.4-vmware-amd64` (đĩa `twoGbMaxExtentSparse`, 41 extent).
Bằng chứng: `evidence/T025/20261125-1117/vmx-prep.txt`.

| Mục | Giá trị / ghi chú |
|---|---|
| Thư mục / file | `D:\VMs\soc-lab\kali01\kali01.vmx`; **giữ nguyên** tên `kali-linux-2024.4-vmware-amd64.vmdk` + `-s001..-s041.vmdk` (descriptor tham chiếu theo tên, đã kiểm đủ 41 dòng `RW` + 41 file). Bản gốc: `kali01.vmx.orig` cạnh file (không commit) |
| Mở trong VMware | *File > Open* `kali01.vmx`; nếu hỏi *moved or copied* → chọn **I copied it** (sinh UUID mới) |
| Phần cứng | 2 vCPU (`cpuid.coresPerSocket=1`), 2048 MB (theo data-model, ảnh gốc 4 vCPU/2 GB); `virtualHW.version=8` giữ nguyên; `guestOS=debian12-64` (gốc `debian10-64`) |
| Đĩa | dung lượng ảo **~80 GB** (sparse, chiếm thực tế ~14 GB) — khác "40 GB" trong T025; giữ nguyên, không thu nhỏ |
| NIC | `ethernet0` custom **VMnet2** (WAN), e1000, MAC tĩnh `00:50:56:0A:05:02`, `startConnected=TRUE`; `ethernet1` **NAT**, e1000, MAC `00:50:56:0A:05:08`, `startConnected=FALSE` (`vmx-nic-map.ps1 -ExpectVnets VMnet2,NAT` PASS) |
| IP dự kiến | `eth0` `10.10.10.66/24`, gw `10.10.10.254` (WAN). Kịch bản `ad`: đổi `ethernet0` sang VMnet4 + `10.10.30.66` |
| NIC NAT trong guest | phải **UP, không địa chỉ, không DHCP** (bài học web01 §2) để `lab-netcheck` đọc `carrier` qua SSH; tên NIC → `NAT_IFACE_KALI01` trong `.env` |
| Đồng hồ | `rtc.diffFromUTC=0` (`vmx-set-rtc-utc.ps1`) trước lần bật đầu tiên; `tools.syncTime=FALSE` |
| Tắt | sound (`sound.present=FALSE`), bluetooth ảo (`usb.vbluetooth.startConnected=FALSE`), shared folders (`isolation.tools.hgfs.disable=TRUE`) |
| `annotation` | **đã xoá** (chứa user/pass mặc định `kali/kali`) |
| Mật khẩu mặc định | `kali/kali` phải đổi ngay lần đăng nhập đầu sang `${KALI_USER_PASSWORD}` (chỉ trong trình quản lý mật khẩu); nghiệm thu: đăng nhập `kali/kali` thất bại |
| Log Wazuh | **miễn trừ** (constitution III, v4.1.0): không cài agent, không mở 1514 từ WAN/Internal; bằng chứng attacker = output có mốc UTC + pcap trong `evidence/` |

### kali01 — trong guest (2026-11-25, người dựng làm tay trên console)

| Mục | Giá trị / ghi chú |
|---|---|
| NetworkManager | `eth0` (MAC `00:50:56:0a:05:02`) → profile **`lab-vmnet2`**: `10.10.10.66/24`, gw `10.10.10.254`, manual; `eth1` (MAC `00:50:56:0a:05:08`) → profile **`lab-nat-noaddr`**: `ipv4.method disabled`, `ipv6.method disabled` (UP không địa chỉ → đọc được `carrier`). **2026-11-30**: thêm `eth2` (MAC `00:50:56:0a:05:04`, VMnet4) → profile **`lab-vmnet4`** `10.10.30.66/24` gw `10.10.30.254` metric 200, autoconnect=no (chỉ profile ad); `ip_forward=0` persistent |
| Profile mặc định | "Wired connection 1/2" (DHCP tự sinh) **đã xoá** — nếu NM tự tạo lại sau khi đổi MAC/NIC thì xoá tiếp, nếu không eth1 sẽ xin DHCP khi NAT được cắm |
| SSH | `systemctl enable --now ssh`; hiện còn đăng nhập mật khẩu (chuyển sang khoá khi host SSH tới được — sau T027) |
| Kernel | 6.11.2-amd64 |
| ICMP | ping `10.10.10.254` (fw01 WAN) **timeout là bình thường**: OPNsense chặn ICMP vào WAN. Kiểm L2 bằng ARP (`ip neigh` → `00:50:56:0a:01:02` REACHABLE) |
| SSH từ host | **chưa được**: host không có adapter VMnet2 và chưa có route `10.10.10.0/24 via 10.10.40.254`; cần rule fw01 `HOST_MGMT → 10.10.10.66:22` — ghi ở T027 (2)/(3), **không** đổi host/fw01 lúc này |
| lab-netcheck khi chưa SSH | `nat-state-readable:kali01/ethernet1` sẽ **FAIL (an toàn)** nếu kali01 chạy. Thay thế tạm: `.vmx` `ethernet1.startConnected=FALSE` + `vmrun list`. **Giới hạn**: chỉ thấy cấu hình tĩnh — không phát hiện NIC NAT được cắm lúc chạy từ GUI. `vmrun -gu/-gp` (guest ops, cần open-vm-tools) đọc được `/sys/class/net/eth1/carrier` nhưng phải đưa mật khẩu guest lên dòng lệnh → không dùng trong script |

## 4. dc01 (T024, 2026-11-25) — ghi chú khi dựng

Runbook: `docs/phu-luc/runbook-chi-tiet.md`. Ảnh chụp `docs/phu-luc/snapshot-he-thong.md`.

| Mục | Giá trị / ghi chú |
|---|---|
| OS | Windows Server 2022 Standard Evaluation (Desktop Experience), build 20348.587, ISO `SERVER_EVAL_x64FRE_en-us.iso` |
| Wizard VMware | Custom, *install OS later* (không Easy Install), guestOS `windows2019srvnext-64` (= Server 2022), UEFI; Secure Boot **không** được tick trong wizard → Claude bật bằng `.vmx` (`uefi.secureBoot.enabled`) trước khi cài. Wizard bỏ luôn USB controller → chuột/bàn phím PS/2, không ảnh hưởng |
| GUI giữ khoá `.vmx.lck` | sửa `.vmx` khi `vmware.exe` còn giữ khoá vẫn được giữ lại (đã kiểm lại sau cài); vẫn phải đóng/mở lại tab để GUI nạp |
| Đồng hồ | **không** `rtc.diffFromUTC` (Windows coi RTC là giờ địa phương); múi giờ Windows **phải = host** (`SE Asia Standard Time`) — mặc định en-us là Pacific → UTC lệch 15 h. `w32time` Stop + Disabled (không có NTP; tránh tự chỉnh sai) — bật lại và trỏ fw01 ở T037 |
| **Bài học: Evaluation chỉ có 10 ngày grace** | ISO Evaluation **không** có ngay 180 ngày: chưa kích hoạt online thì chỉ ~10 ngày, hết hạn → tắt máy mỗi giờ. Cách đã làm (ngoại lệ **một lần** với nguyên tắc "chỉ wazuh01 nằm trên NAT"): thêm **tạm** NIC NAT (VMnet8) → `slmgr /ato` → *Licensed*, còn 259199 phút (180 ngày từ 2026-11-25 → **~2027-05-24**), rearm count 6 → **gỡ NIC**. GUI để lại 6 dòng `ethernet1.*` không có `.present` (vô hại) → đã xoá trước snapshot. Bằng chứng `slmgr-activated.png` |
| Gia hạn | trước 2027-05-24: `slmgr /rearm` (cần reboot; còn 6 lần) hoặc lặp lại kích hoạt qua NAT tạm — task T107. Khi dựng lại dc01 từ ISO: kích hoạt **ngay sau khi cài** (cửa sổ NAT tạm, gỡ NIC xong mới snapshot) |
| VMware Tools / vmrun | `vmrun checkToolsState` báo `installed` (không phải `running`) và `getGuestIPAddress` báo "Tools not running" dù Tools chạy (`guestinfo.ip` = `10.10.30.10`, heartbeat trong `vmware.log`); guest ops có mật khẩu (`CopyFileFromHostToGuest`, `runProgramInGuest`) **vẫn chạy** — đừng dựa vào `checkToolsState` để chờ Tools |
| `runProgramInGuest` + PowerShell | PS 5.1 trên host không escape `"` khi truyền đối số cho exe native, và xuống dòng trong `-Command` tách lệnh → dùng **`-EncodedCommand`** (base64 UTF-16LE) cho lệnh chạy trong guest (`scripts/host/dc01-t024-d1.ps1`) |
| RDP | bật (NLA), tường lửa nhóm *Remote Desktop*; chưa kiểm từ host — chờ route `10.10.30.0/24` + rule fw01 (T027/T028) |


---

<!-- Nguồn gốc: docs/phu-luc/phien-ban-va-tien-do.md -->

# Thiết kế ban đầu so với thực tế triển khai

Tài liệu ngắn để giải thích trong báo cáo đồ án vì sao hệ thống chạy thật khác bản thiết kế trong
`specs/001-soc-infra-lab/`. Bản thiết kế **giữ nguyên**; từng chỗ khác được đánh dấu **Thay đổi (2026-11-2x)** hoặc
**DEFERRED** ngay trong spec/plan/research/data-model/quickstart/contracts/tasks. Nhật ký từng dòng: [decisions.md](decisions.md).

| # | Thiết kế ban đầu | Thực tế (2026-11-27) | Lý do |
|---|---|---|---|
| 1 | 8 kịch bản S1–S8; mỗi task có bằng chứng/nghiệm thu chính thức (`evidence/<id>/<ts>/`, constitution IV) | **7 kịch bản** S1, S2, S4, S5, S6, S7, S8 (**bỏ S3** command injection). Mỗi task chỉ smoke test (S1–S8 đạt 3/3), log gốc ở `evidence/raw/`. Task không còn đạt ghi DEFERRED kèm tên task | Thời hạn đồ án; mục tiêu chính là kịch bản chạy được và alert tới nhóm SOAR |
| 2 | WAF = Nginx + libmodsecurity3 + ModSecurity-nginx + CRS 4.x; chuyển block/detect; fail-closed | **Nginx :80 → Apache `127.0.0.1:8080` + mod_security2 + OWASP CRS 3.3.2 + DVWA**; CRS mặc định, không tinh chỉnh, không chuyển chế độ, không kiểm fail-closed. Mỗi loại tấn công một rule: 100101/100110 (SQLi), 100103 (XSS), 100120 (brute force) | Ubuntu 22.04 không có gói ModSecurity cho Nginx; `libapache2-mod-security2` + `modsecurity-crs` có sẵn. ModSecurity nằm trong chính Apache phục vụ DVWA (chỉ nghe localhost) nên không có đường vòng qua WAF |
| 3 | AD: ≥ 5 user, khoá tài khoản, audit rộng + Sysmon; S7 SMB + Kerberos; rule 100301–100306 | `corp.internal`, **3 user mẫu** (alice, bob, carol) + `it_admin`; audit 4625/4720/4728/4732; chỉ agent Wazuh (**bỏ Sysmon**); S7 chỉ brute force SMB (`netexec`); S8 `net rpc` thêm user vào Domain Admins; rule **100301, 100304, 100305** | Giảm thời gian dựng và RAM `dc01`; đủ minh hoạ brute force và leo thang đặc quyền |
| 4 | 100201 quét cổng ≥ 20 lần/30 s mọi nguồn; S6 100202/100203 | 100201 = ≥ 15 lần/60 s, **chỉ nguồn WAN-sim**; S6 dùng **100202–100206** (WAN→INT, WAN→SOC, DMZ→INT, DMZ→SOC, INT→SOC) | `dc01` sinh nhiều gói ra ngoài bị fw01 chặn → 100201 báo giả |
| 5 | Pull qua Wazuh API (`soar_ro`, RBAC — T081) + Indexer (`soar_reader`); header `X-Lab-*`; webhook level ≥ 8 | **Push là luồng chính**; pull Wazuh Indexer 9200, `wazuh-alerts-*`, **một** tài khoản dùng chung `soar` (role `soar_read`) để đối soát. Header **`X-SOC-Signature`** (`sha256=hex`, HMAC-SHA256 trên raw body), `X-SOC-Timestamp`, `X-SOC-Alert-Id`, `X-SOC-Rule-Id`; level ≥ 10; thử lại 3 lần khi lỗi mạng/5xx; bên nhận dedupe theo Alert-Id; URL = `SOAR_WEBHOOK_URL`: **HTTPS cổng 443, path `/api/webhook/wazuh`** (2026-11-28; trước: HTTP, cổng tạm 8443, path `/wazuh`), kiểm chứng chỉ bằng CA riêng `SOAR_WEBHOOK_CA`; egress `wazuh01` ra tailscale0 chỉ tcp 443 tới `100.64.0.0/10` / `fd7a:115c:a1e0::/48` | Alert chỉ nằm ở Indexer (API không trả alert); một tài khoản đơn giản hơn cho nhóm SOAR; role `readall` là reserved nên tạo role riêng |
| 6 | ACL tailnet trong repo, áp bằng `tailscale-policy-apply.ps1` (T078) + `tests` + drift check (T079) | **T078 DEFERRED**: ACL quản lý tay trong admin console; thiết bị nhóm SOAR (`soar-virtual-machine`) vào tailnet bằng auth key gắn `tag:soar`. T006 (kiểm ACL thực tế) chưa chạy | Ít thời gian; ACL chỉ có 2 rule accept, sửa tay đủ dùng |
| 7 | NIC NAT `wazuh01` `startConnected = FALSE`, `lab-up.ps1` nối khi bật profile và kiểm trước | **`startConnected = TRUE`** — tự nối khi bật máy (ngoại lệ có chủ đích cho chế độ ổn định, 2026-11-27). Bù: ufw chặn chiều ra (chỉ `tailscaled`, theo cgroup), `ip_forward=0`, netfilter-mode off; kiểm bằng `egress-check.sh` (PASS) | Nhóm SOAR cần `wazuh01` online liên tục; `lab-up.ps1` chưa kiểm chứng với VM thật (T044 DEFERRED) |
| 8 | Wazuh 4.x pin; sudo qua `sudo -n` NOPASSWD cho script | **Wazuh 4.14.11** all-in-one, heap Indexer 1g, mật khẩu trong `.env`, ISM 30 ngày, `apt-mark hold`. Sudo trên VM dùng `sudo -S` đọc mật khẩu từ `.env`; `wazuh01` chỉ NOPASSWD cho `egress-check.sh` và `harden-egress.sh --status` (+ `render-netplan.sh --check/--apply`) | Chạy không người qua SSH mà không mở rộng NOPASSWD |
| 9 | Snapshot `10-provisioned`, `20-baseline` + `lab-snapshot.ps1` | **`20-demo-ready`** cho cả 5 VM (tắt, không RAM); wazuh01 giữ `05-egress-hardened`, đã xoá `03-tailscale-joined`. Không có `20-baseline` | Đủ để quay về trạng thái demo; script khôi phục DEFERRED (T095) |
| 10 | Host 16 GB, ngân sách VM ≤ 12 GB, 3 profile qua `lab-up.ps1` | RAM khả dụng **13,7 GB**: profile `web` = fw01+wazuh01+web01+kali01, `ad` = fw01+wazuh01+dc01+kali01 (tắt web01); không chạy 5 VM cùng lúc; bật/tắt bằng `vmrun` tay. Nhóm SOAR chạy trên máy riêng | Đo thực tế (host còn ~150 MB trống ở profile `web`) |
| 11 | Đồng bộ giờ mọi VM (FR-017), gia hạn eval khi cần | **Còn mở**: dc01 Evaluation phải gia hạn **trước 2027-05-24** (T107); đồng hồ VM có thể lệch, đo được dc01 ~+5 s (T108 DEFERRED); T006 chưa chạy | Ngoài phạm vi chế độ nhanh |

## Lệch còn lại giữa quyết định và cấu hình đang chạy

- **Khoảng chờ thử lại webhook**: quyết định ghi 1/5/15 s; `configs/wazuh/integrations/custom-socwebhook.py` đang chạy
  trên `wazuh01` chờ **2/4/8 s** (cũng 3 lần thử lại sau lần gửi đầu). Bên nhận không phụ thuộc khoảng chờ. Sửa code thì
  phải đồng bộ lại `wazuh01` (`sync-to-wazuh01.ps1`), chưa làm vì yêu cầu không đổi VM đang chạy.
- ~~Webhook đang trỏ mock~~ — **đã chuyển sang SOAR thật 2026-11-28** (`https://<SOAR_TAILNET_IP>/api/webhook/wazuh`, CA riêng,
  script kiểm TLS đã cài trên `wazuh01`). Service `soc-webhook-mock` vẫn chạy trên 127.0.0.1:8443 nhưng không còn được dùng.
- ~~**SOAR trả 500 ở lần gửi đầu** của mọi alert (retry 2 s → 200): giao được nhưng tốn gấp đôi, hàng đợi integratord dồn
  (100201 của S5 tới SOAR trễ ~5 phút). Lỗi phía SOAR — chưa sửa.~~ **Hết 2026-11-28**: sau khi lab gửi thêm
  `X-SOC-Webhook-Key`, SOAR trả 202 ngay lần 1 — xem mục "Kết quả kênh SOAR".

## Kết quả kênh SOAR

Đo bằng `tests/host/soar-latency.sh` (độ trễ = lệnh tấn công trên kali01 → lab nhận 2xx, giây log ±1 s); mỗi lần S5 chỉ
bắn khi hàng đợi của S1 đã rỗng (0 alert chờ kết quả).
- **Trước** — 2026-11-27, SOAR trả 500 lần đầu ([`soar-500-first-attempt.txt`](../evidence/raw/soar-500-first-attempt.txt)).
- **Sau ①** — 2026-11-28 14:15Z, thêm header `X-SOC-Webhook-Key`, body còn là alert trần
  ([S1](../evidence/raw/soar-latency-s1-after-key-20261128.txt), [S5](../evidence/raw/soar-latency-s5-after-key-20261128.txt)).
- **Sau ②** — 2026-11-28 14:22Z, body bọc `{"source":"wazuh","source_mode":"live","alert":…}` (bản đang chạy)
  ([S1](../evidence/raw/soar-latency-s1-live-20261128.txt), [S5](../evidence/raw/soar-latency-s5-live-20261128.txt)).

| Kịch bản | Alert ≥ 10 | 2xx ngay lần 1: trước / ① / ② | Trễ min / trung vị / max — trước | ① key | ② key + `live` |
|----------|------------|-------------------------------|----------------------------------|-------|----------------|
| S1       | 89         | 0 % (500 × 89) / **100 %** (202 × 89) / **100 %** (202 × 89) | 6 s / 147 s / 288 s | 2 s / 19 s / 36 s | **4 s / 32 s / 52 s** |
| S5       | 1 (100201) | 0 % / **100 %** / **100 %**   | 327 s                            | 29 s  | **29 s**       |

- Thời lượng mỗi lần gửi (S1, 89 lần): ① min 53 / trung vị 152 / max 332 ms; ② min 62 / trung vị **223** / max 1850 ms.
  Không lần nào phải thử lại ở ① và ②.
- S1 trung vị **147 s → 32 s** (②): hết 500 + chờ 2 s nên integratord (gửi tuần tự) xả 89 alert trong ~50 s thay vì ~4,8 phút.
  ② chậm hơn ① (19 s → 32 s) vì SOAR trả chậm hơn mỗi lần (trung vị 152 → 223 ms, có lần 1,85 s) — phía SOAR, có thể do
  xử lý alert `live`; phía lab không đổi gì ngoài body.
- S5: alert 100201 sinh ở giây ~28 của kịch bản, gửi ~1 s sau → 29 s gần như là thời lượng kịch bản (trước: 327 s, xếp sau backlog).
- 202 chỉ cho biết SOAR đã nhận; việc SOAR lưu đúng `source_mode="live"` cần nhóm SOAR xác nhận theo `X-SOC-Alert-Id`.
- Mỗi kịch bản đo một lần (không phải 3/3); S2 không đo lại.

## Thứ đã giữ đúng thiết kế

4 vùng mạng + OPNsense default deny (P01–P15); Tailscale chỉ trong `wazuh01` (`tag:wazuh`, không route, không exit node,
không Tailscale SSH); egress `wazuh01` chỉ `tailscaled` (SP1/SP2, egress-check C01–C21); không VM nào bridged; bí mật
chỉ ở `.env`; chứng chỉ có SAN tailnet + `root-ca.pem` cho nhóm SOAR.
