# Kết quả Kiểm thử & Đánh giá

> Tài liệu này gộp nội dung từ 5 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md -->

# Kế hoạch kiểm thử — SOC infra lab

> Tài liệu **mức kế hoạch**: mỗi kịch bản là một test case (mục tiêu, tiền đề, bước, kết quả mong đợi,
> trạng thái, việc còn thiếu). Chi tiết kỹ thuật từng kịch bản (payload, rule, AR) ở
> [`docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md`](scenarios/); kiến trúc & danh mục rule ở [`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md`](architecture.md);
> tiêu chí nghiệm thu gốc ở [`specs/001-soc-infra-lab/quickstart.md`](../specs/001-soc-infra-lab/quickstart.md)
> (mã `V-xx`). S3 đã cắt — không kiểm.
>
> **Nguyên tắc trạng thái**: lấy đúng mức đã phân loại trong `docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md`, **không nâng cấp**.
> - **ĐÃ PASS** = có bằng chứng chạy thật (log/timestamp trong `evidence/` hoặc `docs/`).
> - **CHỈ TEST API** = cơ chế chạy được ở mức gọi API/dry-run, **chưa** qua luồng thật đầy đủ.
> - **CHƯA TEST** = chỉ có rule/thiết kế, hoặc không tìm thấy bằng chứng (ghi TODO).

---

## 0. Môi trường test chung

### 0.1 Profile VM (không chạy tất cả cùng lúc)

Host chỉ ~13,7 GB RAM khả dụng → **một profile một lúc** (`docs/06-van-hanh/huong-dan-van-hanh.md`). Chọn profile khi bật lab:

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

