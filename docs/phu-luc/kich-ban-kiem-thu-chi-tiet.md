# Phụ lục C — Chi tiết 7 Kịch bản Kiểm thử (S1–S8)

> Tài liệu này gộp nội dung từ 7 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md -->

# S1 — SQL injection vào DVWA

> Rule ID tham chiếu: [docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md §4.2](../architecture.md). Dữ liệu lấy từ
> `tests/kali01/scenarios.sh`, `configs/wazuh/rules/100100-web.xml`, `evidence/raw/`, `docs/phu-luc/nhat-ky-quyet-dinh.md`.

## 1. Mô tả

- **Loại tấn công**: SQL injection (SQLi) qua tham số `id` của trang DVWA `vulnerabilities/sqli/`.
- **Nguồn → đích**: kali01 (WAN-sim, 10.10.10.66) → web01 (DMZ, 10.10.20.10), cổng HTTP 80.
- **Mục tiêu giám sát**: WAF **Apache mod_security2 + OWASP CRS 3.3.2** (sau Nginx :80) trên web01;
  **agent Wazuh id 001**, nguồn log Apache `error.log` (dòng ModSecurity).

## 2. Cách kích hoạt (`tests/kali01/scenarios.sh s1`)

```bash
# 4 payload qua curl GET
for q in "1' OR '1'='1" "1' UNION SELECT user,password FROM users-- -" "1 AND 1=1-- -" "1' AND SLEEP(1)-- -"; do
  curl -s -m 10 -o /dev/null -w '%{http_code}' -G --data-urlencode "id=$q" --data-urlencode Submit=Submit \
    "http://$WEB/vulnerabilities/sqli/"
done
# + sqlmap (nếu có), giới hạn: --level 1 --risk 1 --technique=B
sqlmap -u "http://$WEB/vulnerabilities/sqli/?id=1&Submit=Submit" --batch --level 1 --risk 1 --technique=B --threads 2 --flush-session
```
(`$WEB` mặc định `10.10.20.10`.)

## 3. Rule phát hiện

| Rule | Level | Ý nghĩa | Rule cha |
|---|---|---|---|
| **100101** | 10 | SQLi bị WAF phát hiện (`<match>SQL Injection</match>`, CRS 942xxx) | 30401 (modsecurity) |
| **100110** | 10 | WAF chặn request (ModSecurity 403) — đi kèm khi bị chặn | 30411 |

Không có ngưỡng frequency/timeframe (bắn theo từng request khớp).

## 4. Active Response

- Có — nhưng **do SOAR gọi API**, không tự kích hoạt. ADR-63 (2026-12-03) đưa **100101** vào
  `SOAR_EDR_RULE_IDS`.
- Lệnh: `firewall-drop` trên **web01 (agent 001)** — iptables `INPUT`+`FORWARD -s <IP>/32 -j DROP`.
- **Timeout 900 s** (tự gỡ). Rule xác nhận: **651** (chặn) / **652** (gỡ); lỗi srcip → **100150**.
  Chi tiết: `specs/001-soc-infra-lab/contracts/active-response-api.md`.

## 5. Trạng thái kiểm thử thực tế

- **Phát hiện — smoke tới mock 3/3** (2026-11-25, `evidence/raw/s1-s2-s4-x3-20261125.txt`): lần 1
  20:33:29Z, lần 2 20:34:07Z, lần 3 20:34:44Z — mỗi lần 48 alert thuộc {100101, 100110} tới mock receiver.
- **Phát hiện — tới SOAR thật (HTTP 202)**: 2026-11-28
  (`evidence/raw/soar-latency-s1-live-20261128.txt`, `...-after-key-...`). Ví dụ (live 14:22Z): 100101
  `#1 14:22:31 202`, 100110 `#1 14:22:32 202`, 100103 `#1 14:22:33 202`; trễ tấn công→2xx ~4–10 s.
  CHANGELOG 2026-11-28: "S1/S2/S5 → 200 (lần đầu 500, retry 200)".
- **Active Response — chỉ mức API** (cơ chế `firewall-drop` đo 2026-11-29/30, contract §4). **Chưa** diễn
  tập AR riêng cho payload S1 qua luồng SOAR.
