# Go-live Checklist / Cutover Plan

**Vai trò tài liệu**: Release Manager. **Bối cảnh**: không có "go-live" production thật — tương đương gần
nhất là **chuyển lab từ trạng thái phát triển sang trạng thái sẵn sàng trình diễn/bảo vệ đồ án** (demo trước
GVHD/hội đồng). "Cutover" = chuyển từ máy đang chỉnh sửa sang snapshot demo cố định. Nguồn: `docs/01-ky-thuat/design/RUNBOOK.md`
§1 và §4, `docs/01-ky-thuat/decisions.md` (snapshot `20-demo-ready`).

## 1. Checklist trước demo (tổng hợp từ RUNBOOK.md §4, không lặp lại chi tiết lệnh)

| Hạng mục | Đã có quy trình? | Tham chiếu |
|---|---|---|
| Chọn đúng profile cho kịch bản sẽ demo (`web`/`ad`/`integration`) | ✅ | `RUNBOOK.md` §1, `test-plan.md` §0.1 |
| Kiểm tra RAM khả dụng trước khi bật (dry-run) | ✅ `-DryRun` | `RUNBOOK.md` §1.1 |
| Snapshot sạch sẵn sàng (`20-demo-ready`) cho cả 5 VM | ✅ | `docs/01-ky-thuat/decisions.md` 2026-11-26 |
| Đồng bộ đồng hồ (tránh lệch giờ như sự cố 02/12) | ✅ runbook `morning.md` | `docs/01-ky-thuat/decisions.md` 2026-12-02 |
| Xác nhận egress-check PASS trước demo | ✅ | `docs/01-ky-thuat/network/`, `RUNBOOK.md` |
| Xác nhận kênh webhook SOAR đang online (nếu demo tích hợp) | ⚠️ thủ công, chưa có script kiểm 1 lệnh | — |
| Checklist tắt lab sau buổi làm việc (không để treo tài nguyên host) | ✅ | `RUNBOOK.md` §4 |

## 2. Trình tự cutover (chuyển sang trạng thái demo)

1. Dừng mọi VM đang ở trạng thái "đang sửa" (`lab-up.ps1 -Stop`).
2. Khôi phục snapshot `20-demo-ready` cho các VM thuộc profile sẽ demo.
3. Bật lab với đúng `-ProfileName` tương ứng kịch bản trình diễn.
4. Chạy `lab-netcheck` xác nhận PASS (đặc biệt dòng ghi chú `vmx-startConnected-false:wazuh01/ethernet1` là
   ngoại lệ có chủ đích — không coi là lỗi).
5. Nếu demo có tích hợp SOAR: xác nhận Tailscale `wazuh01` online trước khi bắt đầu (bài học sự cố 02/12 — host
   sleep làm rớt kênh và lệch giờ fw01).

## 3. Rollback nhanh nếu demo lỗi giữa chừng

Xem `docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/rollback-plan.md` — không lặp lại ở đây.

## 4. Giới hạn

Không có môi trường "production" tách biệt khỏi môi trường phát triển (cùng 1 bộ VM, chỉ khác snapshot) — rủi
ro: một thay đổi thử nghiệm quên revert trước demo có thể ảnh hưởng kết quả trình diễn. Giảm thiểu bằng kỷ luật
snapshot (`20-demo-ready` riêng, không ghi đè bằng bản đang sửa).
