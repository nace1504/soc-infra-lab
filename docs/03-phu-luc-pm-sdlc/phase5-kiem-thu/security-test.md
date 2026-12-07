# Security Test (Vulnerability / Pentest / SAST-DAST)

**Vai trò tài liệu**: Security Tester. Lưu ý quan trọng: bản chất đồ án này **chính là** một bài tập mô phỏng
tấn công có kiểm soát (7 kịch bản S1/S2/S4–S8 từ kali01 nhắm vào web01/dc01), nên phần lớn nội dung "security
test" nằm ở `docs/01-ky-thuat/scenarios/S*.md` + `docs/01-ky-thuat/test-plan.md`/`docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/test-report.md` chứ không phải một hoạt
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
viết không qua SAST tool tự động; kiểm tra chủ yếu bằng runbook xác minh thủ công (`docs/01-ky-thuat/runbooks/`) và test
`tests/host/` (ví dụ `test_socwebhook_tls.py` — có thể coi là test bảo mật TLS tự động, xem mục 3).

## 3. Kiểm thử bảo mật tự động đã có

| Kiểm thử | Công cụ | Mục tiêu | Kết quả |
|---|---|---|---|
| TLS webhook (SAN, CA, verify) | `tests/host/test_socwebhook_tls.py` | `custom-socwebhook.py` | Xác nhận không tắt verify, kiểm SAN đúng |
| Rò rỉ bí mật trong lịch sử git | gitleaks (T103) | toàn bộ lịch sử commit | Phát hiện IP/tên tailnet thật trong commit cũ → thay placeholder ở bản hiện tại (`docs/01-ky-thuat/decisions.md` 2026-11-28) |
| Egress kiểm soát | `egress-check.sh` | wazuh01 | PASS — chỉ tailnet 443 ra ngoài |

## 4. Giới hạn (ghi rõ, không phóng đại)

- Không chạy công cụ pentest tự động chuyên dụng (Burp Suite Pro, Nessus, OpenVAS) — mọi khai thác đều thủ
  công/script tự viết theo kịch bản đã định nghĩa trước (không phải pentest "mù" khám phá lỗ hổng chưa biết).
- Không kiểm thử bảo mật cho chính OPNsense/Wazuh (giả định các sản phẩm third-party này đã được nhà cung cấp
  kiểm thử) — phạm vi chỉ là cấu hình và rule tuỳ biến của nhóm.
- R-WAF-1 còn mở: chưa kiểm fail-closed/detect-only của WAF một cách có hệ thống (T056/T058/T059 DEFERRED).
