# Kế hoạch kiểm thử — SOC infra lab

> Tài liệu **mức kế hoạch**: mỗi kịch bản là một test case (mục tiêu, tiền đề, bước, kết quả mong đợi,
> trạng thái, việc còn thiếu). Chi tiết kỹ thuật từng kịch bản (payload, rule, AR) ở
> [`docs/01-ky-thuat/scenarios/S*.md`](scenarios/); kiến trúc & danh mục rule ở [`docs/01-ky-thuat/architecture.md`](architecture.md);
> tiêu chí nghiệm thu gốc ở [`specs/001-soc-infra-lab/quickstart.md`](../specs/001-soc-infra-lab/quickstart.md)
> (mã `V-xx`). S3 đã cắt — không kiểm.
>
> **Nguyên tắc trạng thái**: lấy đúng mức đã phân loại trong `docs/01-ky-thuat/scenarios/S*.md`, **không nâng cấp**.
> - **ĐÃ PASS** = có bằng chứng chạy thật (log/timestamp trong `evidence/` hoặc `docs/`).
> - **CHỈ TEST API** = cơ chế chạy được ở mức gọi API/dry-run, **chưa** qua luồng thật đầy đủ.
> - **CHƯA TEST** = chỉ có rule/thiết kế, hoặc không tìm thấy bằng chứng (ghi TODO).

---

## 0. Môi trường test chung

### 0.1 Profile VM (không chạy tất cả cùng lúc)

Host chỉ ~13,7 GB RAM khả dụng → **một profile một lúc** (`docs/01-ky-thuat/runbooks/morning.md`). Chọn profile khi bật lab:

```powershell
.\scripts\host\lab-up.ps1 -ProfileName web   # hoặc: ad | integration
```
`-ProfileName` **bắt buộc**, `ValidateSet('web','ad','integration')` (`scripts/host/lab-up.ps1:28`).

| Profile | VM bật | Dùng cho | kali01 `eth2` (VMnet4/Internal) |
|---|---|---|---|
| **web** | fw01, wazuh01, web01, kali01 | S1, S2, S4, S5, S6 | **tắt** (`lab-vmnet4` down) — kali chỉ ở WAN-sim 10.10.10.66 |
| **ad** | fw01, wazuh01, dc01, kali01 (web01 tắt) | S7, S8 | **bật** (`nmcli up`) — kali thêm 10.10.30.66 (Internal) |
| integration | (kênh tích hợp) | kiểm webhook/pull SOAR | theo cấu hình |

kali01 **dual-homed** từ 2026-11-30: `eth0` WAN-sim luôn bật; `eth2` Internal chỉ bật ở profile `ad`; `ip_forward=0`.
`lab-up.ps1` bước 8 tự bật/tắt `eth2` theo profile (`lab-up.ps1:170`). SSH kali luôn qua `kali@10.10.10.66`.

> **Ảnh hưởng tới S6** (`docs/01-ky-thuat/scenarios/S6.md`): ở profile `ad`, kali chạm thẳng Internal (L2, không qua fw01) nên
> **không** sinh 100202 cho đích Internal. S6 chỉ đúng kỳ vọng ở profile `web`.

### 0.2 Xác minh baseline sạch trước khi test

1. **Cô lập mạng + NIC NAT** (host, PowerShell): `tests/host/lab-netcheck.ps1 -Mode Run` → **PASS** (không VM nào
   bridged; `wazuh01/ethernet1` là NIC NAT **duy nhất** đang kết nối; không có cửa sổ provisioning mở).
2. **Egress wazuh01** (chỉ ra tailnet 443/DNS): `ssh … nguyen@10.10.40.10 'sudo -n /opt/soc-lab/tests/wazuh01/egress-check.sh'` → PASS.
3. **Đồng hồ fw01** (NTP WAN-sim chỉ `.LOCL.`, không tự sửa drift): so `ssh root@10.10.40.254 date -u` với host.
   Từ **2026-12-05** `lab-up.ps1` tự chỉnh giờ fw01 sau khi VM lên (bỏ qua nếu lệch < 5 s); mục tiêu gốc V-02 là
   lệch ≤ 2 s. wazuh01/web01/kali01 lấy giờ host khi boot nên đúng sẵn. (dc01 nhanh ~+5 s — V-02 deferred.)

