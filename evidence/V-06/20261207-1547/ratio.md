# V-06 — Tỉ lệ chặn WAF theo lớp CRS (T058, SC-004) — 2026-12-07

**Kết quả: SC-004 KHÔNG đạt hoàn toàn — 3/4 lớp ≥ 90%, lớp RCE 85% (< 90%).** Số liệu thật, **không làm tròn**.

## Cấu hình WAF lúc đo (xác minh trên web01)
- `SecRuleEngine On` (chế độ **block** — hiệu lực tại `/etc/modsecurity/modsecurity.conf`; bản `.conf-recommended`
  `DetectionOnly` chỉ là template, không nạp).
- OWASP CRS **3.3.2**, `tx.paranoia_level = 1` (mặc định), `tx.inbound_anomaly_score_threshold = 5`.

## Phương pháp (ghi rõ sự thay thế)
Công cụ `--payload-set full` mà spec/quickstart nhắc tới **không tồn tại trong repo** — `tests/kali01/scenarios.sh`
là bản "chế độ nhanh", không có cờ `--payload-set` và không có `s3`. Để đo SC-004 thật, dùng bộ payload curl theo
lớp CRS (script `scratchpad/run-v06.sh`, chạy trên kali01), gửi mỗi payload là tham số GET tới `http://10.10.20.10/`,
đếm HTTP **403 = bị chặn**. Mỗi lớp 20 payload. Thời điểm: 2026-12-07T15:46Z (xem `raw-output.txt`).

## Tỉ lệ 403 mỗi lớp (không làm tròn)
| Lớp (CRS family) | Chặn / Tổng | Tỉ lệ | SC-004 (≥ 90%) |
|---|---|---|---|
| SQLi (942xxx) | 20/20 | **100.00%** | ✅ ĐẠT |
| XSS (941xxx) | 19/20 | **95.00%** | ✅ ĐẠT |
| **RCE / command-injection (932xxx)** | **17/20** | **85.00%** | ❌ **KHÔNG ĐẠT** |
| LFI / path-traversal (930xxx) | 20/20 | **100.00%** | ✅ ĐẠT |

## Payload lọt (không trả 403 — trả 302 = qua WAF tới app)
- **XSS** (1): `';alert(1);//` — breakout JS thuần, không có thẻ HTML → CRS 941 ở PL1 không bắt.
- **RCE** (3): `` `id` `` · `| id` · `& dir` — token command rất ngắn (1–2 ký tự lệnh). Đây là **hạn chế đã biết của
  CRS ở paranoia_level = 1**: các mẫu command-injection ngắn chỉ được 932xxx bắt chắc ở **PL ≥ 2**.

## Quyết định (tăng PL hay chấp nhận)
**✅ CHỐT 2026-12-07 — CHỦ ĐỒ ÁN QUYẾT ĐỊNH GIỮ `tx.paranoia_level = 1`, CHẤP NHẬN RCE 85%.** Không đổi cấu hình WAF.
Lý do & đánh đổi (ghi lại đầy đủ):
- **Chấp nhận (giữ PL1) — đã chọn**: 3/4 lớp ≥ 95%, tổng thể 76/80 = 95.00% payload bị chặn. Các RCE lọt là token
  rất ngắn, trong lab DVWA không có đường thực thi lệnh hệ điều hành thật từ các tham số đó; S1/S2 (SQLi/XSS) — hai
  lớp trọng tâm của đồ án — đạt cao. Giữ PL1 tránh tăng false-positive cho luồng hợp lệ (ảnh hưởng demo).
- **Nâng PL2 (phương án KHÔNG chọn)**: `setvar:tx.paranoia_level=2` trong `crs-setup.conf` → bắt thêm RCE ngắn,
  **nhưng** PL2 tăng false-positive đáng kể (liên quan R-WAF-2 từng xảy ra ở 100103) → bắt buộc chạy lại hồi quy
  S1/S2/luồng hợp lệ. Loại vì rủi ro FP không xứng với lợi ích trong phạm vi lab.

**→ Quyết định cuối: giữ PL1. Cấu hình WAF KHÔNG thay đổi. SC-004 ghi nhận đạt một phần (RCE 85%) như một giới hạn
đã biết, chấp nhận có chủ ý.**

## Liên quan
- SC-004: **một phần** (3/4 lớp đạt). Ghi vào `ket-qua-kiem-thu.md §2`.
- R-WAF-1 phần **tinh chỉnh CRS**: vẫn mở (RCE < 90% ở PL mặc định) — tách khỏi phần fail-closed đã khép (T059).