- **Four-Eyes (duyệt người) — TODO: cần bổ sung, không tìm thấy nguồn trong repo.** Không có tài liệu/
  bằng chứng nào trong repo về luồng duyệt hai người với đội SOAR cho S1.

## 6. Ghi chú đặc biệt

- `100101` khớp chuỗi `SQL Injection` trong message ModSecurity (CRS 942xxx); `sqlmap` dùng `--technique=B`
  (boolean-based) để tránh phụ thuộc kết quả injectable.


---

<!-- Nguồn gốc: docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md -->

# S2 — XSS (phản xạ + lưu trữ) vào DVWA

> Rule ID tham chiếu: [docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md §4.2](../architecture.md). Dữ liệu lấy từ
> `tests/kali01/scenarios.sh`, `configs/wazuh/rules/100100-web.xml`, `evidence/raw/`, `docs/phu-luc/nhat-ky-quyet-dinh.md`.

## 1. Mô tả

- **Loại tấn công**: Cross-Site Scripting — phản xạ (`vulnerabilities/xss_r/`) và lưu trữ
  (`vulnerabilities/xss_s/`) trên DVWA.
- **Nguồn → đích**: kali01 (WAN-sim, 10.10.10.66) → web01 (DMZ, 10.10.20.10), HTTP 80.
- **Mục tiêu giám sát**: WAF Apache mod_security2 + OWASP CRS 3.3.2; agent Wazuh id 001 (Apache `error.log`).

## 2. Cách kích hoạt (`tests/kali01/scenarios.sh s2`)

```bash
for p in "<script>alert(1)</script>" "<img src=x onerror=alert(document.cookie)>" "<svg/onload=alert('xss')>"; do
  # XSS phản xạ
  curl -s -m 10 -o /dev/null -w '%{http_code}' -G --data-urlencode "name=$p" "http://$WEB/vulnerabilities/xss_r/"
  # XSS lưu trữ (guestbook)
  curl -s -m 10 -o /dev/null -w '%{http_code}' --data-urlencode "txtName=soc" --data-urlencode "mtxMessage=$p" \
    --data-urlencode "btnSign=Sign Guestbook" "http://$WEB/vulnerabilities/xss_s/"
done
```

## 3. Rule phát hiện

| Rule | Level | Ý nghĩa | Rule cha |
|---|---|---|---|
| **100103** | 10 | XSS bị WAF phát hiện (`<match>XSS</match>`, CRS 941xxx) | 30401 (modsecurity) |
| **100110** | 10 | WAF chặn request (ModSecurity 403) — đi kèm khi bị chặn | 30411 |

Không có ngưỡng frequency/timeframe.

## 4. Active Response

- Có — do SOAR gọi API. ADR-63 (2026-12-03) đưa **100103** (và 100110) vào `SOAR_EDR_RULE_IDS`.
- Lệnh: `firewall-drop` trên **web01 (agent 001)**, timeout **900 s**. Rule xác nhận **651/652**; lỗi srcip → **100150**.

## 5. Trạng thái kiểm thử thực tế

- **Phát hiện — smoke tới mock 3/3** (2026-11-25, `evidence/raw/s1-s2-s4-x3-20261125.txt`): lần 1 20:35:11Z,
  lần 2 20:35:47Z, lần 3 20:36:23Z — mỗi lần 32 alert {100103} tới mock.
- **Phát hiện — tới SOAR thật (HTTP 202)**: CHANGELOG 2026-11-28 ghi "S1/S2/S5 → 200"; alert 100103 cũng thấy
  trong log gửi SOAR thật ngày 28/11 (`evidence/raw/soar-latency-s1-live-20261128.txt`, vd
  `1795875748.387155 100103 … 202`).
- **Active Response — chỉ mức API** (cơ chế `firewall-drop`, contract §4). Chưa diễn tập AR riêng cho S2.
- **Four-Eyes (duyệt người) — TODO: cần bổ sung, không tìm thấy nguồn trong repo.**

## 6. Ghi chú đặc biệt