### 0.3 Dọn state giữa các lần test

- **Cửa sổ `ignore` của rule tương quan**: rule ngưỡng có `ignore` (S4 = 60 s, S5/S6 = 120 s, S7 = 120 s) → sau một
  lần fire phải **chờ hết cửa sổ** rồi mới chạy lại, nếu không lần sau bị nén, không sinh alert mới.
- **Gỡ chặn Active Response**: AR có `timeout=900 s` → iptables/netsh **tự gỡ sau 15 phút** (rule 652 / 100152). Muốn
  gỡ sớm: gọi API unblock (`active-response-api.md`). Chạy lại AR khi đang chặn → execd `abort`, đồng hồ 900 s đặt lại.
- **S8 — dọn thủ công (bắt buộc)**: mỗi lần chạy tạo user `soc_bd*` **trong Domain Admins**. Phải gỡ khỏi Domain Admins
  + disable sau khi test (đã làm 2026-12-01 13:16Z cho 4 user — `docs/01-ky-thuat/snapshots/dc01.md`). Không có AR tự dọn.
- **Đích nhận alert**: `SOAR_WEBHOOK_MOCK=1` → mock receiver trên wazuh01
  (`/var/log/soc-webhook-mock/alerts.jsonl`); `=0` → SOAR thật (`integrations.log`). Chọn đúng trước khi đọc kết quả.

### 0.4 Cách chạy một kịch bản & đọc kết quả

```bash
# kịch bản (từ Git Bash trên host): Sn ∈ {s1,s2,s4,s5,s6,s7,s8}
ssh -i ~/.ssh/soc-lab_ed25519 kali@10.10.10.66 "bash scenarios.sh s1"
# đọc alert — mock:
ssh -i ~/.ssh/soc-lab_ed25519 nguyen@10.10.40.10 "tail -3 /var/log/soc-webhook-mock/alerts.jsonl"
# đọc alert — SOAR thật:
ssh … nguyen@10.10.40.10 "sudo grep custom-socwebhook /var/ossec/logs/integrations.log | tail"
```
S8 cần `S8_USER=it_admin S8_PASS=<DC01_S8_PASSWORD>`. Đo độ trễ tấn công→SOAR: `tests/host/soar-latency.sh`.

---

## S1 — SQL injection vào DVWA

1. **Mục tiêu**: xác minh WAF (ModSecurity CRS 942xxx) phát hiện/chặn SQLi và Wazuh sinh **100101** (+ **100110**
   khi 403), alert tới webhook.
2. **Tiền đề**: profile `web` (fw01, wazuh01, web01, kali01); DVWA + WAF `block`; agent 001 `Active`.
3. **Các bước**: `bash scenarios.sh s1` (4 payload curl tới `/vulnerabilities/sqli/` + `sqlmap --technique=B
   --level 1 --risk 1`). Đọc alert theo §0.4.
4. **Kết quả mong đợi**: rule **100101** (lv10) fire; request bị chặn → **100110** (lv10, HTTP 403); không ngưỡng.
   (Tiêu chí gốc **V-03**: rule 100101 ≤ 60 s; ≥ 5 lần → 100110.)
5. **Trạng thái**:
   - Phát hiện → **ĐÃ PASS**: smoke mock 3/3 (2026-11-25, 48 alert/lần) + tới **SOAR thật HTTP 202** (2026-11-28,
     trễ ~4–10 s).
   - Active Response (firewall-drop web01) → **CHỈ TEST API** (cơ chế đo 2026-11-29/30; chưa drill cho payload S1).
   - Luồng duyệt người (Four-Eyes) → **CHƯA TEST** (TODO, không có nguồn trong repo).
