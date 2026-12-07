# V-08 — WAF fail-closed (T059, FR-011) — 2026-12-07

**Kết quả: ✅ ĐẠT.** Khi dừng WAF (nginx) trên web01, **CẢ HAI** cổng 80 và 8080 từ kali01 **không kết nối được**.

## Kiến trúc (xác định trước khi test)
- **nginx (WAF + ModSecurity)** — `LISTEN 0.0.0.0:80` (công khai, lối vào duy nhất từ ngoài).
- **apache2 (DVWA backend)** — `LISTEN 127.0.0.1:8080` (**chỉ localhost**, không expose ra ngoài).
  → :8080 từ kali **vốn đã không kết nối được** kể cả khi nginx chạy (backend không thể bị truy cập trực tiếp,
  bỏ qua WAF). Đây chính là bảo đảm fail-closed theo thiết kế.

## Baseline (nginx ĐANG chạy)
| Cổng (từ kali 10.10.10.66 → 10.10.20.10) | Kết quả |
|---|---|
| :80 /login.php | `code=200` (0.012 s) — qua WAF OK |
| :8080 / | `code=000` **Connection timed out** (8 s) — backend không expose |

## Test fail-closed — `systemctl stop nginx`
Listener `:80` biến mất (`ss -tlnp` không còn nginx). Curl từ kali:

| Cổng | Kết quả (nginx DOWN) | Kết nối? |
|---|---|---|
| :80 /login.php | `curl: (7) Failed to connect … port 80 … Could not connect` · `code=000` (0.002 s) | ❌ **Không** (refused) |
| :8080 / | `curl: (28) Connection timed out after 8003 ms` · `code=000` | ❌ **Không** (timeout) |

→ **CẢ HAI không kết nối được** = FR-011 ĐẠT. Không có đường vòng nào tới ứng dụng khi WAF sập.

## Khôi phục (đã restart nginx ngay — lab vẫn chạy cho demo)
- `systemctl start nginx` → `ss` thấy nginx LISTEN `0.0.0.0:80` trở lại (pid mới 15610/15612).
- Kali curl :80 /login.php → `code=200` (0.014 s). nginx `is-active=active`.
- WAF còn chặn: XSS payload `?x=<script>alert(1)</script>` → **403**; request thường → 200.

## Ghi chú trung thực
- Chuỗi `systemctl is-active` in ra lúc stop/start bị **lệch nhất thời** (stop in "active", start in "inactive")
  do bắt trạng thái ở thời điểm chuyển tiếp của systemd. **Bằng chứng xác thực là listener socket (`ss`) + curl
  từ ngoài**, cả hai nhất quán: nginx THỰC SỰ down lúc test (kali refused :80), THỰC SỰ up sau khôi phục
  (kali 200 + WAF 403). Đã xác nhận lại `is-active=active` sạch sau cùng.
- Files: `01-web01-nginx-stopped.txt`, `02-kali-curl-nginx-down.txt`, `03-web01-nginx-restored.txt`, `04-kali-curl-restored.txt`.

## Liên quan rủi ro
Khép phần **fail-closed** của **R-WAF-1**. R-WAF-1 vẫn còn mở phần **detect-only (T056/V-04)** và **tỉ lệ chặn CRS
(T058/V-06)** — chưa đủ để đóng toàn bộ R-WAF-1 bằng mình T059.