> **Caveat false-positive 100103 ("XSS=0") — TODO: cần bổ sung, KHÔNG tìm thấy nguồn trong repo.**
> Người giao việc nhắc rằng 100103 từng báo dương tính giả do match nhầm chuỗi `XSS=0` trong điểm anomaly
> của CRS. **Không có tài liệu, decision hay evidence nào trong repo xác nhận** sự cố này (đã tìm
> `false-pos`, `dương tính giả`, `XSS=0`, `match nhầm`). Về kỹ thuật, rule 100103 hiện khớp chuỗi literal
> `XSS` (`<match>XSS</match>`) trên alert cha 30401 — **trên lý thuyết** một dòng CRS chứa `XSS=0` có thể bị
> khớp, nhưng điều này **chưa được quan sát/ghi nhận** trong repo. Cần bổ sung bằng chứng trước khi khẳng định.


---

<!-- Nguồn gốc: docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md -->

# S4 — Brute force đăng nhập DVWA

> Rule ID tham chiếu: [docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md §4.2](../architecture.md). Dữ liệu lấy từ
> `tests/kali01/scenarios.sh`, `configs/wazuh/rules/100100-web.xml`, `evidence/raw/`, `docs/phu-luc/nhat-ky-quyet-dinh.md`,
> `specs/001-soc-infra-lab/contracts/active-response-api.md`.

## 1. Mô tả

- **Loại tấn công**: brute force form đăng nhập (`/login.php`) của DVWA bằng nhiều cặp user/mật khẩu.
- **Nguồn → đích**: kali01 (WAN-sim, 10.10.10.66) → web01 (DMZ, 10.10.20.10), HTTP 80.
- **Mục tiêu giám sát**: agent Wazuh id 001 trên web01, nguồn log Nginx `access.log` (POST `/login.php`).

## 2. Cách kích hoạt (`tests/kali01/scenarios.sh s4`)

```bash
printf '%s\n' admin root user test dvwa > /tmp/soc-users.txt
printf '%s\n' 123456 password admin letmein qwerty abc123 dragon monkey iloveyou 111111 > /tmp/soc-pass.txt
hydra -L /tmp/soc-users.txt -P /tmp/soc-pass.txt -t 4 -I "$WEB" http-post-form \
  "/login.php:username=^USER^&password=^PASS^&Login=Login:Login failed"
# Nếu không có hydra: 30 lần curl POST /login.php sai mật khẩu
```

## 3. Rule phát hiện

| Rule | Level | Ngưỡng | Ý nghĩa | Rule cha |
|---|---|---|---|---|
| **100119** | 3 | — | một POST `/login.php` (đơn lẻ) | accesslog |
| **100120** | 10 | `frequency=10`, `timeframe=60`, `ignore=60`, `same_source_ip` | ≥ 10 POST `/login.php` từ cùng IP trong 60 s | 100119 |

## 4. Active Response

- Có — do SOAR gọi API. ADR-63 (2026-12-03) đưa **100120** vào `SOAR_EDR_RULE_IDS` (S4 là một trong hai
  kịch bản AR gốc, cùng S7).
- Lệnh: `firewall-drop` trên **web01 (agent 001)**, timeout **900 s**. Rule xác nhận: **651** (chặn) /
  **652** (gỡ); lỗi srcip → **100150**. Gọi trùng khi đang chặn → execd `abort`, không nhân đôi rule iptables,
  651 vẫn bắn, đồng hồ 900 s đặt lại (contract §4).

## 5. Trạng thái kiểm thử thực tế

- **Phát hiện — smoke tới mock 3/3** (2026-11-25, `evidence/raw/s1-s2-s4-x3-20261125.txt`): lần 1 20:36:49Z,
  lần 2 20:38:29Z, lần 3 20:40:09Z — mỗi lần 1 alert {100120} tới mock.
