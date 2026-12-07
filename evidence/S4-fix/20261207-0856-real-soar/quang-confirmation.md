# Xác nhận phía SOAR (Quang) — về evidence/S4-fix/20261207-0856-real-soar/

- **Nguồn**: Quang (nhóm SOAR/AI) xác nhận qua chat, chủ dự án chuyển lại — tiếp nhận 2026-12-07.
- **Đối tượng**: 3 alert Active Response S4 (rule 651) + cặp `ingress_id`/`event_id` gửi ở `delivery-real-soar.txt`:
  - `1796633622.540165` → `ing-953a592a743f41df`
  - `1796633626.541862` → `ing-b62ee761907b4c38`
  - `1796633630.542626` → `ing-610f1d08e04e418c`

## Phản hồi của Quang (nguyên văn)
> 1. Nhận alert: OK, khớp 3/3. Cả 3 alert đều có trong hàng đợi bền của SOAR, mỗi ingress_id chứa đúng alert tương
>    ứng [3 cặp id như đã gửi]. Thời điểm vào hàng đợi là 15:54:54–15:54:55 (+07), đúng thứ tự gửi, source_mode = live.
> 2. Xử lý: bị chậm, lỗi nằm phía SOAR, không phải phía Wazuh. Lúc 16:05 cả 3 alert vẫn đang chờ, xếp sau một alert
>    khác (vào lúc 15:54:51) đã xử lý hơn 11 phút chưa xong và chặn đầu hàng đợi. Lần kiểm tra sau thì hàng đợi đã
>    trống, tức là SOAR đã xử lý hết phần tồn. Trạng thái cuối của 3 alert (xử lý xong hay vào hàng lỗi) đang được
>    xác nhận. Nguyên nhân alert bị treo cũng đang được điều tra phía SOAR.

## Đối chiếu với bằng chứng phía Wazuh
- Giờ vào hàng đợi SOAR **15:54:54–15:54:55 (+07)** = **08:54:54–08:54:55 UTC**, khớp giờ giao trong `integrations.log`
  (08:54:53–08:54:54 UTC, HTTP 202) → cùng 3 alert, đúng thứ tự. Xác nhận **hai phía**.

## Hai kết luận TÁCH RIÊNG (2 hệ thống khác nhau)
1. **Wazuh → SOAR (giao + lưu bền)**: **VERIFIED**. 3/3 alert AR S4 tới SOAR thật, HTTP 202, vào hàng đợi bền của
   SOAR, đúng `ingress_id`, đúng thứ tự, `source_mode=live` — xác nhận cả phía Wazuh (integrations.log) lẫn phía SOAR
   (Quang). Đây là khâu từng MẤT ngày 03/12 và là phạm vi của fix T109 (repo soc-infra-lab).
2. **SOAR xử lý 3 alert đó**: **CHỜ XÁC NHẬN THÊM** (phía SOAR). Bị chậm >11 phút vì **một alert KHÁC** (vào 15:54:51,
   **không liên quan S4**, không liên quan fix T109) treo ở **đầu hàng đợi của SOAR**. Đây là **vấn đề đang mở BÊN PHÍA
   SOAR** (hệ thống khác, repo khác) — **KHÔNG** phải "fix của soc-infra-lab chưa hoàn chỉnh". Hàng đợi SOAR sau đó đã
   trống; trạng thái cuối của 3 alert + nguyên nhân treo đang được Quang điều tra.
