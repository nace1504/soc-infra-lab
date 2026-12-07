# Detection / Use Case Catalog

**Vai trò tài liệu**: Detection Engineer. Mỗi rule tùy biến là 1 "use case phát hiện" — bảng dưới gom toàn bộ
15 rule tùy biến (+ 3 rule phụ trợ AR) thành 1 catalog duy nhất, thay vì rải rác ở `architecture.md` (bảng rule),
`threat-model.md` (STRIDE), `scenarios/S*.md` (chi tiết từng kịch bản). Ánh xạ ATT&CK là **tự gán bởi nhóm**
(best-effort), không phải annotation chính thức từ MITRE.

## Bảng use case

| Rule ID | Mục tiêu phát hiện | Kỹ thuật ATT&CK (tự ánh xạ) | Log nguồn | Logic/ngưỡng | Trạng thái tune | Kịch bản |
|---|---|---|---|---|---|---|
| 100101 | SQL Injection vào DVWA bị WAF chặn | T1190 — Exploit Public-Facing Application | ModSecurity audit log (CRS 942xxx) | Match rule cha 30401 + CRS SQLi group | ✅ Ổn định, chưa ghi nhận FP | S1 |
| 100103 | XSS bị WAF chặn | T1190 — Exploit Public-Facing Application | ModSecurity audit log (CRS 941xxx) | Ban đầu `<match>XSS</match>` (free-text) → **đã tune 06/12** thành `<match>id "941</match>` (neo theo nhóm rule CRS) | ✅ Đã tune — FP 25→9→3 | S2 |
| 100110 | WAF chặn request (403) — bất kỳ loại nào | T1190 | ModSecurity audit log | Match rule cha 30411 | ✅ Ổn định | S1/S2 (S4 lý thuyết, chưa quan sát) |
| 100119 | 1 lần POST `/login.php` (nền cho 100120) | T1110.001 — Brute Force: Password Guessing (tiền đề) | access log | accesslog parent | N/A — không tự đứng làm alert | S4 |
| 100120 | Brute force đăng nhập web | T1110.001 — Brute Force: Password Guessing | access log | ≥10 POST `/login.php` / 60s cùng IP | ✅ Ổn định | S4 |
| 100200 | 1 kết nối bị fw01 chặn (nền cho 100201–206) | — (tiền đề, chưa phải TTP cụ thể) | pf filterlog | rule cha 87701 | N/A | S5/S6 |
| 100201 | Port scan từ ngoài vào | T1595.001 — Active Scanning: Scanning IP Blocks | pf filterlog | ≥15 lần bị chặn/60s, chỉ nguồn WAN-sim | ✅ Ổn định | S5 |
| 100202–100206 | Vi phạm zoning (kết nối trái phép liên vùng) | T1021 — Remote Services (cố gắng truy cập dịch vụ vùng khác) | pf filterlog | theo cặp vùng (WAN→Internal/SOC, DMZ→Internal/SOC, Internal→SOC) | ✅ **Đã tune 07/12**: dedup `if_matched_sid=100200+frequency=10+timeframe=120+same_source_ip` (tránh đếm trùng) | S6 |
| 100301 | Brute force SMB vào dc01 | T1110.001 — Brute Force; liên quan T1021.002 SMB/Windows Admin Shares | Windows Security (4625) | ≥8 lần 4625/120s | ✅ **Đã tune**: gom theo `win.eventdata.ipAddress` (chống đếm trùng) | S7 |
| 100304 | Thêm user vào nhóm đặc quyền AD | T1098 — Account Manipulation (Additional Group Membership) | Windows Security (4728/4732/4756) | Match tên nhóm đặc quyền | ✅ **Đã tune 07/12**: regex ban đầu không anchor → anchor `^Domain Admins$\|^Enterprise Admins$\|^Administrators$\|^Schema Admins$` | S8 |
| 100305 | Tạo user AD mới | T1136.002 — Create Account: Domain Account | Windows Security (4720) | Match event 4720 | ✅ Xác nhận không có bug tương tự 100304 | S8 |
| 100150 | Active Response lỗi đọc `srcip` | — (lỗi vận hành, không phải TTP) | active-responses.log | parent 650 | ✅ Ổn định | Phụ trợ AR |
| 100151/100152 | dc01 netsh — Host Blocked/Unblocked | — (hành động phòng thủ, không phải TTP tấn công) | active-responses.log | parent 657 | ✅ Ổn định | Phụ trợ AR (S7/S8 liên quan) |

## Ghi chú về chất lượng ánh xạ ATT&CK

- Ánh xạ ở mức **Technique**, không xuống tới Sub-technique cho mọi rule (một số rule không có sub-technique rõ
  ràng ở quy mô lab này).
- Một số rule (100200, 100150–152) là **cơ chế nền/phòng thủ**, không tương ứng trực tiếp 1 TTP tấn công cụ
  thể — ghi rõ "—" thay vì gán gượng ép.
- 100202–206 ánh xạ T1021 (Remote Services) là lựa chọn gần nhất có sẵn trong ATT&CK Enterprise cho hành vi
  "cố truy cập dịch vụ ở vùng mạng khác"; có thể tranh luận là Discovery (T1046) tuỳ góc nhìn — ghi chú để người
  đọc tự đánh giá, không khẳng định tuyệt đối.

## Độ phủ ATT&CK (tóm tắt)

| Tactic | Technique đã phủ |
|---|---|
| Initial Access | T1190 (SQLi, XSS, WAF chặn chung) |
| Credential Access | T1110.001 (brute force web + SMB) |
| Discovery | T1595.001 (port scan) |
| Lateral Movement | T1021 (vi phạm zoning liên vùng) |
| Persistence/Privilege Escalation | T1098, T1136.002 (thao túng nhóm AD, tạo account) |

**Chưa phủ** (ngoài phạm vi 7 kịch bản): Execution, Command and Control, Exfiltration, Impact — vì lab tập
trung vào web/AD/network layer detection, không mô phỏng toàn bộ kill chain.