> **Ảnh hưởng tới S6** (`docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md`): ở profile `ad`, kali chạm thẳng Internal (L2, không qua fw01) nên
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
  + disable sau khi test (đã làm 2026-12-01 13:16Z cho 4 user — `docs/phu-luc/snapshot-he-thong.md`). Không có AR tự dọn.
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
6. **Còn thiếu / đề xuất**: (a) **xác minh hoặc bác bỏ caveat false-positive 100103 "XSS=0"** — `docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md`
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
     `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-04). ⇒ **không tính là PASS end-to-end** với SOAR thật.
   - **Rủi ro mất alert khi restart đã KHẮC PHỤC (T109, 2026-12-07)**: xác nhận nguyên nhân từ log thật 03/12 (651/652
     có trong `alerts.json` nhưng **0 dòng** trong `integrations.log`), viết `scripts/wazuh01/safe-restart-manager.sh`
     (chỉ restart khi hàng đợi integratord rỗng) + `configure.sh` gọi guard này. **Kiểm chứng bằng mock SOAR chậm**
     (SOAR thật không có trong phiên): trước fix AR 651 **MẤT**; sau fix **trigger lại AR 3/3 tới đủ, 0 mất**; guard từ
     chối restart khi còn tồn đọng. Bằng chứng: `evidence/S4-fix/20261207-0814/`.
   - **Giao Wazuh → SOAR THẬT (endpoint Quang), lưu đúng ingress_id — VERIFIED 2026-12-07 (xác nhận 2 phía)**
     (`evidence/S4-fix/20261207-0856-real-soar/`, gồm `quang-confirmation.md`): kiểm config trỏ đúng SOAR thật
     (MOCK=0, mock không chạy), probe SOAR online (401, 0,5 s). Trigger lại AR **3 lần** → **3/3 alert 651 tới SOAR
     thật: HTTP 202 `ACCEPTED`, `durable:true`**, SOAR echo `event_id` + cấp `ingress_id` (`ing-953a592a…`,
     `ing-b62ee761…`, `ing-610f1d08…`); detection 100120 cũng 202 ACCEPTED. **Quang xác nhận**: khớp 3/3, cả 3 vào hàng
     đợi bền của SOAR đúng ingress_id, đúng thứ tự, `source_mode=live`, giờ vào 15:54:54–55 (+07) khớp giờ giao
     integrations.log. Đây là khâu giao từng **MẤT** ngày 03/12 (phạm vi fix T109) — nay **đã thông + xác nhận 2 phía**.
   - **SOAR XỬ LÝ 3 alert đó → CHỜ XÁC NHẬN THÊM (phía SOAR, hệ thống khác)**: Quang báo xử lý **bị chậm >11 phút** vì
     **một alert KHÁC** (vào 15:54:51, **không liên quan S4**, không liên quan fix T109) treo ở **đầu hàng đợi của SOAR**;
     sau đó hàng đợi SOAR đã trống. Đây là **vấn đề đang mở BÊN PHÍA SOAR** (repo khác), **KHÔNG** phải "fix soc-infra-lab
     chưa hoàn chỉnh" — hai hệ thống khác nhau: khâu của repo này (giao + không mất khi restart) đã xong. Trạng thái cuối
     3 alert + nguyên nhân treo đang được Quang điều tra.
   - **Vòng đầy đủ "SOAR tự ra lệnh AR + Four-Eyes" → ✅ ĐÃ CHỨNG MINH THẬT 2026-12-07** (`evidence/S4-fix/20261207-1437-four-eyes-full/`):
     trigger S4 (14:36:54) → detection 100120 → **Quang L2 duyệt → SOAR TỰ gọi `PUT /active-response` thật** (Claude KHÔNG mô phỏng)
     → `firewall-drop` áp **iptables THẬT** trên web01 (14:37:55: `INPUT`+`FORWARD` DROP 10.10.10.66) → **651** (id 1796654277.7167030);
     hết **timeout 900 s** tự gỡ → **iptables gỡ sạch** (14:52:56) → **652** (id 1796655177.7596962). Block→unblock = **đúng 900 s**.
     Cả 100120/651/652 giao SOAR HTTP 202. **Đây là lần đầu AR + Four-Eyes được diễn tập end-to-end thật** — chứng minh
     Four-Eyes KHÔNG chỉ dừng ở quyết định mà có cơ chế thực thi thật xuống agent.
   - **✅ KHÉP KÍN 2 PHÍA HOÀN TOÀN 2026-12-07** (Quang đối chiếu phía SOAR, `soar-side-confirmation.md`): L2 duyệt
     **14:37:53Z → web01 chạy firewall-drop 14:37:55Z (~2s sau khi duyệt)**, SOAR ghi 651 `APPLIED_REPORTED/executed:true`;
     **giữ đúng 900 s → gỡ đúng hạn** (652 `UNBLOCKED`). Bản ghi thực thi `rec-1796654217.6981921` (request `edr-dc4cfb20b97c`,
     approval `appr-e04db9c4c0`) gắn đúng detection 14:36:57Z. Mọi mốc thời gian 2 phía khớp. Không còn điểm chờ xác nhận.
   - Four-Eyes → **✅ ĐÃ TEST, KHÉP KÍN 2 PHÍA 2026-12-07** (mục trên). *(Đính chính cũ vẫn giữ: entry 04/12 chỉ là phân tích rủi ro, không phải bằng chứng; bằng chứng thật là lần 07/12 này.)*
6. **Còn thiếu / đề xuất**: (a) ~~drill AR lại sau khi xử lý rủi ro integratord~~ **đã khắc phục rủi ro integratord (T109)**;
   ~~còn lại drill AR end-to-end với SOAR thật khi SOAR online~~ **đã làm 2026-12-07 (3/3 tới SOAR thật, 202 ACCEPTED)**,
   còn lại Quang đối chiếu log SOAR + vòng Four-Eyes; (b) kiểm biên: brute force < 10 lần chỉ sinh 100119
   (lv3, không đẩy webhook).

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
   - **Chạy lại đầy đủ 2026-12-07 (V-22, SOAR thật endpoint Quang)** — `evidence/S7/20261207-1131/` (có raw
     `s7-alerts-indexer.json`): brute force SMB → **rule 100301 lv10** bắn lúc 11:31:13.237Z (24× 4625 cùng IP
     `win.eventdata.ipAddress=10.10.30.66` → **giải toả nghi vấn** trong 100300-ad.xml là 4625 SMB có populate
     ipAddress); chỉ **1** alert ≥ 10 (không FP). Giao **SOAR thật HTTP 202 `durable:true`** (~1 s),
     `ingress_id=ing-503287fdee064291`, `event_id==id`. ✅ **VERIFIED — Quang xác nhận PROCESSED 2026-12-07 18:31:37**
     (ing-503287fdee064291; webhook 202, xử lý **ngay lần đầu, không retry/DLQ**). Alert này chạy **chế độ dự phòng
     KHÔNG AI** do Gemini (Google) trả **503 (quá tải)** lúc đó — *giới hạn phụ thuộc dịch vụ ngoài, KHÔNG phải lỗi
     hệ thống SOC*. Mới ở mức **đề xuất** (BLOCK/điều tra), **chưa thực thi** xuống dc01 vì chờ **Four-Eyes** → **dc01 KHÔNG bị chặn**.
   - Phát hiện → **ĐÃ PASS, nhưng lưu ý bằng chứng (lần trước)**: smoke 3/3 **chỉ ghi trong `docs/`** (morning.md, snapshots;
     2026-11-26 ~22:24–22:33Z), **không có file `evidence/raw/s7-*.txt`** thô như S1–S6; đã tới **SOAR thật HTTP 202**
     (2026-12-01, 100301). *(Nay đã có evidence thô: mục trên.)*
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
   - **Chạy lại đầy đủ 2026-12-07 (V-23, SOAR thật endpoint Quang)** — `evidence/S8/20261207-1133/` (có raw
     `s8-alerts-indexer.json`): `net rpc` bằng `it_admin` → **100305 lv10** (tạo user `soc_bd063301`, 4720) +
     **100304 lv12** (thêm **Domain Admins**, 4728) bắn lúc 11:33:02Z, `targetUserName=Domain Admins` khớp neo
     `^Domain Admins$` → **không FP**. **Cả 2 giao SOAR thật HTTP 202 `durable:true`**:
     `ing-9a8aa85291f04878` (100305), `ing-7b49cadaf63e4bb3` (100304), `event_id==id`. ✅ **VERIFIED — Quang xác nhận
     PROCESSED 2026-12-07**: 100305 (tạo user) **18:33:14** (ing-9a8aa85291f04878), 100304 (Domain Admins) **18:33:21**
     (ing-7b49cadaf63e4bb3); webhook 202, xử lý **ngay lần đầu, không retry/DLQ**. **100305 chạy chế độ dự phòng KHÔNG AI**
     (Gemini 503 quá tải — *giới hạn dịch vụ ngoài, không phải lỗi hệ thống*); **100304 (Domain Admins) được phân tích AI
     đầy đủ**. Cả hai mới ở mức **đề xuất**, **chưa thực thi** xuống dc01 vì chờ **Four-Eyes** → **dc01 KHÔNG bị chặn**.
     (Để lại user `soc_bd063301` trong Domain Admins — cần dọn sau demo, xem evidence.)
   - Phát hiện → **ĐÃ PASS (bằng chứng hạn chế, lần trước)**: smoke 3/3 **chỉ ghi trong `docs/`** (morning.md, snapshots dc01;
     2026-11-26), **không có file `evidence/raw/s8-*.txt`** thô. *(Nay đã có evidence thô: mục trên.)*
   - Tới SOAR thật → **ĐÃ TEST 2026-12-07** (100304 + 100305 HTTP 202 durable — xem mục trên). *(Trước đó: chưa tìm thấy log.)*
   - Active Response → **N/A** (S8 không trong `SOAR_EDR_RULE_IDS`).
6. **Còn thiếu / đề xuất**: (a) lưu **file evidence thô** cho S8; (b) xác minh 100304/100305 **tới SOAR thật**;
   (c) luôn chạy bước **dọn `soc_bd*`** (§0.3) sau test để tránh để lại user đặc quyền.

---

## Tổng hợp trạng thái

| KB | Tiêu chí gốc | Phát hiện | Tới SOAR thật | Active Response | Four-Eyes |
|---|---|---|---|---|---|
| S1 | V-03 | ✅ PASS (mock 3/3) | ✅ 202 (28/11) | ⚙️ chỉ API | ⬜ chưa |
| S2 | V-05 | ✅ PASS (mock 3/3) | ✅ 200 (28/11) | ⚙️ chỉ API | ⬜ chưa |
| S4 | V-05 | ✅ PASS (mock 3/3) | ✅ 07/12 AR 651 3/3 tới SOAR thật (202 ACCEPTED) | ✅ **07/12 end-to-end THẬT**: SOAR tự gọi AR → iptables web01 block (651) → gỡ sau 900s (652); fix mất-alert (T109) | ✅ **07/12 khép kín 2 phía** — chặn ~2s sau L2 duyệt → gỡ đúng 900s; Quang xác nhận `APPLIED_REPORTED/executed:true` → `UNBLOCKED` (`…-1437-four-eyes-full`) |
| S5 | V-09 | ✅ PASS (mock 3/3) | ✅ 202, 29 s (28/11) | — N/A | — N/A |
| S6 | V-10 | ✅ PASS (mock 3/3) | ✅ 202 (30/11) | — N/A | — N/A |
| S7 | V-22 (đã đổi) | ✅ PASS (07/12 raw) | ✅ 202 durable 07/12 (100301) | ⚙️ chỉ API | ⬜ chưa |
| S8 | V-23 | ✅ PASS (07/12 raw) | ✅ 202 durable 07/12 (100305+100304) | — N/A | — N/A |

¹ S7/S8: trước 07/12 smoke chỉ ghi trong `docs/`; **nay đã có evidence thô** `evidence/S7/20261207-1131/`,
`evidence/S8/20261207-1133/` (V-22/V-23, SOAR thật) — ✅ Quang xác nhận **PROCESSED 3/3** (2026-12-07, không retry/DLQ).
**Four-Eyes**: **S4 đã diễn tập end-to-end thật, KHÉP KÍN 2 PHÍA 2026-12-07** (SOAR tự ra lệnh AR sau L2 duyệt → iptables web01 block 651 → gỡ 900s → 652; Quang đối chiếu phía SOAR xác nhận `APPLIED_REPORTED/executed:true` → `UNBLOCKED`, chặn ~2s sau duyệt, gỡ đúng hạn; `evidence/S4-fix/20261207-1437-four-eyes-full/`). Các kịch bản còn lại (S1/S2 có AR) **chưa** diễn tập Four-Eyes.


---

<!-- Nguồn gốc: docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md -->

# Test Report (tổng hợp kết quả kiểm thử 7 kịch bản)

**Vai trò tài liệu**: Test Lead. **Nguồn**: `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`, `docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md` §5
("Trạng thái kiểm thử thực tế"), `docs/phu-luc/interface-tich-hop-soar.md`. Đây là tài liệu **kết quả**, bổ sung cho
`test-plan.md` (kế hoạch) — không lặp lại bước test, chỉ tổng hợp pass/fail và bằng chứng.

## 1. Bảng tổng hợp theo kịch bản

| Kịch bản | Phát hiện (mock 3/3) | Phát hiện (SOAR thật, HTTP 2xx) | Active Response | Four-Eyes (duyệt người) |
|---|---|---|---|---|
| S1 (SQLi) | ✅ 2026-11-25, 3/3 (48 alert/lần) | ✅ 2026-11-28, HTTP 202, trễ ~4–10s | ⚠️ chỉ mức API, chưa diễn tập qua SOAR | ❌ TODO — không tìm thấy bằng chứng |
| S2 (XSS) | ✅ 2026-11-25, 3/3 (32 alert/lần) | ✅ 2026-11-28, HTTP 202 | ⚠️ chỉ mức API | ❌ TODO |
| S4 (brute force) | ✅ 2026-11-25, 3/3 (1 alert/lần) | ⚠️ diễn tập D 03/12: AR kích hoạt thật (651/652) nhưng **4 alert AR bị MẤT**, không tới SOAR (hàng đợi integratord tồn đọng + restart manager). **Rủi ro restart đã FIX 2026-12-07 (T109)**: kiểm chứng bằng mock SOAR chậm (trigger lại AR 3/3 tới đủ, 0 mất). **Giao tới SOAR THẬT xác nhận 2 phía 07/12**: 3/3 alert 651 HTTP 202 ACCEPTED/durable, Quang xác nhận vào hàng đợi bền đúng ingress_id (`evidence/S4-fix/20261207-0856-real-soar/`, `quang-confirmation.md`). SOAR **xử lý** 3 alert: chờ xác nhận thêm (chậm >11′ do 1 alert khác không liên quan S4 treo đầu hàng đợi SOAR — vấn đề mở phía SOAR, không phải fix T109) | ✅ giao tới SOAR thật OK (3/3, 202, xác nhận 2 phía); **07/12 end-to-end THẬT**: SOAR tự gọi AR → **iptables web01 block (651) → gỡ sau 900s (652)**; cơ chế mất-alert đã chặn (T109) | ✅ **07/12 ĐÃ TEST, KHÉP KÍN 2 PHÍA** — chặn ~2s sau L2 duyệt → gỡ đúng 900s; Quang xác nhận `APPLIED_REPORTED` → `UNBLOCKED` (`…20261207-1437-four-eyes-full`, `soar-side-confirmation.md`) |
| S5 (port scan) | ✅ 2026-11-25, 3/3 (1 alert/lần) | ✅ 2026-11-28, HTTP 202, trễ 29s | N/A (không có AR) | N/A |
| S6 (zoning violation) | ✅ 2026-11-25, 3/3 (24 alert/lần) | ✅ 2026-11-30, 24 alert → HTTP 202 (profile `web`) | N/A | N/A |
| S7 (SMB brute force) | ✅ **07/12 có raw** `evidence/S7/20261207-1131/` — 100301 lv10, 24× 4625 cùng IP | ✅ 2026-12-07, HTTP 202 `durable:true`, **Quang VERIFIED PROCESSED 18:31:37** (`ing-503287fdee064291`, không retry/DLQ; dự phòng không-AI do Gemini 503) | ⚠️ chỉ mức API (IP test, chưa IP tấn công thật qua SOAR) | ❌ TODO (đề xuất BLOCK, chưa thực thi) |
| S8 (privilege escalation AD) | ✅ **07/12 có raw** `evidence/S8/20261207-1133/` — 100305+100304(lv12), không FP | ✅ 2026-12-07, HTTP 202 `durable:true`, **Quang VERIFIED PROCESSED**: 100305 18:33:14 (`ing-9a8aa85291f04878`, dự phòng không-AI), 100304 18:33:21 (`ing-7b49cadaf63e4bb3`, **AI đầy đủ**) | N/A (không có AR) | N/A |

**Chú giải**: ✅ = có bằng chứng đầy đủ; ⚠️ = có bằng chứng một phần hoặc phát hiện vấn đề; ❌ = không có bằng
chứng (TODO thật, không suy diễn).

## 2. Tỷ lệ đạt theo tiêu chí

- **Phát hiện cơ bản (rule bắn đúng)**: 7/7 kịch bản ✅ — đây là tiêu chí lõi của đồ án phần hạ tầng.
- **Webhook tới SOAR thật thành công**: 6/7 (S8 thiếu bằng chứng).
- **Push S1 → SOAR + độ trễ (V-31, SC-011)**: ✅ **ĐẠT 2026-12-07** (T088, `evidence/C1/20261207-0930/push-compare.md`)
  — S1 SQLi (rule 100101) → webhook SOAR thật **38 s (≤ 60 s)**, HTTP 202 (SOAR xử lý 1 request 561 ms; phần dư là chờ
  hàng đợi giao tuần tự). **Đối chiếu trường (V-32)**: phía mình lấy đủ 5 trường từ Indexer; SOAR xác nhận `id`
  (echo `event_id`==id, `ingress_id=ing-8da9fb94139c4bbc`), 4 trường còn lại **chờ Quang đối chiếu**. 100401 thuộc
  T086 (DEFERRED). (Phép lặp SC-011 ≥95% = T089 DEFERRED.)
- **Pull đối soát qua Indexer (C1, V-30)**: ✅ **ĐẠT 2026-12-07** (T087, `evidence/C1/20261207-0920/pull.txt`) — tài khoản
  `soar` (role soar_read) đọc `wazuh-alerts-*` với `--cacert root-ca.pem` → HTTP 200, `ssl_verify_result=0`; đối chứng
  âm không `--cacert`/không `-k` → thất bại (exit 60) ⇒ xác thực chứng chỉ thật, không `-k`. ⛔ `verify-logsource L7/L8/L9`
  và rule 100406/SC-013 **chưa làm được** (phụ thuộc T040/T082/T083 DEFERRED — chi tiết trong `pull.txt`).
- **Tỉ lệ chặn WAF theo lớp (V-06, SC-004)**: ⚠️ **MỘT PHẦN 2026-12-07** (T058, `evidence/V-06/20261207-1547/ratio.md`) —
  CRS 3.3.2, PL1, chế độ block, 20 payload/lớp: **SQLi 20/20 (100%)**, **XSS 19/20 (95%)**, **LFI 20/20 (100%)** đạt ≥90%;
  **RCE/command-injection 17/20 (85%) KHÔNG đạt** (lọt 3 token lệnh rất ngắn `` `id` ``, `| id`, `& dir` — hạn chế CRS ở
  PL1, cần PL≥2 để bắt chắc). Tổng 76/80 = 95% payload bị chặn. **Quyết định (chốt 2026-12-07): chủ đồ án giữ `paranoia_level=1`,
  chấp nhận RCE 85% như giới hạn đã biết** (nâng PL2 phải chạy lại hồi quy FP — loại; **cấu hình WAF không đổi**); chi tiết + đánh đổi trong `ratio.md`.
- **Active Response diễn tập thật thành công end-to-end qua SOAR** (đủ vòng: SOAR nhận detection → SOAR ra lệnh AR →
  AR thực thi → người duyệt): vẫn 0/3 kịch bản (S1, S4, S7). **Cập nhật 07/12**: với S4, **khâu giao alert kết quả AR
  (651) tới SOAR thật đã thông** — trigger lại AR 3 lần, 3/3 HTTP 202 ACCEPTED/durable (khâu từng mất ngày 03/12 nay
  đã vá + xác nhận với SOAR thật, `evidence/S4-fix/20261207-0856-real-soar/`); **vòng đầy đủ "SOAR tự ra lệnh AR" đã
  đóng với S4 ngày 07/12** (xem Four-Eyes dưới).
- **Four-Eyes (duyệt người trước khi AR hành động)**: **S4 đã có bằng chứng end-to-end thật 2026-12-07**
  (`evidence/S4-fix/20261207-1437-four-eyes-full/`): SOAR của Quang tự gọi AR sau L2 duyệt → iptables web01 block (651)
  → gỡ sau đúng 900 s (652). Các kịch bản AR còn lại (S1/S2) **chưa** diễn tập — thu hẹp so với "0/4" trước đây, còn lại là khoảng trống đã biết (R-AR1–R-AR5).

## 3. Lỗi phát hiện qua test → đã vá (tham chiếu `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`)

- Rule 100103 (S2): FP do match tự do — vá 06/12/2026.
- Rule 100304 (S8): FP do regex không anchor — vá 07/12/2026.
- Webhook S7: lỗi định dạng HMAC V2 (401) — vá, giao bù.
- "Bug" log_format cho 651/652 (03/12): **chẩn đoán sai**, tự đính chính 04/12, đã revert — ghi nhận như bài
  học quy trình, không phải lỗi hệ thống thật.

## 4. Kết luận

Hệ thống đạt mục tiêu lõi (phát hiện 7/7 kịch bản, webhook tới SOAR phần lớn thành công). Tầng **Active Response
end-to-end + Four-Eyes** — trước đây là khoảng trống lớn nhất — nay **đã được diễn tập trọn vẹn thật với S4 ngày
2026-12-07**: tấn công thật → SOAR nhận → **L2 duyệt (Four-Eyes)** → **SOAR tự ra lệnh AR** → **AR thực thi thật
trên web01 (iptables block 651 → gỡ sau 900 s 652)** — **khép kín 2 phía** (Quang đối chiếu phía SOAR:
`APPLIED_REPORTED/executed:true` → `UNBLOCKED`, chặn ~2s sau khi L2 duyệt, gỡ đúng hạn;
`evidence/S4-fix/20261207-1437-four-eyes-full/`, `soar-side-confirmation.md`). Các kịch bản
AR còn lại (S1/S2) chưa diễn tập Four-Eyes — giới hạn còn lại, ghi nhận công khai trong
`docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md`, không che giấu trong báo cáo.


---

<!-- Nguồn gốc: docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md -->

# Defect / Bug Log

**Vai trò tài liệu**: QA Lead. **Nguồn**: `docs/03-phan-tich-thiet-ke/thiet-ke-chi-tiet-he-thong.md` §4.3–4.4 (chi tiết kỹ thuật), `docs/phu-luc/nhat-ky-quyet-dinh.md`
(ADR theo ngày), `docs/phu-luc/interface-tich-hop-soar.md`. Log này tổng hợp theo định dạng bug-tracker (ID, mức độ, trạng
thái) để tiện tra cứu; chi tiết kỹ thuật đầy đủ nằm ở các file nguồn, không chép lại.

| Bug ID | Phát hiện | Thành phần | Mô tả ngắn | Mức độ | Nguyên nhân gốc | Fix | Trạng thái |
|---|---|---|---|---|---|---|---|
| BUG-01 | 2026-12-05/06 (kiểm thử S2) | Rule 100103 | `<match>XSS</match>` khớp tự do → 25 false positive trên log không phải XSS thật | Trung bình (gây nhiễu alert, không phải bỏ sót) | Match string tự do trên `full_log`, không neo theo rule CRS cụ thể | Đổi `<match>id "941</match>` (neo theo nhóm rule CRS 941xxx XSS). FP 25→9→3 | ✅ Đã đóng 2026-12-06 |
| BUG-02 | 2026-12-07 (kiểm thử S8) | Rule 100304 | Regex nhóm đặc quyền không anchor → khớp nhầm chuỗi con trong ngữ cảnh khác | Trung bình | `Domain Admins\|Enterprise Admins\|Administrators\|Schema Admins` không có `^...$` | Anchor đầy đủ `^Domain Admins$\|^Enterprise Admins$\|^Administrators$\|^Schema Admins$` | ✅ Đã đóng 2026-12-07 |
| BUG-03 | 2026-12-01 (W-05, kiểm thử S7) | Webhook HMAC | Alert S7 100301 (`1796131264.1295105`) bị SOAR từ chối 401 `invalid webhook HMAC v2 signature` | Thấp (1 alert, có giao bù) | Bản đầu gửi chữ ký V2 sai định dạng (không phải hex trần) | Sửa sang hex trần | ✅ Đã đóng (xem `docs/phu-luc/interface-tich-hop-soar.md`) |
| BUG-04 (đã bác bỏ) | 2026-12-03 (drill D) | Rule 651/652 | Chẩn đoán ban đầu: "log_format sai (syslog thay vì json) làm mất alert AR" | — (chẩn đoán sai, không phải bug thật) | **Không có nguyên nhân** — bằng chứng alert 651/652 vẫn bắn đúng với `log_format=syslog` | Revert sửa đổi `configure.sh` section 1c (commit 08d06dc) | ⚠️ Đã bác bỏ 2026-12-04 — xem `docs/phu-luc/nhat-ky-quyet-dinh.md` để tránh lặp lại sai lầm chẩn đoán |
| BUG-05 | 2026-12-03 (drill D) | integratord / wazuh-manager | 4 alert AR (651/652 của diễn tập D) bị mất hoàn toàn — không có dòng nào trong `integrations.log` | **Cao** (mất alert, không có cảnh báo lỗi) | Hàng đợi integratord tồn đọng ~2 giờ (616 alert S2 dồn lại) bị cắt ngang bởi nhiều lần restart wazuh-manager trong lúc chẩn đoán BUG-04 | **Chưa sửa code** — chỉ ghi nhận quy trình: kiểm `integrations.log` trước khi restart manager | ⚠️ Mở — rủi ro vận hành còn tồn (R-OPS1/2, `risk-register.md`) |
| BUG-06 | 2026-12-02 | Đồng hồ fw01 | Host ngủ → VM tắt cứng → đồng hồ fw01 lệch −20,57h sau khi bật lại | Trung bình (ảnh hưởng đối chiếu timestamp alert) | OPNsense chỉ có NTP nguồn nội bộ (`127.127.1.0`), không tự sửa khi lệch lớn | Chỉnh tay qua SSH (`date -u -f %s`), không sửa `lab-up.ps1`/`lab-netcheck`, không đổi power setting host | ✅ Xử lý xong, có runbook `docs/06-van-hanh/huong-dan-van-hanh.md`; **không phải bug code**, là sự cố vận hành ngoài kịch bản |

