# Incident Response Playbook (theo loại alert phát hiện)

**Vai trò tài liệu**: Incident Responder. Playbook phản ứng khi **phát hiện tấn công thật** qua alert — khác
hẳn `docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/incident-response-playbook.md` (playbook cho **sự cố vận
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
