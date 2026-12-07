# Operations Runbook — soc-infra-lab
2026-12-06 · Phiên bản 1.0 — phụ lục đồ án tốt nghiệp

> Tài liệu vận hành thực tế, trích trực tiếp từ script và runbook trong repo. Mỗi lệnh/tham số
> dưới đây lấy nguyên văn tên tham số từ `scripts/host/*.ps1`, `scripts/wazuh01/configure.sh`,
> `tests/wazuh01/t034-run.sh`, `docs/01-ky-thuat/runbooks/*.md`, `docs/01-ky-thuat/decisions.md`, `.gitignore`.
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
`docs/01-ky-thuat/runbooks/morning.md`, `docs/01-ky-thuat/runbooks/T024-dc01.md`):

| Profile | VM | RAM (theo T024) |
|---|---|---|
| `web` | `fw01`, `wazuh01`, `web01`, `kali01` | — |
| `ad` | `fw01`, `wazuh01`, `dc01`, `kali01` | 2 + 4 + 3 + 2 = 11 GB |
| `integration` | `fw01`, `wazuh01`, `web01`, `kali01` | — (cùng bộ VM với profile `web`; `LabCommon.psm1` không ghi RAM) |

> Host có 13,7 GB RAM → **chỉ chạy MỘT profile một lúc** (`docs/01-ky-thuat/decisions.md` 2026-11-26; `morning.md`).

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
  kéo theo lệch giờ `fw01` (`docs/01-ky-thuat/decisions.md` 2026-12-02). Xử lý giờ: §3.2.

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
  (`morning.md`; `docs/01-ky-thuat/decisions.md` 2026-11-28). Không còn cần nối NAT thủ công.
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
(dạng đường dẫn thật dùng trong `docs/01-ky-thuat/decisions.md` 2026-12-04, ví dụ `alerts/2026/Dec/ossec-alerts-03.json`).

Kịch bản/profile liên quan (`morning.md`, `docs/01-ky-thuat/decisions.md`):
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
- **Ví dụ rollback thật đã làm** (`docs/01-ky-thuat/decisions.md` 2026-12-04): "wazuh01 trả về `syslog` từ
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

> Mã **R-AR3** và **R-OPS1** là nhãn do đề bài đặt cho tiện tham chiếu; `docs/01-ky-thuat/decisions.md` ghi hai sự cố
> này theo **ngày** (2026-12-04 và 2026-12-02), không dùng hai mã này. Nội dung dưới đây lấy nguyên văn
> quy trình thật từ `docs/01-ky-thuat/decisions.md` và `docs/01-ky-thuat/runbooks/morning.md`.

### 3.1. R-AR3 — Nghẽn hàng đợi `integratord` (nguồn: `docs/01-ky-thuat/decisions.md` 2026-12-04)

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

### 3.2. R-OPS1 — Lệch giờ `fw01` (nguồn: `docs/01-ky-thuat/decisions.md` 2026-12-02, `morning.md`, `T027-fw01.md` R-22)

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
`docs/01-ky-thuat/runbooks/morning.md`, `docs/01-ky-thuat/runbooks/T004/T022/T023/T024/T027`, `docs/01-ky-thuat/decisions.md`, `.gitignore`.*
