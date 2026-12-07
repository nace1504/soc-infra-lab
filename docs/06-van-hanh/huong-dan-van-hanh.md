# Hướng dẫn Vận hành Hệ thống

> Tài liệu này gộp nội dung từ 11 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Operations Runbook — soc-infra-lab
2026-12-06 · Phiên bản 1.0 — phụ lục đồ án tốt nghiệp

> Tài liệu vận hành thực tế, trích trực tiếp từ script và runbook trong repo. Mỗi lệnh/tham số
> dưới đây lấy nguyên văn tên tham số từ `scripts/host/*.ps1`, `scripts/wazuh01/configure.sh`,
> `tests/wazuh01/t034-run.sh`, `docs/01-ky-thuat/runbooks/*.md`, `docs/phu-luc/nhat-ky-quyet-dinh.md`, `.gitignore`.
> Chỗ nào không có trong script/runbook repo đều được đánh dấu rõ nguồn hoặc `TODO`.

---

## Mục lục

1. [Khởi động / tắt lab theo profile](#1-khởi-động--tắt-lab-theo-profile)
2. [Sửa & triển khai rule Wazuh (quy trình chính)](#2-sửa--triển-khai-rule-wazuh-quy-trình-chính)
3. [Xử lý sự cố đã biết (R-AR3, R-OPS1)](#3-xử-lý-sự-cố-đã-biết)
4. [Checklist trước khi tắt lab](#4-checklist-trước-khi-tắt-lab)

---

## 1. Khởi động / tắt lab theo profile

Script: `scripts/host/lab-up.ps1` (constitution v4.0.0). Chạy từ host (PowerShell 5.1), đường dẫn
tương đối gốc repo.

### 1.1. Tham số thật (từ `param()` + docstring của `lab-up.ps1`)

| Tham số | Kiểu | Ý nghĩa (nguyên văn docstring) |
|---|---|---|
| `-ProfileName` | **bắt buộc**, `ValidateSet('web','ad','integration')` | profile cần bật |
| `-Stop` | switch | tắt các VM của profile (soft), **không** đổi trạng thái NIC trong `.vmx` |
| `-DryRun` | switch | chỉ in kế hoạch và kiểm tra RAM, không khởi động gì |

### 1.2. Khởi động

```powershell
.\scripts\host\lab-up.ps1 -ProfileName web
.\scripts\host\lab-up.ps1 -ProfileName ad -DryRun
```

Thứ tự script làm (docstring + thân script):

1. Từ chối nếu đang có cửa sổ provisioning mở (phải `lab-provision.ps1 -Close` trước).
2. Kiểm tổng RAM (`memsize` trong `.vmx`) của profile **≤ 12288 MB** (FR-029). Vượt → `throw`.
3. Kiểm `kali01` dual-homed: `ethernet0=VMnet2`, `ethernet2=VMnet4` (không đổi VMnet theo profile nữa — 2026-11-30).
4. Khởi động VM theo thứ tự **`fw01` → `wazuh01` → các VM còn lại** (`vmrun start … nogui`).
5. Nối NIC kênh tích hợp của `wazuh01` (`vmrun connectNamedDevice … ethernet1`).
6. Chờ SSH `wazuh01` sẵn sàng (≤ 300 s) rồi chạy `egress-check.sh --require-online 120` qua SSH; FAIL → **ngắt kênh** và `throw`.
   - 6b. Chờ SSH các VM còn lại của profile có đích SSH trong `.env` (≤ 300 s mỗi VM, `Wait-LabSsh`).
7. `tests\host\lab-netcheck.ps1 -Mode Run`; FAIL → **ngắt kênh** và `throw`.
8. `kali01` card Internal (`eth2`/`lab-vmnet4`): profile `ad` → `nmcli … up`; profile khác → `down`.
9. **Tự chỉnh giờ `fw01`** (từ 2026-12-05): đọc `date -u +%s` của fw01, so epoch host; lệch < 5 s → bỏ qua, ngược lại `date -u -f %s <epoch>`. Lỗi bước này **không** ngắt kênh, **không** làm lab-up thất bại — chỉ cảnh báo. (Chi tiết sự cố gốc: §3.2.)

Thành phần VM mỗi profile (danh sách VM từ `Get-LabProfileVms` trong `scripts/host/LabCommon.psm1`; cột RAM từ
`docs/06-van-hanh/huong-dan-van-hanh.md`, `docs/phu-luc/runbook-chi-tiet.md`):

| Profile | VM | RAM (theo T024) |
|---|---|---|
| `web` | `fw01`, `wazuh01`, `web01`, `kali01` | — |
| `ad` | `fw01`, `wazuh01`, `dc01`, `kali01` | 2 + 4 + 3 + 2 = 11 GB |
| `integration` | `fw01`, `wazuh01`, `web01`, `kali01` | — (cùng bộ VM với profile `web`; `LabCommon.psm1` không ghi RAM) |

> Host có 13,7 GB RAM → **chỉ chạy MỘT profile một lúc** (`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-26; `morning.md`).

### 1.3. Tắt lab

```powershell
.\scripts\host\lab-up.ps1 -ProfileName web -Stop
```

`-Stop` đảo thứ tự khởi động rồi chạy `vmrun stop <vmx> soft` cho từng VM (soft-stop). Lưu ý vận hành:

- **`wazuh01`**: `vmrun stop … soft` chỉ gửi ACPI → guest `halt` **nhưng không cắt nguồn**. Tắt sạch bằng
  `sudo systemctl poweroff` trong guest (`morning.md` dòng cuối — "Tắt wazuh01 bằng `sudo systemctl poweroff`").
- **`fw01` không soft-stop được → phải hard power-off.**
  > Nguồn: báo cáo vận hành của chủ dự án (đề bài, sự cố gặp hôm nay 2026-12-06). **Chưa** được ghi
  > trong script/runbook nào thuộc danh sách nguồn được phép, nên chép lại ở đây để lưu bài học; cách
  > hard power-off cụ thể (console OPNsense option 6, hay `vmrun stop <vmx> hard`) — TODO: cần xác minh thêm.
- Sự cố liên quan đã ghi trong repo: khi **host vào sleep**, VMware **tắt cứng** mọi VM (`cleanShutdown=FALSE`),
  kéo theo lệch giờ `fw01` (`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-02). Xử lý giờ: §3.2.

---

## 2. Sửa & triển khai rule Wazuh (quy trình chính)

Đây là quy trình chạy nhiều nhất và có **cạm bẫy thật** phải nhớ. Tóm tắt một vòng:
sửa XML trên host → deploy bằng `-RunRoot t034-run.sh` → test hồi quy trên VM → gitignore evidence → commit.

### 2.1. (a) Sửa rule trên host

Sửa file trong `configs/wazuh/rules/*.xml` (và `configs/wazuh/decoders/*.xml` nếu cần). `configure.sh`
chỉ cài file khớp pattern `"$CW/$d"/*.xml` với `d ∈ {rules, decoders}` vào
`/var/ossec/etc/rules/` và `/var/ossec/etc/decoders/` (chown `wazuh:wazuh`, chmod 660).

Lưu ý ngữ nghĩa rule đã ghi trong repo (`morning.md`): `<srcip>!x</srcip>` **không** phải phủ định.

### 2.2. (b) ⚠️ CẠM BẪY LỚN NHẤT — `-Verify` KHÔNG phải là deploy

Script `scripts/host/sync-to-wazuh01.ps1` có nhiều chế độ (từ `param()`:
`-Apply`, `-Verify`, `-RunRoot <x>-run.sh>`, `-Nat`, `-SudoFromEnv`). Chỉ được chọn **một** trong
`-Apply / -Verify / -RunRoot` (script `throw` nếu chọn > 1).

**`-Verify` làm gì (docstring dòng 7–8):** "đồng bộ (KHÔNG apply) + egress-check (sudo -n, NOPASSWD) +
kiểm từ host — dùng sau khi chỉ sửa script kiểm/tài liệu, cấu hình firewall/sshd đang chạy giữ nguyên".

Trong thân script, `-Verify` chỉ chạy `t017-verify.sh verify` qua SSH. Hệ quả **thật**:

- ❌ **KHÔNG** chạy `t034-run.sh` → **KHÔNG** chạy `configure.sh`.
- ❌ **KHÔNG** chép rule vào `/var/ossec/etc/rules/` (việc chép nằm trong `configure.sh`).
- ❌ **KHÔNG** chạy `wazuh-analysisd -t` theo nghĩa deploy, **KHÔNG** `systemctl restart wazuh-manager`.

→ **Chạy mỗi `-Verify` sau khi sửa rule là KHÔNG thực sự triển khai rule.** Manager vẫn chạy rule cũ.

**Deploy thật (đúng lệnh trong `morning.md`):**

```powershell
.\scripts\host\sync-to-wazuh01.ps1 -RunRoot t034-run.sh -SudoFromEnv WAZUH01_SUDO_PASSWORD
```

- `-RunRoot` phải khớp regex `^[a-z0-9-]+-run\.sh$` (ví dụ `t034-run.sh`). File nằm ở
  **`tests/wazuh01/t034-run.sh`** (KHÔNG phải `scripts/wazuh01/`).
- `-SudoFromEnv WAZUH01_SUDO_PASSWORD`: chạy **không người** — mật khẩu sudo lấy từ `.env`, đẩy qua STDIN
  (`sudo -S`), không nằm trong tham số/log; dùng keepalive SSH phát hiện mất kết nối. Thiếu biến trong `.env` → `throw`.
- Script tự **ngắt NIC NAT (`ethernet1`) suốt quá trình** rồi **trả về trạng thái cũ** khi xong
  (`morning.md`; `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-28). Không còn cần nối NAT thủ công.
- `-Nat` chỉ dùng kèm `-RunRoot` (nối `ethernet1` trước khi chạy); thường **không cần** cho deploy rule.
- Bằng chứng ghi vào `evidence/T034/<yyyyMMdd-HHmm>/` (UTC); log host: `host-run.txt`, `configure.txt`, `bootstrap.txt`.

**Chuỗi deploy bên trong `t034-run.sh` (chạy bằng root trên wazuh01):**

1. `timeout 120 bash … bootstrap-opt.sh` (đưa configs mới vào `/opt/soc-lab`); FAIL → "BOOTSTRAP FAIL", `exit 1`.
2. `rm -f …/.env.wazuh01` (xoá file có mật khẩu khỏi staging).
3. `timeout 300 bash /opt/soc-lab/scripts/wazuh01/configure.sh` → `tee configure.txt`; trả `rc=${PIPESTATUS[0]}`.

**Cổng kiểm cú pháp nằm trong `configure.sh`** (đây là bước validate thật, chạy **trước khi restart**):

```bash
cp -a "$O" "$O.bak-$(date -u +%Y%m%d%H%M%S)"        # backup ossec.conf trước mọi thay đổi
...
/var/ossec/bin/wazuh-analysisd -t ... || { log "LỖI cú pháp rule/decoder ..."; ... exit 1; }
systemctl restart wazuh-manager
```

→ Nếu rule sai cú pháp, `wazuh-analysisd -t` trả ≠ 0 → `configure.sh` `exit 1` **TRƯỚC** `systemctl restart`
→ **manager vẫn chạy cấu hình cũ** (deploy fail an toàn). Ví dụ thật: lần chạy
`evidence/T034/20261206-0712/` trong `.gitignore` được chú là "**thử fix dedup S6 rule 100202-100206 — FAIL cú pháp**".

> Ghi chú trung thực: trong các file nguồn được phép **không** có công cụ host chạy `wazuh-analysisd -t`
> tách rời (lint trước khi sync). Việc kiểm `-t` chỉ diễn ra bên trong `configure.sh` khi deploy qua
> `-RunRoot t034-run.sh`; vì nó chặn `systemctl restart` nên vẫn an toàn, nhưng rule đã kịp ghi đè file
> trong `/var/ossec/etc/rules/` (`configure.sh` chép rule TRƯỚC khi gọi `-t`).

### 2.3. (c) Test hồi quy thật trên VM — trước khi commit

Chạy kịch bản tấn công từ `kali01` rồi đối chiếu alert (Git Bash, `morning.md` mục 3):

```bash
# Chạy một kịch bản (ví dụ S1)
ssh -i ~/.ssh/soc-lab_ed25519 kali@10.10.10.66 "bash scenarios.sh s1"

# Đối chiếu kết quả trên wazuh01:
# - webhook mock (chỉ khi SOAR_WEBHOOK_MOCK=1):
ssh -i ~/.ssh/soc-lab_ed25519 nguyen@10.10.40.10 "tail -3 /var/log/soc-webhook-mock/alerts.jsonl"
# - webhook thật (2026-11-28):
#   sudo grep custom-socwebhook /var/ossec/logs/integrations.log | tail
```

Đối chiếu `alerts.json` của manager: `/var/ossec/logs/alerts/<YYYY>/<Mon>/ossec-alerts-<DD>.json`
(dạng đường dẫn thật dùng trong `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-04, ví dụ `alerts/2026/Dec/ossec-alerts-03.json`).

Kịch bản/profile liên quan (`morning.md`, `docs/phu-luc/nhat-ky-quyet-dinh.md`):
- `web`: S1 (100101/100110), S2 (100103), S4 (100120), S5 (100201), S6 (100202–100206).
- `ad`: S7 (100301), S8 (100304/100305) — cần tắt `web01`, bật `dc01`, `lab-up.ps1 -ProfileName ad`;
  S8 cần `S8_USER=it_admin S8_PASS=<DC01_S8_PASSWORD>`.

**Phải chạy đủ case dương lẫn case âm.** Lịch sử deploy dedup S6 hôm nay (nguyên văn chú thích `.gitignore`)
là minh hoạ chuẩn cho vòng hồi quy nhiều lần:

| Lần chạy (evidence/T034/) | Kết quả |
|---|---|
| `20261206-0616/` | fix `same_field` rule 100301 (S7) |
| `20261206-0712/` | thử fix dedup S6 100202-100206 — **FAIL cú pháp** |
| `20261206-0740/` | deploy C2 dedup S6 — **deploy PASS nhưng case b FAIL ngữ nghĩa** |
| `20261206-0803/` | deploy bản 3 dedup S6 — **PASS cả 4 case** |

→ Chỉ commit sau khi đủ case (ở trên: 4 case) PASS trên VM, không chỉ dựa vào `rc=0` của deploy.

### 2.4. (d) Gitignore `evidence/T034/<timestamp>/` TRƯỚC khi `git add`

`configure.txt` của mỗi lần deploy **có IP tailnet thật của SOAR** (vì `SOAR_WEBHOOK_URL` được log dạng
`${URL%%\?*}`), nên **từng thư mục run phải được thêm vào `.gitignore` trước khi `git add`**. Đây là
convention thật trong repo — `.gitignore` liệt kê **cụ thể từng timestamp** (không dùng wildcard
`evidence/T034/**`), ví dụ các dòng hiện có:

```gitignore
# Lần chạy T034 2026-12-06 (fix same_field rule 100301): log configure có IP tailnet thật của SOAR — không commit
evidence/T034/20261206-0616/
# Lần chạy T034 2026-12-06 (thử fix dedup S6 rule 100202-100206 — FAIL cú pháp): log configure có IP tailnet thật của SOAR — không commit
evidence/T034/20261206-0712/
evidence/T034/20261206-0740/
evidence/T034/20261206-0803/
```

Quy ước: mỗi lần deploy thêm MỘT dòng `evidence/T034/<yyyyMMdd-HHmm>/` kèm comment mô tả, **trước** khi
`git add`. Ngoài ra `.gitignore` đã chặn sẵn `evidence/**/raw-secrets/` và toàn bộ `.env`, `*.pem`, `*_ed25519*`…
Kiểm trước khi add: `git status --short` không được thấy thư mục run mới; có thể xác nhận bằng
`git check-ignore -v evidence/T034/<ts>/` (cách kiểm tương tự T004 dùng cho `.env`).

### 2.5. (e) Rollback khi deploy fail

Mục tiêu (đề bài): khôi phục file on-disk trên `wazuh01` về **bản HEAD đã commit**, rồi xác nhận lại
`wazuh-analysisd -t` rc=0 **và** manager `active` **TRƯỚC KHI rời lab**.

Các cơ chế thật sẵn có:

- **Nếu `-t` đã chặn restart** (FAIL cú pháp, như `20261206-0712/`): manager vẫn chạy cấu hình cũ, nhưng
  file rule trong `/var/ossec/etc/rules/` đã bị ghi đè bản lỗi. Trên **host**, trả rule về HEAD rồi deploy lại:
  ```bash
  git checkout -- configs/wazuh/rules/<file>.xml     # về bản HEAD committed
  ```
  ```powershell
  .\scripts\host\sync-to-wazuh01.ps1 -RunRoot t034-run.sh -SudoFromEnv WAZUH01_SUDO_PASSWORD
  ```
  `configure.sh` idempotent: chỉ chép lại khi `cmp` khác, `-t` sẽ rc=0, rồi `systemctl restart wazuh-manager`.
- **`ossec.conf`**: mỗi lần chạy `configure.sh` tự tạo `"$O.bak-<timestamp>"` (dòng 18). Có thể phục hồi
  từ bản `.bak` nếu phần `<integration>`/`<active-response>` bị hỏng.
- **Ví dụ rollback thật đã làm** (`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-04): "wazuh01 trả về `syslog` từ
  `ossec.conf.bak-manual-1796322368` …, `wazuh-analysisd -t` OK, restart 18:36:21Z, không ERROR/CRITICAL."

**Xác nhận cuối cùng (trên wazuh01) trước khi rời lab:**

```bash
sudo /var/ossec/bin/wazuh-analysisd -t ; echo rc=$?     # kỳ vọng rc=0
systemctl is-active wazuh-manager                        # kỳ vọng active
grep -iE 'error|critical' /var/ossec/logs/ossec.log | tail -5   # kỳ vọng rỗng
```

(`configure.sh` cũng in sẵn `wazuh-manager $(systemctl is-active wazuh-manager)` và 5 dòng
`error|critical` cuối của `ossec.log` ở cuối mỗi lần chạy.)

---

## 3. Xử lý sự cố đã biết

> Mã **R-AR3** và **R-OPS1** là nhãn do đề bài đặt cho tiện tham chiếu; `docs/phu-luc/nhat-ky-quyet-dinh.md` ghi hai sự cố
> này theo **ngày** (2026-12-04 và 2026-12-02), không dùng hai mã này. Nội dung dưới đây lấy nguyên văn
> quy trình thật từ `docs/phu-luc/nhat-ky-quyet-dinh.md` và `docs/06-van-hanh/huong-dan-van-hanh.md`.

### 3.1. R-AR3 — Nghẽn hàng đợi `integratord` (nguồn: `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-04)

**Hiện tượng đo được:** mỗi alert gửi webhook mất ~12,5 s — lần 1 **luôn** `TimeoutError` ~10 s, chờ 2 s,
lần 2 `HTTP 200` (50–800 ms); `integratord` gửi **tuần tự**. Đợt bùng nổ **616 alert** khớp bộ lọc
(level ≥ 10) trong 17:00–17:30Z (chủ yếu S2 100103/100110) → hàng đợi dồn ~2 giờ.

**Hệ quả nguy hiểm:** **restart `wazuh-manager` khi hàng đợi `integratord` còn tồn đọng làm MẤT alert chưa
gửi webhook** — mọi loại alert, không riêng 651/652. Ngày 03/12 bốn alert AR (651/652 của diễn tập) bị kẹt
sau hàng trăm alert và mất hẳn khi manager bị restart liên tục (18:18, 18:21, 18:22, 18:25, 18:26, 18:36Z).

**Quy trình kiểm TRƯỚC khi restart `wazuh-manager`** (vì bất kỳ lý do gì, kể cả áp config mới):

```bash
tail /var/ossec/logs/integrations.log
```

- Nếu alert đang gửi có `alert.id` (epoch giây) **cũ hơn nhiều** so với giờ hiện tại → hàng đợi còn tồn đọng.
- → **Đợi xử lý xong** rồi mới restart, hoặc chấp nhận rủi ro mất alert đã biết.
- Khi hàng đợi trống, 651/652 gửi được bình thường (29/11, 30/11 chiều, 02/12: HTTP 202).

> Liên hệ với §2.2: vì deploy rule (`t034-run.sh` → `configure.sh`) **luôn kết thúc bằng
> `systemctl restart wazuh-manager`**, nên trước khi deploy cũng phải `tail integrations.log` theo quy
> trình này để tránh mất alert đang trong hàng đợi.

### 3.2. R-OPS1 — Lệch giờ `fw01` (nguồn: `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-02, `morning.md`, `T027-fw01.md` R-22)

**Nguyên nhân gốc:** OPNsense ở zone WAN-sim cô lập **không có Internet** → NTP chỉ có nguồn local
(`127.127.1.0`, `.LOCL.`) → **không tự sửa** clock drift sau khi host sleep / VM bị hard-stop. Sự cố
2026-12-02: host sleep 11:26Z → VMware tắt cứng 4 VM → đồng hồ `fw01` **chậm 74 057 s (−20,57 h)**;
syslog `filterlog` lệch khỏi `alert.timestamp` cho tới khi chỉnh giờ.

**Cách xử lý thật (`morning.md` "Sau khi host ngủ"; `decisions.md` 2026-12-02):** host lấy giờ thật
(lệch ≤ 1 s so với header `Date` của Cloudflare/Google) rồi set `fw01` bằng epoch host, canh đầu giây,
qua SSH (Git Bash):

```bash
# đo lệch
ssh -i ~/.ssh/soc-lab_ed25519 root@10.10.40.254 date -u      # so với giờ host
# chỉnh (nếu lệch): set fw01 bằng epoch UTC của host
ssh -i ~/.ssh/soc-lab_ed25519 root@10.10.40.254 "date -u -f %s $(date -u +%s)"
```

Sau chỉnh: `fw01 − host` trong khoảng (−0,7; −0,1) s; chính xác ~1 s. Bản evidence mẫu:
`evidence/P3-fw01/20261125-1458/timesync.txt`.

**Tự động hoá (từ 2026-12-05):** `lab-up.ps1` bước 9 **tự chỉnh giờ `fw01`** sau khi VM lên — đọc
`date -u +%s` của fw01, so epoch host; **lệch < 5 s thì bỏ qua**, ngược lại set bằng `date -u -f %s <epoch>`.
SSH fw01 = `SSH_TARGET_FW01` (root@…) + khoá `WAZUH_SSH_KEY`. Lỗi bước này **không** ngắt kênh và **không**
làm `lab-up` thất bại — chỉ cảnh báo. → Bước chỉnh tay ở trên chỉ còn cần khi chạy ssh tay (không qua lab-up).

> `wazuh01`/`web01`/`kali01` lấy giờ từ host khi boot nên đúng sẵn; chỉ `fw01` (và `dc01`, V-02 deferred,
> nhanh ~+5 s) cần để ý.

---

## 4. Checklist trước khi tắt lab

Theo đề bài + `morning.md` + `T004-tailnet.md` (cách kiểm `.env`):

1. **Git sạch & không lộ bí mật:**
   ```bash
   git status --short            # kỳ vọng rỗng (không có .env, không có evidence/T034/<ts>/ chưa ignore)
   git check-ignore -v .env      # phải in ra rule .gitignore (xác nhận .env bị bỏ qua)
   ```
   Mỗi thư mục `evidence/T034/<ts>/` mới phải đã có dòng trong `.gitignore` (§2.4).
2. **Evidence lưu đúng convention:** bằng chứng deploy nằm ở `evidence/T034/<yyyyMMdd-HHmm>/`
   (`host-run.txt`, `configure.txt`, `bootstrap.txt`); ảnh runbook theo
   `evidence/<Txxx>/<YYYYMMDD-HHMM>/<tên>.png` (T004/T022/T023/T024/T027). Không lưu file chứa auth key /
   API token / mật khẩu.
3. **Trạng thái Wazuh ổn (nếu vừa deploy):** `wazuh-analysisd -t` rc=0, `systemctl is-active wazuh-manager`
   = active, không ERROR/CRITICAL trong `ossec.log` (§2.5). Nếu vừa có đợt alert bùng nổ, kiểm
   `tail integrations.log` để chắc hàng đợi `integratord` không còn tồn trước khi tắt (§3.1).
4. **Tắt VM đúng cách:**
   - `wazuh01`: `sudo systemctl poweroff` trong guest (không chỉ `vmrun stop … soft`).
   - `fw01`: hard power-off *(nguồn: báo cáo vận hành — đề bài; xem §1.3)*.
   - Hoặc `lab-up.ps1 -ProfileName <p> -Stop` cho các VM soft-stop được.
   - Chụp snapshot sau cùng cho từng VM khi đã tắt, không RAM (`morning.md` mục 4).
5. **Không còn VM nào chạy:**
   ```bash
   vmrun list          # kỳ vọng: "Total running VMs: 0"
   ```

---

*Hết. Mọi lệnh/tham số trong tài liệu này trích từ: `scripts/host/lab-up.ps1`,
`scripts/host/sync-to-wazuh01.ps1`, `scripts/wazuh01/configure.sh`, `tests/wazuh01/t034-run.sh`,
`docs/06-van-hanh/huong-dan-van-hanh.md`, `docs/01-ky-thuat/runbooks/T004/T022/T023/T024/T027`, `docs/phu-luc/nhat-ky-quyet-dinh.md`, `.gitignore`.*


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Sáng nay — kết quả chạy qua đêm (2026-11-25 → 26, chế độ nhanh)

## Tóm tắt
**Mục tiêu đạt**: S1, S2, S4, S5, S6, S7, S8 mỗi kịch bản chạy 3 lần liên tiếp đều có alert Wazuh tới webhook (HMAC hợp lệ);
smoke cuối (profile web) S1/S2/S4/S5/S6 lại PASS. Pull API: user Indexer `soar` chỉ đọc.

| Hạng mục | Trạng thái |
|---|---|
| T018 snapshot wazuh01 `05-egress-hardened`, xoá 03 | XONG |
| T031–T034 Wazuh 4.14.11 (SAN tailnet, mật khẩu .env, ISM 30d, syslog fw01, Restart=always) | XONG |
| T038/T039/T063/T064 fw01 → Wazuh: S5 (100201), S6 (100202–100206) | XONG 3/3 |
| T046–T054 web01: Nginx :80 → Apache mod_security2 + CRS 3.3.2 + DVWA, agent; S1 (100101/100110), S2 (100103), S4 (100120) | XONG 3/3 |
| T084 webhook HMAC + retry; T085 mock (vì .env không có SOAR_WEBHOOK_URL thật) | XONG |
| T093 `docs/phu-luc/interface-tich-hop-soar.md` + `root-ca.pem`; user Indexer `soar` (đọc 200, ghi 403) | XONG |
| T070–T075 AD `corp.internal`: audit 4625/4720/4728/4732, agent dc01, users; S7 (100301), S8 (100304/100305) | XONG 3/3 |
| Smoke cuối | XONG (profile web 22:34Z; AD 3/3 lúc 22:24–22:33Z) |
| Bỏ qua (đúng phạm vi) | S3; mọi task DEFERRED trong tasks.md |

**VM đang bật**: fw01, wazuh01, web01, kali01 (profile `web`). dc01 tắt. RAM host rất thấp (~150 MB trống) — đóng bớt ứng dụng.
> **Thay đổi (2026-11-26)**: sau buổi sáng đã tắt lab và chụp `20-demo-ready` cho cả 5 VM. RAM khả dụng host 13,7 GB → chỉ một profile một lúc (`web` hoặc `ad`).

## Việc bạn làm sáng nay (theo thứ tự)
1. Khi nhóm SOAR có thiết bị `tag:soar` trên tailnet: điền `.env`
   `SOAR_WEBHOOK_URL=https://<SOAR_TAILNET_IP>/api/webhook/wazuh` (HTTPS, cổng 443 = `SOAR_WEBHOOK_PORT`),
   `SOAR_WEBHOOK_CA=configs/wazuh/soar-ca.pem` (CA của nhóm SOAR — kiểm SHA-256 trước khi dùng; `configure.sh` cài vào
   `/var/ossec/etc/soar-webhook-ca.pem`), `SOAR_WEBHOOK_MOCK=0`, rồi:
   > **Thay đổi (2026-11-28)**: bản cũ ghi `http://<IP tailnet SOAR>:<SOAR_WEBHOOK_PORT>/<path>`; nay chỉ `https://` (mock
   > `http://127.0.0.1` là ngoại lệ duy nhất). **Đã làm 2026-11-28**: webhook thật trỏ SOAR. Kiểm (không `-k`):
   > `sudo curl -m5 --cacert /var/ossec/etc/soar-webhook-ca.pem -X POST -d '{}' https://<SOAR_TAILNET_IP>/api/webhook/wazuh` → 400.
   ```powershell
   .\scripts\host\sync-to-wazuh01.ps1 -RunRoot t034-run.sh -SudoFromEnv WAZUH01_SUDO_PASSWORD
   ```
   ~~(NIC NAT của wazuh01 phải nối để webhook/pull qua tailnet chạy: `vmrun -T ws connectNamedDevice D:\VMs\soc-lab\wazuh01\wazuh01.vmx ethernet1`.)~~
   **Không còn cần nối NAT thủ công** (2026-11-28): NIC tự nối khi bật, và `sync-to-wazuh01.ps1` ngắt NIC trong lúc chạy rồi
   **trả về trạng thái cũ** khi xong (trước 2026-11-28 script để ngắt luôn).
   > **Thay đổi (2026-11-27)**: không cần bước này nữa — `wazuh01/ethernet1` **tự nối khi bật** (`startConnected = "TRUE"`, ngoại lệ có chủ đích cho chế độ ổn định); kiểm `ssh nguyen@10.10.40.10 'sudo -n /opt/soc-lab/tests/wazuh01/egress-check.sh'`. Chỉ ngắt tay khi mở cửa sổ provisioning VM khác (`vmrun -T ws disconnectNamedDevice <wazuh01.vmx> ethernet1`).
2. Giao cho nhóm SOAR qua kênh riêng: `SOAR_API_PASSWORD` (user `soar`), `SOAR_WEBHOOK_SECRET`, `WAZUH_TAILNET_FQDN`; tài liệu `docs/phu-luc/interface-tich-hop-soar.md`.
3. Chạy lại một kịch bản (ví dụ S1) — Git Bash:
   ```bash
   ssh -i ~/.ssh/soc-lab_ed25519 kali@10.10.10.66 "bash scenarios.sh s1"
   ssh -i ~/.ssh/soc-lab_ed25519 nguyen@10.10.40.10 "tail -3 /var/log/soc-webhook-mock/alerts.jsonl"   # chỉ khi SOAR_WEBHOOK_MOCK=1
   # webhook thật (2026-11-28): sudo grep custom-socwebhook /var/ossec/logs/integrations.log | tail
   ```
   Profile AD (S7/S8): tắt web01, bật dc01, chạy `lab-up.ps1 -ProfileName ad` (tự `nmcli connection up lab-vmnet4` trên kali).
   Không đổi `.vmx` kali01 (từ 2026-11-30 **dual-homed**: `eth0` VMnet2 `10.10.10.66` luôn bật; `eth2` VMnet4 `10.10.30.66`
   **chỉ bật ở profile ad**; `ip_forward=0`); SSH kali vẫn `kali@10.10.10.66`. Profile `web` → lab-up tắt `lab-vmnet4`.
   S8 cần `S8_USER=it_admin S8_PASS=<DC01_S8_PASSWORD>`.
4. Khi tắt lab: chụp snapshot sau cùng cho từng VM (đang tắt, không RAM).

## Ghi chú kỹ thuật
- Snapshot mới: web01 `pre-T046`, kali01 `pre-ad`, dc01 `pre-ad` (trước khi promote AD), wazuh01 `05-egress-hardened` (trước khi cài Wazuh).
- dc01 đồng hồ nhanh ~+5 s so với host (V-02 deferred); dc01 sinh nhiều gói ra ngoài bị chặn → đã giới hạn 100201 chỉ nguồn WAN.
- Không người: `tests/wazuh01/sudo-run.sh` (PowerShell 5.1 thêm BOM + CRLF khi pipe); web01 cửa sổ NAT phải giữ route SOC qua fw01.
- Rule Wazuh: `<srcip>!x</srcip>` không phải phủ định. Indexer: role `readall` reserved → role riêng `soar_read`.
- **Sau khi host ngủ** (2026-12-02): VMware tắt cứng mọi VM → bật lại bằng `lab-up.ps1`; kiểm giờ fw01 (NTP chỉ `.LOCL.`, không tự sửa): `ssh -i ~/.ssh/soc-lab_ed25519 root@10.10.40.254 date -u` so với host — lệch thì `ssh -i ~/.ssh/soc-lab_ed25519 root@10.10.40.254 "date -u -f %s $(date -u +%s)"` (Git Bash; chính xác ~1 s; bản canh đầu giây: `evidence/P3-fw01/20261125-1458/timesync.txt`). **Từ 2026-12-05 `lab-up.ps1` tự chỉnh giờ fw01** sau khi VM lên (bỏ qua nếu lệch < 5 s), nên bước thủ công này chỉ cần khi chạy ssh tay. wazuh01/web01/kali01 lấy giờ từ host khi boot nên đúng sẵn.
- Tắt wazuh01 bằng `sudo systemctl poweroff` (`vmrun stop soft` → halt không cắt nguồn).


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Alert Triage & Escalation Matrix

**Vai trò tài liệu**: SOC Analyst Lead. Bảng tra cứu vận hành — khi thấy 1 alert, tra rule ID để biết: mức độ
nghiêm trọng thật (không chỉ `rule.level`), việc cần làm ngay, và khi nào escalate. Khác
`docs/03-phan-tich-thiet-ke/thiet-ke-phat-hien.md` (mô tả rule đó phát hiện cái gì) — tài liệu này mô tả
**phải làm gì** khi rule đó bắn.

## Nguyên tắc phân loại mức độ xử lý

- **Tự động (AR)**: hệ thống đã tự chặn IP (900s) theo ADR-63 — analyst chỉ cần xác nhận, không cần hành động
  thủ công trừ khi nghi ngờ FP.
- **Cần xác nhận thủ công**: alert có ý nghĩa nhưng không có AR — analyst phải tự quyết định có chặn thủ công
  hay không.
- **Chỉ ghi nhận**: alert mức thấp, dùng để tương quan (correlation), không cần hành động riêng lẻ.

## Bảng triage

| Rule ID | Mức xử lý | Việc cần làm ngay | Khi nào escalate | Lưu ý FP đã biết |
|---|---|---|---|---|
| 100101 (SQLi) | Tự động (AR, theo ADR-63) | Xác nhận IP đã bị chặn (651); kiểm payload trong ModSecurity audit log | Nếu cùng IP tiếp tục sau khi hết 900s → escalate xem xét chặn vĩnh viễn ở fw01 | Chưa ghi nhận FP |
| 100103 (XSS) | Tự động (AR) | Như trên | Như trên | Đã tune 06/12 — nếu vẫn thấy FP dạng khác, escalate cho detection engineer xem lại match | 
| 100110 (WAF chặn chung) | Chỉ ghi nhận (đi kèm 100101/100103) | Không cần hành động riêng, dùng để đối chiếu | — | — |
| 100120 (brute force web) | Tự động (AR) | Xác nhận chặn; nếu từ nhiều IP khác nhau cùng lúc → nghi ngờ botnet, escalate | ≥3 IP khác nhau brute force cùng lúc → escalate SOC lead | — |
| 100201 (port scan) | Cần xác nhận thủ công (không có AR cho S5) | Ghi nhận IP, theo dõi xem có chuyển sang tấn công thật (100101/103/120) không | Nếu port scan theo sau là tấn công thật từ cùng IP trong <5 phút → escalate ưu tiên cao | — |
| 100202–100206 (vi phạm zoning) | Cần xác nhận thủ công | Xác nhận đây không phải lỗi cấu hình ACL (so với `policy-matrix.md`); nếu đúng là cố ý vi phạm → ghi nhận nguồn | Nếu nguồn là tài sản nội bộ (không phải kali01) → escalate ngay (có thể bị compromise) | Đã dedup 07/12, nếu lại thấy đếm trùng → escalate detection engineer |
| 100301 (brute force SMB) | Tự động (AR — netsh) | Xác nhận chặn (651/652 tương đương dc01); kiểm tài khoản bị target có bị khoá không | Nếu tài khoản đích là tài khoản đặc quyền (admin) → escalate ngay dù đã có AR | — |
| 100304 (thêm nhóm đặc quyền) | **Cần xác nhận thủ công, ưu tiên cao** (level 12, không có AR) | Xác minh ngay đây có phải thao tác hợp lệ của quản trị viên không; nếu không → cô lập tài khoản bị thêm | **Luôn escalate** — đây là alert mức cao nhất trong catalog (level 12), không có cơ chế tự động chặn | Đã tune anchor 07/12 — regex cũ có thể khớp nhầm Hyper-V/Backup Administrators |
| 100305 (tạo user AD mới) | Cần xác nhận thủ công | Xác minh có phải tạo tài khoản hợp lệ (theo change request) không | Nếu tài khoản mới được thêm ngay vào nhóm đặc quyền (100304 bắn liền sau) → escalate khẩn | — |
| 100150 (AR lỗi đọc srcip) | Chỉ ghi nhận | Kiểm tra log AR gốc, không phải lỗi bảo mật | Nếu lặp lại nhiều lần → escalate cho ops (lỗi cấu hình AR) | — |
| 100151/100152 (dc01 AR block/unblock) | Chỉ ghi nhận | Đối chiếu với 100301 tương ứng | — | — |

## Quy tắc escalate chung (áp dụng mọi rule)

1. **Alert level ≥ 10 không tới SOAR trong vòng 60s** (theo OLA đã định ở `docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/sla-ola-service-report.md`)
   → kiểm `integrations.log` theo quy tắc ở `docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/rollback-plan.md` §3 trước khi escalate.
2. **Four-Eyes chưa triển khai**: hiện tại không có bước duyệt người trước khi AR hành động — mọi AR coi như
   "đã hành động, xác nhận sau" chứ không phải "chờ duyệt rồi hành động". Đây là giới hạn đã biết (R-AR1–5).
3. **Không có kênh escalate chính thức ngoài giờ** (dự án 2 người, không trực ca) — ghi nhận là giới hạn thực
   tế của quy mô lab, không phải quy trình SOC chuẩn production.


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Incident Response Playbook (theo loại alert phát hiện)

**Vai trò tài liệu**: Incident Responder. Playbook phản ứng khi **phát hiện tấn công thật** qua alert — khác
hẳn `docs/06-van-hanh/huong-dan-van-hanh.md` (playbook cho **sự cố vận
hành** như host sleep, lộ mật khẩu debug). Mỗi playbook theo cấu trúc: Dấu hiệu → Xác minh → Hành động → Đóng case.

## Playbook 1 — Tấn công Web (SQLi/XSS, rule 100101/100103/100110)

| Bước | Nội dung |
|---|---|
| Dấu hiệu | Alert 100101/100103, level 10, kèm 100110 nếu WAF trả 403 |
| Xác minh | Mở ModSecurity audit log, xem payload thật trong request bị chặn — xác nhận không phải traffic hợp lệ bị WAF chặn nhầm |
| Hành động | AR tự động đã chặn IP 900s (ADR-63) — xác nhận bằng alert 651; không cần hành động thủ công thêm trừ khi IP tiếp tục tấn công sau 900s |
| Đóng case | Ghi vào log vận hành: IP, payload, thời điểm chặn/gỡ; nếu phát hiện payload mới chưa từng thấy → cân nhắc có cần rule mới không (chuyển sang `detection-engineering-lifecycle.md`) |

## Playbook 2 — Brute Force đăng nhập web (rule 100120)

| Bước | Nội dung |
|---|---|
| Dấu hiệu | Alert 100120, ≥10 POST `/login.php`/60s cùng IP |
| Xác minh | Kiểm access log xem tài khoản nào bị target, có đăng nhập thành công lẫn trong đó không (nếu có → **nghiêm trọng hơn nhiều**, chuyển sang xử lý như tài khoản đã bị compromise) |
| Hành động | AR tự động chặn IP 900s; nếu brute force từ nhiều IP khác nhau cùng lúc (botnet) → escalate theo `alert-triage-escalation-matrix.md` |
| Đóng case | Nếu không có đăng nhập thành công: đóng case bình thường. Nếu có: đổi mật khẩu tài khoản bị target ngay |

## Playbook 3 — Port Scan / Trinh sát (rule 100201)

| Bước | Nội dung |
|---|---|
| Dấu hiệu | Alert 100201, ≥15 lần bị chặn/60s từ WAN-sim |
| Xác minh | Không cần xác minh sâu — đây là trinh sát, xác nhận nguồn đúng là vùng WAN-sim mô phỏng attacker |
| Hành động | **Không có AR** (S5 theo thiết kế) — chỉ theo dõi; nếu port scan theo sau là tấn công thật (100101/103/120) từ cùng IP trong <5 phút → đây là chuỗi kill-chain thật, escalate ưu tiên cao |
| Đóng case | Ghi nhận IP + thời gian, không cần hành động thêm nếu không có tấn công theo sau |

## Playbook 4 — Vi phạm zoning (rule 100202–100206)

| Bước | Nội dung |
|---|---|
| Dấu hiệu | Alert 100202–100206, kết nối bị chặn giữa 2 vùng không được phép |
| Xác minh | **Quan trọng**: xác nhận nguồn có phải tài sản được giám sát (web01/dc01) hay là attacker mô phỏng (kali01). Nếu là kali01 ở đúng profile demo → bình thường (test zoning). **Nếu là web01/dc01** → nghi ngờ tài sản bị compromise đang cố lan sang vùng khác |
| Hành động | Nếu nguồn là tài sản nội bộ: escalate ngay, cô lập tài sản đó (xem `docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/rollback-plan.md` cho cơ chế snapshot nếu cần cô lập bằng rollback) |
| Đóng case | Ghi nhận cặp vùng vi phạm, đối chiếu lại `policy-matrix.md` xem có đúng thiết kế không |

## Playbook 5 — Brute Force SMB vào AD (rule 100301)

| Bước | Nội dung |
|---|---|
| Dấu hiệu | Alert 100301, ≥8 lần 4625/120s |
| Xác minh | Kiểm tài khoản bị target trong event 4625 — có phải tài khoản đặc quyền không |
| Hành động | AR (netsh) tự động chặn nguồn 900s; nếu tài khoản đích là đặc quyền → escalate ngay dù đã có AR (không chờ AR hết hạn mới xử lý) |
| Đóng case | Xác nhận tài khoản không bị khoá do brute force (nếu có lockout policy), ghi nhận |

## Playbook 6 — Leo thang đặc quyền AD (rule 100304/100305) — **ưu tiên cao nhất, không có AR**

| Bước | Nội dung |
|---|---|
| Dấu hiệu | Alert 100304 (level 12 — cao nhất catalog) và/hoặc 100305 ngay trước đó |
| Xác minh | **Ngay lập tức** xác minh đây có phải thao tác hợp lệ của quản trị viên đã biết trước (có change request tương ứng không — xem `docs/03-phu-luc-pm-sdlc/phase4-trien-khai/change-request-form.md`) |
| Hành động | **Không có AR tự động** — nếu không xác minh được là hợp lệ: vô hiệu hoá tài khoản vừa được thêm vào nhóm đặc quyền ngay lập tức (thủ công qua ADUC/`net rpc`), không chờ |
| Đóng case | Nếu hợp lệ: ghi chú CR tương ứng. Nếu không: coi là sự cố bảo mật thật, áp dụng thêm playbook điều tra mở rộng (ngoài phạm vi lab — ghi nhận là giới hạn) |

## Nguyên tắc chung cho mọi playbook

1. **Không bao giờ coi AR đã chạy = case đã đóng** — AR chỉ là containment tạm thời (900s), không phải điều
   tra/khắc phục.
2. **Luôn đối chiếu với Alert Triage Matrix** (`alert-triage-escalation-matrix.md`) để biết mức ưu tiên đúng.
3. Nếu playbook này không khớp alert thực tế gặp phải (loại tấn công mới) → đây là tín hiệu cần playbook mới,
   không phải cố ép vào playbook có sẵn.


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Incident Response Plan & Playbook

**Vai trò tài liệu**: Incident Response Lead. **Phạm vi**: 2 loại sự cố — (A) sự cố **mô phỏng** mà hệ thống
được thiết kế để phát hiện (S1–S8, không phải incident thật cần ứng phó) và (B) sự cố **vận hành ngoài kịch
bản** đã thực sự xảy ra trong quá trình xây dựng lab. Tài liệu này tập trung vào (B) vì (A) đã có đầy đủ ở
`docs/01-ky-thuat/scenarios/` (đó là test case, không phải incident response thật).

## 1. Phân loại sự cố (observed, thực tế đã xảy ra)

| Loại | Ví dụ đã xảy ra | Mức độ |
|---|---|---|
| Sự cố hạ tầng ngoài kịch bản | Host ngủ → VM tắt cứng → lệch giờ fw01 (02/12) | Trung bình |
| Lộ bí mật khi debug | 18 ký tự cuối mật khẩu AD bị in ra lúc debug `.env` (30/11) | Cao |
| Mất dữ liệu alert do thao tác vận hành | Restart wazuh-manager lúc hàng đợi integratord tồn đọng (03/12, BUG-05) | Cao |
| Chẩn đoán sai dẫn tới thay đổi cấu hình không cần thiết | "log_format sai" (03/12, bị bác bỏ 04/12) | Trung bình (tự phát hiện và sửa) |

## 2. Playbook theo loại

### 2.1 Lệch giờ hệ thống sau sự cố nguồn điện/sleep
1. Phát hiện: alert có `rule.timestamp` lệch bất thường so với giờ thực.
2. Xác minh host đúng giờ thật (so với header `Date` của một nguồn tin cậy bên ngoài, sai số ≤1s).
3. Chỉnh đồng hồ fw01 qua SSH (`date -u -f %s <epoch>` canh đầu giây).
4. Xác nhận lệch host−fw01 trong khoảng chấp nhận (−0,7; −0,1)s.
5. Không sửa `lab-up.ps1`/`lab-netcheck`, không đổi power setting host (quyết định đã chốt — xem `docs/phu-luc/nhat-ky-quyet-dinh.md`).
6. Tham chiếu đầy đủ: `docs/06-van-hanh/huong-dan-van-hanh.md`.

### 2.2 Lộ bí mật khi debug
1. Phát hiện ngay khi output debug hiển thị bí mật trên màn hình/log.
2. Đổi ngay bí mật bị lộ (ví dụ mật khẩu AD) — xác minh mật khẩu mới hoạt động, mật khẩu cũ bị từ chối.
3. Rà soát xem bí mật có bị ghi vào log file/lịch sử lệnh không — xoá nếu có.
4. Trước khi đẩy lên GitHub: luôn chạy gitleaks (T103) trên toàn lịch sử git.

### 2.3 Nghi ngờ mất alert do hàng đợi webhook tồn đọng
1. Kiểm `tail /var/ossec/logs/integrations.log` — so `alert.id` (epoch) đang xử lý với giờ hiện tại.
2. Nếu chênh lệch lớn (hàng đợi tồn đọng): **không restart `wazuh-manager`** cho tới khi hàng đợi xử lý xong.
3. Nếu bắt buộc phải restart: chấp nhận rủi ro mất alert đã biết (BUG-05), ghi nhận alert nào có khả năng mất
   dựa trên khoảng thời gian restart.
4. Xem `docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/rollback-plan.md` §3 cho quy tắc an toàn chi tiết.

### 2.4 Nghi ngờ chẩn đoán sai (bài học từ BUG-04)
1. Trước khi sửa cấu hình dựa trên một giả thuyết, **kiểm chứng bằng bằng chứng thật trên hệ thống** (ví dụ:
   đọc trực tiếp alert trong `alerts/*.json`, không chỉ suy luận từ tài liệu Wazuh).
2. Nếu phát hiện chẩn đoán trước đó sai sau khi đã áp dụng fix: ghi "ĐÍNH CHÍNH" rõ ràng vào `docs/phu-luc/nhat-ky-quyet-dinh.md`,
   **không xoá** dòng chẩn đoán sai gốc — giữ lại để lưu quá trình suy luận.
3. Revert thay đổi cấu hình đã áp dụng dựa trên chẩn đoán sai.

## 3. Liên hệ khi có sự cố liên quan tới tích hợp SOAR

Xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/stakeholder-register.md` — đầu mối Quang (SOAR), kênh liên hệ nội bộ nhóm (không qua kênh chính
thức do dự án 2 người).


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Backup & Recovery / DR-BCP

**Vai trò tài liệu**: Infra Operations. **Nguồn**: `docs/06-van-hanh/huong-dan-van-hanh.md` §1/§4, `docs/06-van-hanh/huong-dan-van-hanh.md`,
`docs/phu-luc/nhat-ky-quyet-dinh.md` (lịch sử snapshot thật). Cơ chế backup/recovery của lab **chỉ dựa vào VMware Snapshot**,
không có backup dữ liệu ứng dụng riêng (không có dữ liệu ứng dụng cần backup — xem `docs/03-phu-luc-pm-sdlc/phase3-thiet-ke/database-design.md`).

## 1. Chiến lược backup hiện tại

| Đối tượng | Cơ chế | Tần suất | Giữ lại |
|---|---|---|---|
| Trạng thái VM (toàn bộ) | VMware Snapshot, tắt máy, không giữ RAM | Sau mỗi cột mốc cấu hình quan trọng (thủ công, không lịch cố định) | Snapshot mới nhất đã xác minh tốt; snapshot cũ bị xoá khi không còn cần (ví dụ `05-egress-hardened` thay cho `03-tailscale-joined`) |
| Cấu hình script/rule | Git (repo) | Mỗi commit | Toàn bộ lịch sử git |
| `ossec.conf` (wazuh01) trước khi sửa | `cp -a` thủ công kèm timestamp (`RUNBOOK.md` dòng 137) | Mỗi lần sửa cấu hình Wazuh | Theo thủ công, không có chính sách xoay vòng tự động |
| Bí mật (`.env*`) | **Không backup trong repo** (chủ đích — `.gitignore`) | — | Nằm ngoài phạm vi backup có kiểm soát của tài liệu này |

## 2. Snapshot hiện có (ví dụ từ lịch sử thật, không phải danh sách đầy đủ/luôn đúng)

- `20-demo-ready` — snapshot chuẩn cho demo, cả 5 VM, tắt, không RAM (2026-11-26).
- `05-egress-hardened` (wazuh01) — sau khi hoàn tất egress hardening, thay cho `03-tailscale-joined` đã xoá.

## 3. Quy trình khôi phục (recovery)

1. Xác định snapshot gần nhất đã biết tốt (ưu tiên `20-demo-ready` cho nhu cầu demo, hoặc snapshot gần nhất
   trước sự cố cho nhu cầu điều tra).
2. Khôi phục snapshot cho (các) VM bị ảnh hưởng.
3. Bật lại lab theo đúng profile (`lab-up.ps1 -ProfileName <tên>`).
4. Chạy `lab-netcheck` xác nhận trạng thái mạng đúng trước khi tiếp tục công việc.

## 4. DR/BCP — đánh giá thực tế (không phóng đại)

**Lab này không có kế hoạch DR/BCP theo nghĩa doanh nghiệp thật** (không có yêu cầu RTO/RPO, không có site dự
phòng, không có dữ liệu khách hàng cần bảo vệ liên tục). Rủi ro "mất tất cả" thực tế duy nhất: ổ cứng host vật
lý hỏng — **không có backup ngoài máy host** cho snapshot VM (chỉ git repo được backup tự nhiên qua GitHub).
Khuyến nghị nếu tiếp tục duy trì lab lâu dài: định kỳ export `.vmx`/snapshot quan trọng ra ổ đĩa ngoài hoặc
cloud storage cá nhân — hiện **chưa làm** (ghi nhận là giới hạn, không phải đã có và quên nêu).

## 5. Sự kiện liên quan đã xảy ra (minh hoạ tầm quan trọng của snapshot)

Sự cố host ngủ 2026-12-02 khiến cả 4 VM bị tắt cứng (`cleanShutdown=FALSE`) — không có dữ liệu bị mất vì VM
khởi động lại bình thường (không phải trường hợp cần phục hồi từ snapshot), nhưng minh hoạ rủi ro thật: nếu VM
hỏng ổ đĩa ảo lúc tắt cứng, snapshot gần nhất là tuyến phòng thủ duy nhất.


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Monitoring & Alerting Guide

**Vai trò tài liệu**: SOC Operations. **Nguồn**: `docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md` §4, `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`,
`docs/phu-luc/interface-tich-hop-soar.md`, rule tùy chỉnh `configs/wazuh/rules/`.

## 1. Kênh giám sát chính

| Kênh | Công cụ | Dùng để |
|---|---|---|
| Wazuh Dashboard | Kibana-based, `https://10.10.40.10` | Xem alert, lọc theo nguồn/kịch bản/IP/thời gian (FR-015) |
| Wazuh Indexer API | `https://<tailnet>:9200`, index `wazuh-alerts-*` | Truy vấn lập trình (SOAR pull) |
| Wazuh server API | `https://<tailnet>:55000` | Thông tin agent/rule (không chứa alert) |
| filterlog (fw01) | OPNsense syslog → wazuh01 | Giám sát vi phạm chính sách mạng |
| Active Response log | `active-responses.log` (web01/dc01) | Giám sát hành động chặn/gỡ IP tự động |

## 2. Ngưỡng cảnh báo đã cấu hình (tóm tắt — chi tiết đầy đủ ở `docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md` §4.2)

| Rule | Ngưỡng | Mục đích |
|---|---|---|
| 100120 | ≥10 POST `/login.php` / 60s | Brute force web |
| 100201 | ≥15 lần bị chặn / 60s, nguồn WAN-sim | Port scan |
| 100301 | ≥8 lần 4625 / 120s | Brute force SMB |
| 100202–100206 | dedup `if_matched_sid=100200+frequency=10+timeframe=120+same_source_ip` | Vi phạm zoning, tránh trùng lặp |
| Webhook (mọi rule) | `rule.level ≥ 10` | Ngưỡng đẩy alert ra SOAR |

## 3. Kênh cảnh báo ra bên ngoài (webhook SOAR)

Mọi alert `level ≥ 10` được đẩy real-time qua webhook HTTPS tới SOAR (`docs/phu-luc/interface-tich-hop-soar.md`). Đây là kênh
**alerting chủ động** duy nhất của hệ thống — không có kênh email/SMS/Slack cho người vận hành (phù hợp quy mô
đồ án, không phải thiếu sót cần sửa ngay).

## 4. Giám sát sức khoẻ hệ thống (không phải alert bảo mật)

| Hạng mục | Cách kiểm | Tần suất khuyến nghị |
|---|---|---|
| Đồng bộ giờ | `docs/06-van-hanh/huong-dan-van-hanh.md` | Mỗi lần bật lab |
| Hàng đợi integratord tồn đọng | `tail /var/ossec/logs/integrations.log`, so `alert.id` với giờ hiện tại | Trước mọi lần restart `wazuh-manager` |
| Egress không rò rỉ | `egress-check.sh` | Mỗi lần bật lab (phần của `lab-netcheck`) |
| Kênh Tailscale online (nếu demo tích hợp) | Tailscale admin console | Trước demo/tích hợp |

## 5. Giới hạn đã biết

- Không có dashboard giám sát "sức khoẻ hạ tầng" riêng (CPU/RAM/disk của từng VM) — chỉ giám sát ở tầng
  alert bảo mật. Phù hợp phạm vi đồ án (SOC, không phải NOC).
- Không có alerting tự động khi hàng đợi integratord tồn đọng vượt ngưỡng — hiện phải kiểm thủ công (xem BUG-05,
  `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`).


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Patch / Change / Config Management Procedure

**Vai trò tài liệu**: Configuration Manager. Tổng hợp quy trình quản lý thay đổi **đã áp dụng thực tế** — hợp
nhất góc nhìn patch management với Change Request (`docs/03-phu-luc-pm-sdlc/phase4-trien-khai/change-request-form.md`) và version pinning
(`docs/phu-luc/phien-ban-va-tien-do.md`) đã có, tránh trùng lặp.

## 1. Patch management

| Thành phần | Chính sách patch | Lý do |
|---|---|---|
| Hệ điều hành VM (Ubuntu/Windows/OPNsense/Kali) | **Không tự động cập nhật** — cài 1 lần, pin phiên bản | Lab cô lập, không có đường ra Internet ở vùng nhạy cảm; thay đổi phiên bản giữa chừng phá vỡ khả năng tái lập (reproducibility) |
| Tailscale (wazuh01) | `apt-mark hold`, nâng cấp thủ công có kiểm soát trong "cửa sổ provisioning" | Cần ổn định kênh tích hợp SOAR |
| Rule Wazuh tùy chỉnh | Thay đổi qua git commit, test bằng `wazuh-logtest` trước khi áp dụng | Đảm bảo không phá vỡ rule đang hoạt động |

**Nguyên tắc**: mọi "patch" trong lab này là **thay đổi có chủ đích qua Change Request**, không phải patch tự
động theo lịch — xem `docs/03-phu-luc-pm-sdlc/phase4-trien-khai/change-request-form.md` cho mẫu và ví dụ thật.

## 2. Config management

- **Nguồn sự thật cấu hình**: repo git (`configs/`, `scripts/`) — không sửa trực tiếp trên VM mà không phản
  ánh lại vào repo (bài học từ BUG-04: `configure.sh` trên VM không đồng bộ với repo từng gây hiểu nhầm).
- **Backup trước khi sửa**: `cp -a` file cấu hình quan trọng (ví dụ `ossec.conf`) kèm timestamp trước mọi thay
  đổi thủ công trên VM.
- **Kiểm chứng trước khi áp dụng**: `wazuh-analysisd -t` (cú pháp rule), `lab-netcheck` (mạng) trước khi coi
  thay đổi là hoàn tất.
- **Idempotency**: `configure.sh` và các script cấu hình được thiết kế chạy lại nhiều lần an toàn (ví dụ
  `lab-up.ps1` bước bật/tắt NIC theo profile, idempotent).

## 3. Quy trình thay đổi 3 bước (tổng hợp từ thực tế dự án)

1. **Đề xuất/ghi nhận** — qua Change Request (`docs/03-phu-luc-pm-sdlc/phase4-trien-khai/change-request-form.md`) hoặc trực tiếp vào
   `docs/phu-luc/nhat-ky-quyet-dinh.md` nếu là quyết định tại chỗ trong lúc vận hành (dự án nhỏ, không chờ phê duyệt hình thức).
2. **Áp dụng + backup trước đó** — theo mục 2 ở trên.
3. **Xác minh + ghi lại kết quả** — bằng chứng cụ thể (log, evidence file), không chỉ "đã làm xong". Nếu sau
   này phát hiện sai (như BUG-04), ghi đính chính, không xoá lịch sử.

## 4. Không áp dụng

Không có công cụ config management tự động hoá (Ansible/Puppet/Chef) — toàn bộ là script PowerShell/Bash tự
viết theo task cụ thể. Phù hợp quy mô 5 VM cố định, không khuyến nghị cho hạ tầng lớn hơn.


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Log Retention Policy

**Vai trò tài liệu**: Compliance/Data Governance. **Nguồn**: `docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md` §4, cấu hình Wazuh mặc định
(indexer), `docs/phu-luc/nhat-ky-quyet-dinh.md` (snapshot/xoá). Lab không có chính sách retention chính thức bằng văn bản trước
đây — tài liệu này ghi nhận **thực tế vận hành** và đề xuất chính sách tối thiểu cho giai đoạn tới.

## 1. Nguồn log và nơi lưu trữ

| Nguồn | Lưu ở đâu | Định dạng |
|---|---|---|
| Alert Wazuh (đã qua rule) | Wazuh Indexer, index `wazuh-alerts-*` | JSON (OpenSearch) |
| Access/error log (web01) | File trên web01, đẩy về Wazuh qua agent | Text/JSON |
| Windows Security Event (dc01) | File trên dc01, đẩy về Wazuh qua agent | EVTX → JSON qua Wazuh |
| filterlog (fw01) | Syslog gửi tới wazuh01 | Syslog BSD |
| Active Response log | `active-responses.log` trên web01/dc01 | JSON (tiền tố timestamp) |
| integratord log | `integrations.log` trên wazuh01 | Text |

## 2. Thực tế retention hiện tại (quan sát, không phải chính sách đã định trước)

- **Không có chính sách xoay vòng (log rotation) tùy biến** ngoài mặc định của Wazuh/OpenSearch/hệ điều hành —
  chưa cấu hình ILM (Index Lifecycle Management) riêng cho `wazuh-alerts-*`.
- **Snapshot VM định kỳ xoá snapshot cũ** khi không còn cần (ví dụ `03-tailscale-joined` bị xoá khi có
  `05-egress-hardened`) — đây là retention ở mức hạ tầng, không phải log ứng dụng.
- **Evidence file** (`evidence/`) giữ vĩnh viễn trong git — đóng vai trò bằng chứng kiểm thử/audit, không bị
  xoá theo thời gian.

## 3. Chính sách đề xuất (nếu lab tiếp tục duy trì dài hạn)

| Loại log | Đề xuất giữ | Lý do |
|---|---|---|
| Alert level ≥ 10 (đã qua webhook SOAR) | Giữ vĩnh viễn trong evidence/báo cáo nếu dùng làm minh chứng đồ án | Giá trị học thuật/audit lâu dài |
| Alert level thấp (noise) | 30–90 ngày trên Indexer, không cần giữ vĩnh viễn | Hạn chế dung lượng ổ đĩa host (RAM/disk đã eo hẹp — 13,7GB RAM) |
| integratord/active-response log | Tối thiểu tới khi điều tra sự cố liên quan xong (ví dụ BUG-05) | Cần cho root-cause analysis |

## 4. Giới hạn

Không có yêu cầu pháp lý bắt buộc retention tối thiểu (không áp dụng Nghị định 13/2023 vì không có dữ liệu cá
nhân thật — xem `docs/phu-luc/ma-tran-tuan-thu.md`). Chính sách ở mục 3 là **khuyến nghị thực hành
tốt**, chưa được triển khai tự động hoá tại thời điểm viết tài liệu này.


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Periodic Audit & Vulnerability Management Report

**Vai trò tài liệu**: Security Auditor. **Nguồn**: `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`, `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`,
`docs/phu-luc/mo-hinh-moi-de-doa.md`. Lab không có chu kỳ audit chính thức định sẵn (không phải yêu cầu đồ án) — tài liệu
này tổng hợp các lần "audit" không chính thức đã thực sự xảy ra trong dự án và đề xuất chu kỳ cho tương lai.

## 1. Audit không chính thức đã xảy ra (hồi cứu)

| Ngày | Loại audit | Phát hiện | Xử lý |
|---|---|---|---|
| 2026-11-28 | Rà soát bí mật trước khi public repo (gitleaks, T103) | IP/tên tailnet thật sót trong commit cũ | Thay placeholder ở bản hiện tại; lịch sử git cũ vẫn còn (chấp nhận, vì chỉ là tailnet nội bộ, không phải thông tin production thật) |
| 2026-12-05–07 | Kiểm thử bảo mật S2/S8 (phát hiện FP) | Rule 100103/100304 có false positive do lỗi logic match | Vá, hồi quy xác nhận |
| 2026-12-04 | Tự rà soát lại chẩn đoán trước đó (BUG-04) | Chẩn đoán "log_format sai" không khớp bằng chứng thật | Đính chính, revert |
| 2026-12-06 | Rà soát thủ công tài liệu LLD.md khi viết case study | IP tailnet thật của SOAR (`100.91.253.107`) sót trong trích dẫn verbatim evidence, chưa thay placeholder | Thay bằng `<SOAR_TAILNET_IP>` (commit `3db4102`) — phát hiện qua đọc lại tài liệu, không phải qua gitleaks (bổ sung bài học: gitleaks quét bí mật dạng pattern đã biết, không bắt được IP lộ trong văn xuôi tự do) |

## 2. Quản lý lỗ hổng (vulnerability management) — phạm vi áp dụng

- **DVWA**: lỗ hổng là chủ đích (mục tiêu tấn công), không nằm trong phạm vi "cần vá".
- **OPNsense/Wazuh/Windows/Kali**: không chạy scanner lỗ hổng tự động (Nessus/OpenVAS) — dựa vào việc pin
  phiên bản đã biết rõ nguồn gốc (ISO chính thức, SHA-256 xác minh — `docs/phu-luc/phien-ban-va-tien-do.md`) thay vì tự quét.
- **Script tự viết (PowerShell/Bash)**: không qua SAST — xem `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md` §2 cho lý giải.

## 3. Rủi ro bảo mật còn mở (tại thời điểm audit — tham chiếu, không lặp lại chi tiết)

Theo `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`: R-WAF-1 (CRS mặc định, chưa kiểm fail-closed đầy đủ), R-AR1–R-AR5 (Active
Response/Four-Eyes), R-NET-1 (ACL drift — chưa có test tự động hoá), R-INT-1 (webhook SOAR→AR chưa xác minh
end-to-end).

## 4. Đề xuất chu kỳ audit cho giai đoạn tới (nếu lab tiếp tục)

| Hạng mục | Chu kỳ đề xuất |
|---|---|
| Rà soát bí mật (gitleaks) | Trước mỗi lần push công khai |
| Rà soát false positive rule (như 100103/100304) | Sau mỗi đợt chạy demo/kiểm thử lớn |
| Rà soát ACL/policy-matrix so với cấu hình thật | Hàng tháng nếu duy trì dài hạn (hiện chưa làm — R-NET-1) |
| Gia hạn/kiểm license Windows Evaluation | Trước 2027-05-24 (R-DC-1) |

## 5. Kết luận

Không có audit độc lập bên thứ ba (phù hợp quy mô đồ án). Các lần tự-audit nội bộ đã cho thấy quy trình kỷ
luật (phát hiện → vá → hồi quy có đo lường) nhưng chưa có chu kỳ cố định — khuyến nghị thiết lập lịch rõ ràng
nếu hệ thống được duy trì sau khi đồ án kết thúc.


---

<!-- Nguồn gốc: docs/06-van-hanh/huong-dan-van-hanh.md -->

# Security Policy (nội bộ dự án)

**Vai trò tài liệu**: Security Officer. Chính sách bảo mật áp dụng cho phạm vi lab `soc-infra-lab` — tổng hợp
từ `.specify/memory/constitution.md` (nguyên tắc bắt buộc, NON-NEGOTIABLE) và thực hành đã áp dụng xuyên suốt
dự án. Không phải chính sách cấp tổ chức (dự án học thuật 2 người).

## 1. Nguyên tắc cốt lõi (trích từ constitution.md, không lặp lại toàn văn)

1. **Cô lập hoàn toàn trên VMware Workstation** (NON-NEGOTIABLE) — mọi VM trên mạng ảo cô lập, không Bridged,
   không port-forward; không traffic nào (đặc biệt traffic tấn công) ra mạng thật, trừ kênh tích hợp SOAR đã
   kiểm soát chặt (Tailscale, chỉ tailnet, egress hardening).
2. **Mọi thành phần phải log về Wazuh** (NON-NEGOTIABLE) — trừ miễn trừ có điều kiện cho kali01 (máy tấn công
   mô phỏng, không phải tài sản giám sát; bằng chứng phía attacker lấy từ output/pcap lưu evidence/).
3. **Không commit bí mật** — `.gitignore` chặn `.env*`, khoá, mật khẩu; gitleaks (T103) bắt buộc trước khi push
   công khai.

## 2. Chính sách mật khẩu/bí mật

- Mật khẩu demo AD (alice, bob, carol, it_admin) không phải mật khẩu người dùng thật — nhưng vẫn áp dụng kỷ
  luật: đổi ngay khi nghi ngờ lộ (đã xảy ra thật 30/11 — in ra lúc debug `.env`).
- TLS webhook SOAR: chỉ tin CA riêng, kiểm SAN, không tắt verify dưới bất kỳ lý do gì (kể cả debug).
- Quyền tối thiểu: user API `soar`/`soar_read` chỉ đọc; sudoers giới hạn đúng script cần, không wildcard.

## 3. Chính sách quản lý thay đổi bảo mật

Mọi thay đổi ảnh hưởng tới rule phát hiện/firewall/AD phải: (1) có bằng chứng kiểm chứng trước khi coi là hoàn
tất, (2) ghi vào `docs/phu-luc/nhat-ky-quyet-dinh.md`, (3) nếu phát hiện sai sau này, đính chính công khai (không xoá lịch sử).
Chi tiết đầy đủ: `docs/06-van-hanh/huong-dan-van-hanh.md`.

## 4. Chính sách rà soát/audit

Rà soát bí mật bắt buộc trước mỗi lần push công khai (gitleaks + đọc lại thủ công — bài học từ sự kiện IP
tailnet SOAR lộ trong LLD.md, `docs/06-van-hanh/huong-dan-van-hanh.md`). Không coi gitleaks là đủ — luôn
kèm rà soát thủ công cho văn xuôi tự do (case study, ví dụ log trích dẫn).

## 5. Phạm vi không áp dụng

Chính sách này không thay thế chính sách bảo mật của tổ chức thật (không có Nghị định 13/2023 áp dụng — không
có dữ liệu cá nhân thật). Xem `docs/phu-luc/ma-tran-tuan-thu.md` cho ánh xạ compliance đầy đủ.