- **Active Response — mức API + một lần diễn tập có AR nhưng kết quả KHÔNG tới SOAR**:
  - Cơ chế `firewall-drop` (web01) đã đo ở mức API 2026-11-29/30 (contract §4): chặn → 651 + iptables DROP;
    hết 900 s → 652.
  - **Diễn tập "D" ngày 2026-12-03** (`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-04) đã kích hoạt `firewall-drop` thật với
    `srcip 10.10.10.66` (kali): **651** lúc 17:28:41Z, **652** lúc 17:59:46Z (và 651 17:44:45Z / 652 trước đó).
    **Nhưng 4 alert AR này bị MẤT — không có dòng nào trong `integrations.log`, không tới SOAR**, do hàng đợi
    integratord tồn đọng (~616 alert S2, trễ ~60 phút) + wazuh-manager bị restart nhiều lần lúc chẩn đoán sai
    log_format. Khi hàng đợi trống, 651/652 vẫn gửi được (29/11, 30/11, 02/12: HTTP 202).
- **Four-Eyes (duyệt người) — ✅ ĐÃ DIỄN TẬP END-TO-END THẬT 2026-12-07** (`evidence/S4-fix/20261207-1437-four-eyes-full/`):
  trigger S4 (14:36:54Z) → detection **100120** (srcip 10.10.10.66) tới SOAR → **Quang L2 duyệt Four-Eyes → SOAR TỰ gọi
  `PUT /active-response` thật** xuống Wazuh (Claude KHÔNG mô phỏng, chỉ trigger + quan sát) → `firewall-drop` áp **iptables
  THẬT** trên web01 lúc 14:37:55 (`-A INPUT -s 10.10.10.66/32 -j DROP`, `-A FORWARD …`) → alert **651** (id
  1796654277.7167030, "Host Blocked by firewall-drop"). Hết **timeout 900 s**, firewall-drop `command=delete` lúc
  **14:52:56** gỡ sạch iptables → alert **652** (id 1796655177.7596962, "Host Unblocked"). Block→unblock = **đúng 900 s**;
  100120/651/652 đều giao SOAR HTTP 202. **Chứng minh Four-Eyes có cơ chế thực thi thật xuống agent, không chỉ dừng ở
  quyết định.** (Đính chính cũ vẫn đúng: entry `nhat-ky-quyet-dinh.md` 2026-12-04 chỉ là phân tích rủi ro diễn tập D
  03/12 bị mất alert, KHÔNG phải bằng chứng Four-Eyes; bằng chứng thật là lần 07/12 này.)

## 6. Ghi chú đặc biệt

- 100120 phụ thuộc ngưỡng ≥ 10 POST/60 s cùng IP: brute force lẻ (ít request) có thể chỉ sinh 100119 (level 3,
  không đẩy webhook vì < 10).
- Rủi ro vận hành đã ghi nhận (`decisions.md` 2026-12-04): **restart wazuh-manager khi hàng đợi integratord còn
  tồn → mất alert chưa gửi** (mọi loại alert). Trước khi restart nên `tail /var/ossec/logs/integrations.log`.


---

<!-- Nguồn gốc: docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md -->

# S5 — Quét cổng từ WAN-sim

> Rule ID tham chiếu: [docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md §4.2](../architecture.md). Dữ liệu lấy từ
> `tests/kali01/scenarios.sh`, `configs/wazuh/rules/100200-firewall.xml`, `evidence/raw/`, `docs/phu-luc/nhat-ky-quyet-dinh.md`.

## 1. Mô tả

- **Loại tấn công**: quét cổng (port scan) bằng nmap từ vùng WAN-sim.
- **Nguồn → đích**: kali01 (WAN-sim, 10.10.10.66) → web01 (10.10.20.10) và fw01 WAN (10.10.10.254).
- **Mục tiêu giám sát**: firewall **fw01 (OPNsense 26.7)** — nhiều kết nối bị chặn (`filterlog`) gửi syslog
  TCP 514 về wazuh01 (decoder `pf`).

## 2. Cách kích hoạt (`tests/kali01/scenarios.sh s5`)

```bash
nmap -Pn -T4 -sS --top-ports 200 "$WEB" 10.10.10.254    # SYN scan 200 cổng phổ biến
#   (dự phòng nếu -sS lỗi: nmap -Pn -T4 -sT --top-ports 200 ...)
```

## 3. Rule phát hiện

| Rule | Level | Ngưỡng | Ý nghĩa | Rule cha |
|---|---|---|---|---|
| **100200** | 3 | — | fw01 chặn một kết nối (gốc cho S5/S6) | 87701 (pf) |
| **100201** | 10 | `frequency=15`, `timeframe=60`, `ignore=120`, `same_source_ip`, **`<srcip>10.10.10.0/24</srcip>`** | ≥ 15 kết nối bị chặn / 60 s từ cùng IP, **chỉ nguồn WAN-sim** | 100200 |

**Vì sao chỉ nguồn WAN-sim**: dc01 sinh nhiều gói ra ngoài bị fw01 chặn → từng gây 100201 báo giả
(`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-26); nên 100201 giới hạn `srcip 10.10.10.0/24`.