6. **Còn thiếu / đề xuất**: (a) drill AR end-to-end qua SOAR dùng IP tấn công thật của S1; (b) ca WAF **detect-only**
   (V-04 100102) đang deferred — nếu cần chứng minh chế độ detect.

---

## S2 — XSS (phản xạ + lưu trữ)

1. **Mục tiêu**: WAF (CRS 941xxx) phát hiện XSS → Wazuh **100103** (+ **100110**), alert tới webhook.
2. **Tiền đề**: như S1 (profile `web`, WAF `block`, agent 001).
3. **Các bước**: `bash scenarios.sh s2` (3 payload × 2 endpoint `xss_r` phản xạ, `xss_s` lưu trữ). Đọc alert §0.4.
4. **Kết quả mong đợi**: **100103** (lv10) fire mỗi payload khớp; **100110** khi bị chặn. Không ngưỡng.
   (Tiêu chí gốc **V-05**, phần XSS.)
5. **Trạng thái**:
   - Phát hiện → **ĐÃ PASS**: smoke mock 3/3 (2026-11-25, 32 alert/lần) + tới SOAR thật (CHANGELOG 28/11 "S1/S2/S5→200").
   - Active Response → **CHỈ TEST API** (firewall-drop; chưa drill riêng S2).
   - Four-Eyes → **CHƯA TEST** (TODO).
6. **Còn thiếu / đề xuất**: (a) **xác minh hoặc bác bỏ caveat false-positive 100103 "XSS=0"** — `docs/01-ky-thuat/scenarios/S2.md`
   ghi TODO vì **không có nguồn trong repo**; đề xuất chạy XSS rồi xem `full_log` CRS để kết luận; (b) drill AR.

---

## S4 — Brute force đăng nhập DVWA

1. **Mục tiêu**: phát hiện nhiều POST `/login.php` từ một IP → Wazuh **100120** (tương quan ngưỡng), alert tới webhook.
2. **Tiền đề**: profile `web`; agent 001; DVWA `/login.php` phục vụ được.
3. **Các bước**: `bash scenarios.sh s4` (hydra `-t 4` với 5 user × 10 pass; fallback 30 POST curl). Đọc alert §0.4.
4. **Kết quả mong đợi**: **100119** (lv3) cho mỗi POST; **100120** (lv10) khi **≥ 10 POST/60 s cùng IP**
   (`frequency=10, timeframe=60, ignore=60, same_source_ip`). (Tiêu chí gốc **V-05**: 100120 với ≥ 10 lần/60 s.)
5. **Trạng thái**:
   - Phát hiện → **ĐÃ PASS**: smoke mock 3/3 (2026-11-25, 1 alert 100120/lần).
   - Active Response (firewall-drop web01) → **CHỈ TEST API** + một lần diễn tập "D" (2026-12-03) đã **kích hoạt thật**
     651/652 với IP kali, **nhưng alert kết quả BỊ MẤT, không tới SOAR** (hàng đợi integratord + restart manager —
     `docs/01-ky-thuat/decisions.md` 2026-12-04). ⇒ **không tính là PASS end-to-end**.
   - Four-Eyes → **CHƯA TEST** (TODO). Entry 04/12 là phân tích rủi ro, **không** phải diễn tập duyệt người thành công.
6. **Còn thiếu / đề xuất**: (a) drill AR lại **sau khi xử lý rủi ro integratord** để alert 651/652 chắc chắn tới SOAR;
   (b) kiểm biên: brute force < 10 lần chỉ sinh 100119 (lv3, không đẩy webhook).

---

## S5 — Quét cổng từ WAN-sim

