# S4 Four-Eyes — Xác nhận phía SOAR (Quang) — KHÉP KÍN 2 PHÍA

**Nguồn:** Quang (đội SOAR), qua chat, 2026-12-07 22:01 (+07). Trích nguyên văn dưới đây — là dữ liệu do đối tác
cung cấp, không phải Claude tự suy ra.

## Nguyên văn Quang gửi

> - **651 (chặn)**: event_id 1796654277.7167030, Wazuh sinh alert 21:37:57 (+07), SOAR nhận 21:38:26, xử lý xong
>   lần đầu (live), phân loại RESPONSE_TELEMETRY, trạng thái APPLIED_REPORTED/executed:true.
> - **652 (gỡ)**: event_id 1796655177.7596962, Wazuh sinh alert 21:52:57 (+07, đúng 900s sau 651), SOAR nhận
>   21:53:01, xử lý xong lần đầu (live), trạng thái UNBLOCKED.
> - Cả hai ghi vào bản ghi thực thi: **rec-1796654217.6981921**, request **edr-dc4cfb20b97c**, approval
>   **appr-e04db9c4c0**.
> - Toàn bộ chuỗi mốc thời gian (UTC) phía SOAR: alert 100120 lúc 14:06:04Z (lưu ý: đây có thể là lần trigger
>   khác — đối chiếu lại với alert 100120 lúc 14:36:57Z từ lần trigger thành công 14:36:54Z nếu khác thời điểm)
>   → L1 chuyển ca → **L2 duyệt lúc 14:37:53Z** → web01 chạy firewall-drop lúc 14:37:55Z (~2s sau duyệt) → 651 về
>   SOAR → lệnh tự gỡ lúc 14:52:56Z → 652 về SOAR.

## Đối chiếu timestamp với README (phía Wazuh/web01, UTC) — KHỚP

Quang ghi giờ **+07** (local VN); README ghi **UTC**. Quy đổi −7h:

| Mốc | Quang (+07) | = UTC | README (UTC) | Khớp |
|---|---|---|---|---|
| 651 Wazuh sinh alert | 21:37:57 | 14:37:57 | 14:37:57.200 | ✅ |
| 651 SOAR nhận | 21:38:26 | 14:38:26 | 14:38:26 (giao HTTP 202) | ✅ |
| 652 Wazuh sinh alert | 21:52:57 | 14:52:57 | 14:52:57.606 | ✅ (đúng 900s sau 651) |
| 652 SOAR nhận | 21:53:01 | 14:53:01 | 14:53:00 (lúc **gửi**, 1765 ms) | ✅ gửi 14:53:00 + ~1.8s → nhận 14:53:01 (nhất quán, không lệch) |
| L2 duyệt | — | 14:37:53Z | — | (phía SOAR) |
| web01 firewall-drop | — | 14:37:55Z | 14:37:55 (command=add) | ✅ **~2s sau L2 duyệt** |
| Tự gỡ (delete) | — | 14:52:56Z | 14:52:56 (command=delete) | ✅ |

**Kết luận đối chiếu:** tất cả mốc khớp. Khác biệt duy nhất 652 nhận 14:53:01 vs README ghi 14:53:00 là do README
ghi thời điểm **gửi** HTTP (độ trễ ~1.8s), SOAR nhận sau ~1s — nhất quán, **không** phải sai lệch.

## Lưu ý về alert 100120 lúc 14:06:04Z (Quang gắn cờ)
Đây là **một lần trigger S4 KHÁC, trước đó** (14:06:04Z, không dẫn tới AR vì lúc đó SOAR của Quang đang trục trặc —
xem README mục Bối cảnh, cũng như lần 14:28 bị bỏ). Lần trigger **thành công** là **14:36:54Z** → detection 100120
**id 1796654217.6981921 lúc 14:36:57Z**. Bản ghi thực thi của Quang là **rec-1796654217.6981921** — **đúng** gắn với
detection 14:36:57Z này (id trùng khít), **không** phải alert 14:06:04Z. Chuỗi AR 651/652 vì vậy được quy đúng về
lần trigger thành công.

## Trạng thái phía SOAR (khớp bản ghi thực thi)
- **651**: `RESPONSE_TELEMETRY` · `APPLIED_REPORTED` · `executed:true` — SOAR xác nhận lệnh đã **thực thi** trên máy đích.
- **652**: `UNBLOCKED` — gỡ chặn đã hoàn tất, đúng hạn 900s.
- Bản ghi: `rec-1796654217.6981921`, request `edr-dc4cfb20b97c`, approval `appr-e04db9c4c0`.

## KHÉP KÍN
Four-Eyes S4 nay **khép kín hoàn toàn 2 phía**: phía Wazuh/web01 (iptables thật áp→gỡ, 651→652) đã khớp phía SOAR
(duyệt L2 → gọi AR → APPLIED_REPORTED/executed:true → UNBLOCKED). **Chặn ~2s sau khi L2 duyệt, giữ đúng 900s, gỡ đúng hạn.**