## 4. Active Response

- **Không có.** ADR-63 (2026-12-03) ghi rõ S5 (quét cổng WAN-sim, 100201/100202–100206) **chỉ là nguồn, không
  gọi AR**.

## 5. Trạng thái kiểm thử thực tế

- **Phát hiện — smoke tới mock 3/3** (2026-11-25, `evidence/raw/s5-s6-x3-20261125.txt`): lần 1 20:15:08Z,
  lần 2 20:18:16Z, lần 3 20:21:25Z — mỗi lần 1 alert {100201} tới mock.
- **Phát hiện — tới SOAR thật (HTTP 202)**: 2026-11-28 (`evidence/raw/soar-latency-s5-after-key-20261128.txt`):
  tấn công 14:16:21Z → alert 100201 `1795875409.204866` gửi `#1 14:16:50 202 224ms`, trễ tấn công→2xx **29 s**;
  "KẾT LUẬN lần đầu: KHÔNG còn 500". CHANGELOG 2026-11-28: "S1/S2/S5 → 200".
- **Active Response — N/A** (S5 không có AR).
- **Four-Eyes — N/A** (không có AR nên không có luồng duyệt người).

## 6. Ghi chú đặc biệt

- Độ trễ 29 s của S5 cao hơn S1 (vài giây) vì 100201 chỉ bắn sau khi đủ ngưỡng ≥ 15 lần chặn / 60 s.


---

<!-- Nguồn gốc: docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md -->

# S6 — Truy cập vùng bị cấm (policy violation)

> Rule ID tham chiếu: [docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md §4.2](../architecture.md) và ma trận
> [docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md](../network/policy-matrix.md). Dữ liệu lấy từ `tests/kali01/scenarios.sh`,
> `configs/wazuh/rules/100200-firewall.xml`, `evidence/raw/`, `docs/phu-luc/nhat-ky-quyet-dinh.md`.

## 1. Mô tả

- **Loại tấn công**: thử kết nối tới các vùng/dịch vụ bị firewall cấm (WAN → Internal / SOC…).
- **Nguồn → đích**: kali01 (WAN-sim, 10.10.10.66) → dc01 (10.10.30.10), wazuh01 (10.10.40.10), fw01 SOC
  (10.10.40.254) ở nhiều cổng.
- **Mục tiêu giám sát**: firewall fw01 chặn (`filterlog`) → wazuh01 (decoder `pf`).

## 2. Cách kích hoạt (`tests/kali01/scenarios.sh s6`)

```bash
for t in "$DC 445" "$DC 3389" "10.10.40.10 1514" "10.10.40.10 443" "10.10.40.254 443" "$DC 88"; do
  set -- $t; timeout 4 bash -c "echo > /dev/tcp/$1/$2" && echo OPEN || echo CHẶN
done
```
(`$DC` = 10.10.30.10.)

## 3. Rule phát hiện

| Rule | Level | Nguồn → đích | Ý nghĩa |
|---|---|---|---|
| **100200** | 3 | — | fw01 chặn một kết nối (gốc) |
| **100202** | 10 | WAN 10.10.10.0/24 → Internal 10.10.30.0/24 | WAN → Internal bị chặn |
| **100203** | 10 | WAN → SOC 10.10.40.0/24 | WAN → SOC bị chặn |
| **100204** | 10 | DMZ 10.10.20.0/24 → Internal | DMZ → Internal bị chặn (P05) |
| **100205** | 10 | DMZ → SOC | DMZ → SOC bị chặn |
| **100206** | 10 | Internal 10.10.30.0/24 → SOC | Internal → SOC bị chặn |

Mỗi cặp vùng nguồn→đích là một rule với điều kiện `srcip`/`dstip` khẳng định (không dùng phủ định).

## 4. Active Response