1. **Mục tiêu**: fw01 chặn nhiều cổng khi bị quét → Wazuh **100201**, **chỉ** tính nguồn WAN-sim.
2. **Tiền đề**: profile `web`; fw01 gửi `filterlog` syslog TCP 514 về wazuh01 (decoder `pf`).
3. **Các bước**: `bash scenarios.sh s5` (`nmap -Pn -T4 -sS --top-ports 200` tới web01 + fw01 WAN; fallback `-sT`).
4. **Kết quả mong đợi**: **100200** (lv3) mỗi kết nối bị chặn; **100201** (lv10) khi **≥ 15 lần chặn/60 s cùng IP**
   và `srcip ∈ 10.10.10.0/24`. **Không AR**. (Tiêu chí gốc **V-09**.)
5. **Trạng thái**:
   - Phát hiện → **ĐÃ PASS**: smoke mock 3/3 (2026-11-25) + tới **SOAR thật HTTP 202, trễ 29 s** (2026-11-28).
   - Active Response → **N/A** (ADR-63: S5 chỉ là nguồn, không gọi AR).
6. **Còn thiếu / đề xuất**: (a) kiểm biên ngưỡng (14 vs 15 lần/60 s); (b) kiểm **âm tính**: nguồn ngoài WAN-sim
   (vd dc01) **không** được sinh 100201 (lý do rule giới hạn `srcip`).

---

## S6 — Truy cập vùng bị cấm

1. **Mục tiêu**: fw01 chặn kết nối vi phạm chính sách vùng → Wazuh **100202–100206** theo cặp vùng nguồn→đích.
2. **Tiền đề**: **profile `web`** (xem §0.1 — profile `ad` cho kết quả khác vì kali chạm thẳng Internal).
3. **Các bước**: `bash scenarios.sh s6` (`/dev/tcp` tới dc01 445/3389/88, wazuh01 1514/443, fw01-SOC 443).
4. **Kết quả mong đợi**: **100200** (lv3) gốc; **100202** (WAN→Internal) và **100203** (WAN→SOC) ở lv10.
   (100204–100206 cần nguồn DMZ/Internal, không sinh từ lần quét WAN này.) (Tiêu chí gốc **V-10**.) **Không AR**.
5. **Trạng thái**:
   - Phát hiện → **ĐÃ PASS**: smoke mock 3/3 (2026-11-25, 24 alert {100202,100203}/lần) + tới **SOAR thật HTTP 202**
     (2026-11-30, 24 alert).
   - Active Response → **N/A**.
6. **Còn thiếu / đề xuất**: (a) **100204/100205 (DMZ→Internal/SOC)** và **100206 (Internal→SOC)** — **CHƯA TEST**, cần
   sinh kết nối từ DMZ/Internal (vd từ web01) để bao phủ đủ ma trận.

---

## S7 — Brute force SMB vào AD

1. **Mục tiêu**: nhiều đăng nhập SMB thất bại (4625) trên dc01 → Wazuh **100301**, alert tới webhook; (tuỳ chọn) AR
   `netsh` chặn IP tấn công trên dc01.
2. **Tiền đề**: **profile `ad`** (dc01 bật, web01 tắt, kali `eth2` 10.10.30.66 bật); agent 002 `Active`; audit 4625 bật.
3. **Các bước**: `bash scenarios.sh s7` (`netexec smb <dc01> -u users -p pass --continue-on-success`; 5 user × 5 pass).
4. **Kết quả mong đợi**: **100301** (lv10) khi **≥ 8 lần 4625/120 s** (`frequency=8, timeframe=120, ignore=120`).
   AR (nếu SOAR gọi): `netsh` dc01 → 2 rule Windows Firewall In+Out + **100151**; hết 900 s → **100152**.
   (Tiêu chí gốc **V-22** ghi 100302→100303 *khoá tài khoản* — **đã đổi** 2026-11-26 thành **100301** đơn, **bỏ** rule khoá.)
5. **Trạng thái**:
   - Phát hiện → **ĐÃ PASS, nhưng lưu ý bằng chứng**: smoke 3/3 **chỉ ghi trong `docs/`** (morning.md, snapshots;
     2026-11-26 ~22:24–22:33Z), **không có file `evidence/raw/s7-*.txt`** thô như S1–S6; đã tới **SOAR thật HTTP 202**
     (2026-12-01, 100301).
   - Active Response (`netsh` dc01) → **CHỈ TEST API** (đo 2026-11-30/12-01 với IP test 10.10.30.250/251; chưa dùng IP
     tấn công thật của S7).
   - Four-Eyes → **CHƯA TEST** (TODO).