## Thống kê

- Tổng: 6 mục (5 bug thật + 1 chẩn đoán bị bác bỏ).
- Đã đóng hoàn toàn: 4 (BUG-01, 02, 03, 06).
- Còn mở (rủi ro vận hành chưa sửa code): 1 (BUG-05).
- Bác bỏ (ghi lại để học quy trình, không phải bug thật): 1 (BUG-04).


---

<!-- Nguồn gốc: docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md -->

# Security Test (Vulnerability / Pentest / SAST-DAST)

**Vai trò tài liệu**: Security Tester. Lưu ý quan trọng: bản chất đồ án này **chính là** một bài tập mô phỏng
tấn công có kiểm soát (7 kịch bản S1/S2/S4–S8 từ kali01 nhắm vào web01/dc01), nên phần lớn nội dung "security
test" nằm ở `docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md` + `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`/`docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md` chứ không phải một hoạt
động tách biệt. Tài liệu này tổng hợp góc nhìn chuyên biệt "kiểm thử bảo mật" cho đầy đủ danh mục Phase 5.

## 1. Pentest thủ công (đã thực hiện, = 7 kịch bản chính)

| Kỹ thuật | Công cụ | Mục tiêu | Kết quả | Tham chiếu |
|---|---|---|---|---|
| SQL Injection (S1) | thủ công qua DVWA | web01 | WAF chặn (CRS 942xxx), rule 100101 bắn | `scenarios/S1.md` |
| XSS (S2) | thủ công qua DVWA | web01 | WAF chặn (CRS 941xxx), rule 100103 bắn (sau khi vá FP) | `scenarios/S2.md` |
| Brute force login (S4) | script lặp POST `/login.php` | web01 | Rule 100120 bắn ở ngưỡng ≥10/60s, AR firewall-drop (mức API) | `scenarios/S4.md` |
| Port scan (S5) | nmap/tương đương từ kali01 | fw01 (WAN-sim) | Rule 100201 bắn ở ngưỡng ≥15 block/60s | `scenarios/S5.md` |
| Zoning violation probe (S6) | kết nối thử liên-vùng | fw01 | Rule 100202–100206 bắn đúng theo hướng vi phạm | `scenarios/S6.md` |
| SMB brute force (S7) | thử đăng nhập lặp | dc01 | Rule 100301 bắn ở ngưỡng ≥8 lần 4625/120s, AR netsh (mức API) | `scenarios/S7.md` |
| Privilege escalation AD (S8) | `net rpc` thêm Domain Admins | dc01 | Rule 100304 bắn (sau vá anchor regex), 100305 xác nhận không bug | `scenarios/S8.md` |

