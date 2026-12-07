# Alert Triage & Escalation Matrix

**Vai trò tài liệu**: SOC Analyst Lead. Bảng tra cứu vận hành — khi thấy 1 alert, tra rule ID để biết: mức độ
nghiêm trọng thật (không chỉ `rule.level`), việc cần làm ngay, và khi nào escalate. Khác
`docs/02-soc-operations/detection-use-case-catalog.md` (mô tả rule đó phát hiện cái gì) — tài liệu này mô tả
**phải làm gì** khi rule đó bắn.

## Nguyên tắc phân loại mức độ xử lý

- **Tự động (AR)**: hệ thống đã tự chặn IP (900s) theo ADR-63 — analyst chỉ cần xác nhận, không cần hành động
  thủ công trừ khi nghi ngờ FP.
- **Cần xác nhận thủ công**: alert có ý nghĩa nhưng không có AR — analyst phải tự quyết định có chặn thủ công
  hay không.
- **Chỉ ghi nhận**: alert mức thấp, dùng để tương quan (correlation), không cần hành động riêng lẻ.

## Bảng triage

| Rule ID | Mức xử lý | Việc cần làm ngay | Khi nào escalate | Lưu ý FP đã biết |
|---|---|---|---|---|
| 100101 (SQLi) | Tự động (AR, theo ADR-63) | Xác nhận IP đã bị chặn (651); kiểm payload trong ModSecurity audit log | Nếu cùng IP tiếp tục sau khi hết 900s → escalate xem xét chặn vĩnh viễn ở fw01 | Chưa ghi nhận FP |
| 100103 (XSS) | Tự động (AR) | Như trên | Như trên | Đã tune 06/12 — nếu vẫn thấy FP dạng khác, escalate cho detection engineer xem lại match | 
| 100110 (WAF chặn chung) | Chỉ ghi nhận (đi kèm 100101/100103) | Không cần hành động riêng, dùng để đối chiếu | — | — |
| 100120 (brute force web) | Tự động (AR) | Xác nhận chặn; nếu từ nhiều IP khác nhau cùng lúc → nghi ngờ botnet, escalate | ≥3 IP khác nhau brute force cùng lúc → escalate SOC lead | — |
| 100201 (port scan) | Cần xác nhận thủ công (không có AR cho S5) | Ghi nhận IP, theo dõi xem có chuyển sang tấn công thật (100101/103/120) không | Nếu port scan theo sau là tấn công thật từ cùng IP trong <5 phút → escalate ưu tiên cao | — |
| 100202–100206 (vi phạm zoning) | Cần xác nhận thủ công | Xác nhận đây không phải lỗi cấu hình ACL (so với `policy-matrix.md`); nếu đúng là cố ý vi phạm → ghi nhận nguồn | Nếu nguồn là tài sản nội bộ (không phải kali01) → escalate ngay (có thể bị compromise) | Đã dedup 07/12, nếu lại thấy đếm trùng → escalate detection engineer |
| 100301 (brute force SMB) | Tự động (AR — netsh) | Xác nhận chặn (651/652 tương đương dc01); kiểm tài khoản bị target có bị khoá không | Nếu tài khoản đích là tài khoản đặc quyền (admin) → escalate ngay dù đã có AR | — |
| 100304 (thêm nhóm đặc quyền) | **Cần xác nhận thủ công, ưu tiên cao** (level 12, không có AR) | Xác minh ngay đây có phải thao tác hợp lệ của quản trị viên không; nếu không → cô lập tài khoản bị thêm | **Luôn escalate** — đây là alert mức cao nhất trong catalog (level 12), không có cơ chế tự động chặn | Đã tune anchor 07/12 — regex cũ có thể khớp nhầm Hyper-V/Backup Administrators |
| 100305 (tạo user AD mới) | Cần xác nhận thủ công | Xác minh có phải tạo tài khoản hợp lệ (theo change request) không | Nếu tài khoản mới được thêm ngay vào nhóm đặc quyền (100304 bắn liền sau) → escalate khẩn | — |
| 100150 (AR lỗi đọc srcip) | Chỉ ghi nhận | Kiểm tra log AR gốc, không phải lỗi bảo mật | Nếu lặp lại nhiều lần → escalate cho ops (lỗi cấu hình AR) | — |
| 100151/100152 (dc01 AR block/unblock) | Chỉ ghi nhận | Đối chiếu với 100301 tương ứng | — | — |

## Quy tắc escalate chung (áp dụng mọi rule)

1. **Alert level ≥ 10 không tới SOAR trong vòng 60s** (theo OLA đã định ở `docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/sla-ola-service-report.md`)
   → kiểm `integrations.log` theo quy tắc ở `docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/rollback-plan.md` §3 trước khi escalate.
2. **Four-Eyes chưa triển khai**: hiện tại không có bước duyệt người trước khi AR hành động — mọi AR coi như
   "đã hành động, xác nhận sau" chứ không phải "chờ duyệt rồi hành động". Đây là giới hạn đã biết (R-AR1–5).
3. **Không có kênh escalate chính thức ngoài giờ** (dự án 2 người, không trực ca) — ghi nhận là giới hạn thực
   tế của quy mô lab, không phải quy trình SOC chuẩn production.