- **Không có.** ADR-63 (2026-12-03): S6 (port check từ kali, không có payload web) **chỉ là nguồn, không gọi AR**.

## 5. Trạng thái kiểm thử thực tế

- **Phát hiện — smoke tới mock 3/3** (2026-11-25, `evidence/raw/s5-s6-x3-20261125.txt`): lần 1 20:12:17Z,
  lần 2 20:13:18Z, lần 3 20:14:18Z — mỗi lần 24 alert {100202, 100203} tới mock.
- **Phát hiện — tới SOAR thật (HTTP 202)**: 2026-11-30 (`docs/phu-luc/nhat-ky-quyet-dinh.md`, mục kali01 dual-homed): ở profile
  `web`, S6 sinh 100202 (dc01 445/3389/88) + 100203, **24 alert → SOAR HTTP 202**.
- **Active Response — N/A.**
- **Four-Eyes — N/A** (không có AR).

## 6. Ghi chú đặc biệt

- **Phụ thuộc profile mạng**: kali01 dual-homed, `ip_forward=0`. Ở profile `web`, `eth2` (Internal) tắt nên gói
  kali → 10.10.30.0/24 đi qua fw01 → sinh 100202. Ở profile `ad`, `eth2` bật → kali chạm thẳng Internal (L2),
  **không qua fw01** nên không sinh 100202 cho đích Internal (đo 2026-11-30, `decisions.md`).
- Smoke 25/11 chỉ thấy {100202, 100203}; 100204–100206 (DMZ/Internal làm nguồn) không sinh trong lần quét từ WAN.


---

<!-- Nguồn gốc: docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md -->

# S7 — Brute force / password spray SMB vào AD

> Rule ID tham chiếu: [docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md §4.2](../architecture.md). Dữ liệu lấy từ
> `tests/kali01/scenarios.sh`, `configs/wazuh/rules/100300-ad.xml`, `docs/phu-luc/interface-tich-hop-soar.md`,
> `specs/001-soc-infra-lab/contracts/active-response-api.md`, `docs/phu-luc/nhat-ky-quyet-dinh.md`, `docs/phu-luc/snapshot-he-thong.md`.

## 1. Mô tả

- **Loại tấn công**: brute force / password spray xác thực SMB vào domain controller.
- **Nguồn → đích**: kali01 (profile `ad`: Internal 10.10.30.66) → dc01 (10.10.30.10), SMB.
- **Mục tiêu giám sát**: agent Wazuh id 002 trên **dc01** (`corp.internal`), kênh Windows Security
  (event 4625 — đăng nhập thất bại).

## 2. Cách kích hoạt (`tests/kali01/scenarios.sh s7`)