6. **Còn thiếu / đề xuất**: (a) lưu **file evidence thô** cho S7 (đối chiếu số liệu như S1–S6); (b) drill AR `netsh`
   bằng IP tấn công thật qua luồng SOAR; (c) xác nhận chủ ý **bỏ rule khoá tài khoản** so với spec gốc V-22.

---

## S8 — Leo thang đặc quyền AD (tạo user + Domain Admins)

1. **Mục tiêu**: tạo user AD (4720) và thêm vào nhóm đặc quyền (4728/4732/4756) → Wazuh **100305** và **100304** (lv12).
2. **Tiền đề**: **profile `ad`**; agent 002; audit 4720/4728/4732 bật; biến `S8_USER=it_admin S8_PASS=…`, `DOMAIN=CORP`.
3. **Các bước**: `bash scenarios.sh s8` (`net rpc user add` + `net rpc group addmem "Domain Admins"` + liệt kê thành viên).
4. **Kết quả mong đợi**: **100305** (lv10, eventID 4720) khi tạo user; **100304** (lv12) khi targetUserName ∈
   {Domain Admins, Enterprise Admins, Administrators, Schema Admins}. Không ngưỡng. **Không AR**.
   (Tiêu chí gốc **V-23**: 100305 + 100304 level 12 — khớp cài đặt.)
5. **Trạng thái**:
   - Phát hiện → **ĐÃ PASS (bằng chứng hạn chế)**: smoke 3/3 **chỉ ghi trong `docs/`** (morning.md, snapshots dc01;
     2026-11-26), **không có file `evidence/raw/s8-*.txt`** thô.
   - Tới SOAR thật → **CHƯA TEST** (TODO: không tìm thấy log 100304/100305 gửi SOAR thật như S1/S2/S5/S6/S7).
   - Active Response → **N/A** (S8 không trong `SOAR_EDR_RULE_IDS`).
6. **Còn thiếu / đề xuất**: (a) lưu **file evidence thô** cho S8; (b) xác minh 100304/100305 **tới SOAR thật**;
   (c) luôn chạy bước **dọn `soc_bd*`** (§0.3) sau test để tránh để lại user đặc quyền.

---

## Tổng hợp trạng thái

| KB | Tiêu chí gốc | Phát hiện | Tới SOAR thật | Active Response | Four-Eyes |
|---|---|---|---|---|---|
| S1 | V-03 | ✅ PASS (mock 3/3) | ✅ 202 (28/11) | ⚙️ chỉ API | ⬜ chưa |
| S2 | V-05 | ✅ PASS (mock 3/3) | ✅ 200 (28/11) | ⚙️ chỉ API | ⬜ chưa |
| S4 | V-05 | ✅ PASS (mock 3/3) | ⚠️ drill D bị mất | ⚙️ chỉ API | ⬜ chưa |
| S5 | V-09 | ✅ PASS (mock 3/3) | ✅ 202, 29 s (28/11) | — N/A | — N/A |
| S6 | V-10 | ✅ PASS (mock 3/3) | ✅ 202 (30/11) | — N/A | — N/A |
| S7 | V-22 (đã đổi) | ✅ PASS¹ | ✅ 202 (01/12) | ⚙️ chỉ API | ⬜ chưa |
| S8 | V-23 | ✅ PASS¹ | ⬜ chưa (TODO) | — N/A | — N/A |

¹ S7/S8: smoke 3/3 chỉ ghi trong `docs/`, **không có file `evidence/raw/` thô** như S1–S6.
**Chung — chưa kịch bản nào** có bằng chứng diễn tập **luồng duyệt người (Four-Eyes)** với đội SOAR (`docs/01-ky-thuat/scenarios/S*.md`).