## 2. SAST/DAST — KHÔNG áp dụng theo nghĩa cổ điển

Repo `soc-infra-lab` không có mã nguồn ứng dụng tự viết lớn để chạy SAST (phần lớn là script cấu hình hạ tầng
PowerShell/Bash, không phải codebase ứng dụng web/service). DVWA (mục tiêu tấn công) **vốn cố ý có lỗ hổng** —
chạy SAST trên đó không có ý nghĩa (không phải mã của nhóm, lỗ hổng là chủ đích). Script PowerShell/Bash tự
viết không qua SAST tool tự động; kiểm tra chủ yếu bằng runbook xác minh thủ công (`docs/06-van-hanh/huong-dan-van-hanh.md`) và test
`tests/host/` (ví dụ `test_socwebhook_tls.py` — có thể coi là test bảo mật TLS tự động, xem mục 3).

## 3. Kiểm thử bảo mật tự động đã có

| Kiểm thử | Công cụ | Mục tiêu | Kết quả |
|---|---|---|---|
| TLS webhook (SAN, CA, verify) | `tests/host/test_socwebhook_tls.py` | `custom-socwebhook.py` | Xác nhận không tắt verify, kiểm SAN đúng |
| Rò rỉ bí mật trong lịch sử git | gitleaks (T103) | toàn bộ lịch sử commit | Phát hiện IP/tên tailnet thật trong commit cũ → thay placeholder ở bản hiện tại (`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-28) |
| Egress kiểm soát | `egress-check.sh` | wazuh01 | PASS — chỉ tailnet 443 ra ngoài |

## 4. Giới hạn (ghi rõ, không phóng đại)

- Không chạy công cụ pentest tự động chuyên dụng (Burp Suite Pro, Nessus, OpenVAS) — mọi khai thác đều thủ
  công/script tự viết theo kịch bản đã định nghĩa trước (không phải pentest "mù" khám phá lỗ hổng chưa biết).
- Không kiểm thử bảo mật cho chính OPNsense/Wazuh (giả định các sản phẩm third-party này đã được nhà cung cấp
  kiểm thử) — phạm vi chỉ là cấu hình và rule tuỳ biến của nhóm.
- R-WAF-1 **thu hẹp 2026-12-07**: fail-closed ĐÃ kiểm (T059/V-08 ✅), tỉ lệ chặn CRS ĐÃ đo (T058/V-06: 3/4 lớp ≥90%,
  **RCE 85% < 90%** — ghi nhận, chưa nâng PL); còn lại **detect-only (T056/V-04)** chưa chạy. SC-004 đạt một phần.


---

<!-- Nguồn gốc: docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md -->

# Performance / Load Test

**Vai trò tài liệu**: Performance Tester. **Nguồn**: `docs/phu-luc/nhat-ky-quyet-dinh.md` (entry 2026-12-04, đo thật từ
`integrations.log`), `docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md`, `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`. Lab không có kế hoạch load-test chính thức
từ đầu (không nằm trong `spec.md` Success Criteria) — dữ liệu hiệu năng dưới đây là **đo được như tác dụng phụ**
của một đợt tấn công thật (S2 sinh lượng alert lớn), không phải load test có chủ đích thiết kế trước.

## 1. Số liệu đo được (đợt tấn công 03/12/2026, 17:00–17:30Z)

| Chỉ số | Giá trị | Nguồn |
|---|---|---|
| Số alert vượt ngưỡng webhook (level ≥10) trong 30 phút | **616 alert** | `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-04 |
| Thời gian gửi webhook mỗi alert | ~12,5 s (lần 1 **luôn** timeout ~10s, retry 2s → lần 2 HTTP 200 trong 50–800ms) | như trên |
| Độ trễ tích luỹ hàng đợi | ~60 phút (tại 18:04:59Z mới gửi alert sinh lúc 17:18:33Z) | như trên |
| Thông lượng xử lý thực tế của integratord | Tuần tự (1 alert/lần, không song song) → ~2 giờ để xử lý hết 616 alert | như trên |

## 2. Độ trễ phát hiện→SOAR (các lần đo riêng lẻ, điều kiện hàng đợi rỗng)

| Kịch bản | Trễ tấn công → HTTP 2xx |
|---|---|
| S1 | ~4–10 s |
| S5 | ~29 s |
| S2/S6/S7 | không đo trễ chi tiết riêng, nhưng cùng ngày 28/11 xác nhận HTTP 200 (không còn 500 liên tục) |

## 3. Phát hiện quan trọng từ số liệu

- **integratord là điểm nghẽn thông lượng**: xử lý tuần tự, không có hàng đợi song song/batch — khi lượng
  alert tăng đột biến (616 alert/30 phút, tương đương ~20 alert/phút), độ trễ tích luỹ tăng tuyến tính và có
  thể đạt hàng chục phút đến hàng giờ.
- **Lần gửi đầu tiên luôn timeout ~10s** trước khi retry thành công — nghi vấn xử lý đồng bộ phía SOAR > 10s
  hoặc khử trùng lặp dựa trên `X-SOC-Alert-Id` (chưa xác minh từ phía lab, ghi trong `docs/phu-luc/nhat-ky-quyet-dinh.md`).
- **Rủi ro mất dữ liệu khi quá tải**: nếu `wazuh-manager` restart trong lúc hàng đợi tồn đọng, alert chưa gửi
  bị mất hoàn toàn, không có cơ chế retry/persist-to-disk (xem BUG-05, `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`).

## 4. Giới hạn / không áp dụng

- Không có load test có chủ đích (ví dụ dùng `hey`/`locust`/`ab` để sinh traffic kiểm soát số lượng request cố
  định) — số liệu trên đến từ 1 đợt tấn công S2 thật, không lặp lại nhiều lần để lấy trung bình thống kê.
- Không đo hiệu năng Wazuh Indexer (OpenSearch) dưới tải truy vấn dashboard đồng thời — ngoài phạm vi đồ án.
- Không có ngưỡng SLA hiệu năng chính thức được định nghĩa trước trong `spec.md`/NFR — số liệu ở đây mang tính
  mô tả ("đo được gì"), không phải "đạt/không đạt" so với mục tiêu đã cam kết.