```bash
printf '%s\n' administrator alice bob carol svc_backup > /tmp/soc-users.txt
printf '%s\n' Winter2026! Password1 Welcome1 Spring2026! Company123 > /tmp/soc-pass.txt
netexec smb "$DC" -u /tmp/soc-users.txt -p /tmp/soc-pass.txt --continue-on-success
#   (nxc là alias của netexec; $DC = 10.10.30.10)
```
S7 chỉ brute force **SMB** (bỏ Kerberos — `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-26).

## 3. Rule phát hiện

| Rule | Level | Ngưỡng | Ý nghĩa | Rule cha |
|---|---|---|---|---|
| **100301** | 10 | `frequency=8`, `timeframe=120`, `ignore=120` | ≥ 8 lần 4625 (đăng nhập thất bại) trên dc01 trong 120 s | 60122 (4625) |

## 4. Active Response

- Có — do SOAR gọi API. ADR-63 (2026-12-03) có **100301** trong `SOAR_EDR_RULE_IDS` (S7 là kịch bản AR gốc, cùng S4).
- Lệnh: **`netsh`** trên **dc01 (agent 002)** — Windows Firewall tạo **2 rule** `WAZUH ACTIVE RESPONSE BLOCKED IP`
  (**In + Out**, `RemoteIP <IP>/32`, Block, mọi profile). Timeout **900 s**.
- Rule xác nhận: **100151** (chặn) / **100152** (gỡ) — *không phải* 651/652 (Wazuh không có rule riêng cho
  netsh; 100151/100152 là con của 657). Lỗi srcip → **100150**. Chi tiết + mẫu thật: contract §6.

## 5. Trạng thái kiểm thử thực tế

- **Phát hiện — smoke 3/3 (ghi trong tài liệu, KHÔNG có file log thô)**: `docs/06-van-hanh/huong-dan-van-hanh.md` và
  `docs/phu-luc/snapshot-he-thong.md`/`wazuh01.md` ghi S7 → 100301 đạt 3/3 (profile `ad`, 2026-11-26, khoảng 22:24–22:33Z).
  **Khác S1/S2/S4/S5/S6**: không có file `evidence/raw/s7-*.txt` tương ứng để đối chiếu số liệu thô.
- **Phát hiện — tới SOAR thật (HTTP 202)**: 2026-12-01 (`docs/phu-luc/interface-tich-hop-soar.md`): alert S7 100301 →
  SOAR **HTTP 202** lần 1. (Trong lúc triển khai W-05 có 1 alert S7 100301 `1796131264.1295105` bị **401**
  `invalid webhook HMAC v2 signature` do bản đầu gửi V2 sai định dạng — đã sửa sang hex trần, alert giao bù.)
- **Active Response — chỉ mức API**: cơ chế `netsh` (dc01/002) đo 2026-11-30/12-01 (contract §6) với **IP test**
  `10.10.30.250`/`10.10.30.251`: chặn → 2 rule + 100151; hết 900 s → gỡ + 100152; lỗi srcip → 100150. **Chưa**
  diễn tập AR bằng IP tấn công thật của S7 qua luồng SOAR.
- **Four-Eyes (duyệt người) — TODO: cần bổ sung, không tìm thấy nguồn trong repo.** Không có bằng chứng luồng
  duyệt hai người với đội SOAR cho S7.

## 6. Ghi chú đặc biệt

- `100301` dựa trên rule cha 60122 (quan sát thật lúc **thử ban đầu 2026-11-25**, theo chú thích rule); **smoke
  3/3 hoàn tất 2026-11-26** (xem §5) — hai mốc khác nhau, không lẫn.
- S7 chạy ở **profile `ad`** (kali01 `eth2` 10.10.30.66 bật); host không đủ RAM chạy cả web01 lẫn dc01 cùng lúc.
- Tài khoản test `soc_bd*` / mật khẩu trong script là giá trị lab (không phải bí mật thật).


---

<!-- Nguồn gốc: docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md -->

# S8 — Leo thang đặc quyền AD (tạo user + thêm Domain Admins)

> Rule ID tham chiếu: [docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md §4.2](../architecture.md). Dữ liệu lấy từ
> `tests/kali01/scenarios.sh`, `configs/wazuh/rules/100300-ad.xml`, `docs/phu-luc/nhat-ky-quyet-dinh.md`, `docs/phu-luc/snapshot-he-thong.md`.

## 1. Mô tả

- **Loại tấn công**: dùng thông tin bị lộ (`it_admin`) để tạo user AD mới rồi thêm vào nhóm **Domain Admins**
  (giả lập leo thang đặc quyền sau khi đã có chỗ đứng — assume breach).
- **Nguồn → đích**: kali01 (profile `ad`) → dc01 (10.10.30.10) qua **`net rpc` (SAMR)** — chỉ giao thức quản
  trị AD, không thực thi lệnh trên DC.
- **Mục tiêu giám sát**: agent Wazuh id 002 trên dc01, kênh Windows Security (event 4720 tạo user; 4728/4732/4756
  thêm nhóm đặc quyền).

## 2. Cách kích hoạt (`tests/kali01/scenarios.sh s8`)

```bash
# cần biến môi trường S8_USER (user bị lộ), S8_PASS, DOMAIN (mặc định CORP)
NEWU="soc_bd$(date +%H%M%S)"; NP="Bd$(date +%s)!x9"
net rpc user add "$NEWU" "$NP"            -U "$DOMAIN/$S8_USER%$S8_PASS" -S "$DC"
net rpc group addmem "Domain Admins" "$NEWU" -U "$DOMAIN/$S8_USER%$S8_PASS" -S "$DC"
net rpc group members "Domain Admins"     -U "$DOMAIN/$S8_USER%$S8_PASS" -S "$DC"
```

## 3. Rule phát hiện

| Rule | Level | Ý nghĩa | Rule cha / điều kiện |
|---|---|---|---|
| **100305** | 10 | Tạo user AD mới | `win.system.eventID = 4720` |
| **100304** | 12 | Thêm thành viên vào nhóm đặc quyền | eventID `4728/4732/4756` **và** targetUserName ∈ {Domain Admins, Enterprise Admins, Administrators, Schema Admins} |

Không có ngưỡng frequency/timeframe (bắn theo từng sự kiện).

> **Lưu ý**: rule 100304 khớp cả eventID **4756** (universal group) nhưng auditpol lab chỉ bật **4728/4732** →
> nhánh 4756 không sinh alert trong phạm vi hiện tại (xem `docs/04-trien-khai/trien-khai-cau-hinh.md` §4).

## 4. Active Response

- **Không có.** S8 **không** nằm trong `SOAR_EDR_RULE_IDS` của ADR-63 (danh sách: 100101, 100103, 100110,
  100120, 100301). Không có lệnh AR cho 100304/100305.

## 5. Trạng thái kiểm thử thực tế

- **Chạy lại đầy đủ có evidence thô — 2026-12-07 (V-23, SOAR thật endpoint Quang)**: `evidence/S8/20261207-1133/`
  (gồm raw `s8-alerts-indexer.json` + `s8-detection.md`). `net rpc` bằng `it_admin` lúc 11:33:01Z tạo user
  `soc_bd063301` rồi thêm vào Domain Admins. Phía Wazuh (pull Indexer, tài khoản `soar`, `--cacert`): **100305
  (lv10, 4720)** 11:33:02.877Z và **100304 (lv12, 4728)** 11:33:02.986Z, `targetUserName=Domain Admins` khớp neo
  `^Domain Admins$` → **không FP** (60109/60110 lv8 chỉ là rule nền, không đẩy SOAR).
- **Phát hiện — tới SOAR thật (HTTP 202)**: 2026-12-07 cả hai alert giao **SOAR thật HTTP 202 `durable:true`**
  (`"queue_backend":"postgresql"`), SOAR echo `event_id == id`:
  - 100305 (tạo user) `event_id=1796643182.2154600` → `ingress_id=ing-9a8aa85291f04878`
  - 100304 (Domain Admins) `event_id=1796643182.2176663` → `ingress_id=ing-7b49cadaf63e4bb3`
  - ⏳ **Chờ Quang đối chiếu PROCESSED/ingress_id** phía SOAR (không tự suy ra trạng thái xử lý). *(Trước 07/12:
    chưa tìm thấy bằng chứng gửi SOAR thật — nay đã có.)*
- **Phát hiện — smoke 3/3 (ghi trong tài liệu, lần trước, KHÔNG có file log thô)**: `docs/06-van-hanh/huong-dan-van-hanh.md`,
  `docs/phu-luc/snapshot-he-thong.md` ghi S8 đạt 3/3 (profile `ad`, 2026-11-26). *(Nay đã có evidence thô: mục trên.)*
- **Active Response — N/A** (S8 không có AR).
- **Four-Eyes — N/A** (không có AR).

## 6. Ghi chú đặc biệt

- 4 user test `soc_bd*` từ các lần chạy S8 đã được **dọn 2026-12-01 13:16Z** (gỡ khỏi Domain Admins + disable,
  giữ object để demo lại) — `docs/phu-luc/snapshot-he-thong.md`, `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-30/12-01.
- **ARTEFACT TEST ĐANG MỞ (2026-12-07)**: lần chạy V-23 để lại user **`soc_bd063301`** đang **enabled** và **trong
  Domain Admins** — **CHƯA dọn**, giữ lại để Quang đối chiếu/xác nhận S8 phía SOAR xong rồi mới gỡ. Dọn khi xong
  (dc01, PowerShell admin): `Remove-ADGroupMember "Domain Admins" -Members soc_bd063301 -Confirm:$false; Disable-ADAccount soc_bd063301`.
- `100304` level 12 (cao nhất trong bộ rule lab) vì thêm Domain Admins là hành vi leo thang đặc quyền nghiêm trọng.
