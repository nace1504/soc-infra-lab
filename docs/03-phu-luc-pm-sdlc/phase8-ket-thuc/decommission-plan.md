# Decommission Plan

**Vai trò tài liệu**: Infra Operations. Kế hoạch gỡ bỏ lab **khi không còn cần dùng** (ví dụ sau khi bảo vệ đồ
án xong và không có kế hoạch duy trì tiếp). Tại thời điểm viết tài liệu này, lab **chưa bị decommission** — đây
là kế hoạch chuẩn bị trước, không phải đã thực hiện.

## 1. Điều kiện kích hoạt decommission

- Đã hoàn tất bảo vệ đồ án và không có kế hoạch dùng lab cho mục đích khác (nghiên cứu tiếp, demo cho nhà
  tuyển dụng, v.v.).
- Cần giải phóng tài nguyên host (RAM/disk) cho việc khác.

## 2. Trình tự decommission đề xuất

1. **Xuất lưu trữ cuối cùng** (nếu muốn giữ làm hồ sơ):
   - Export cấu hình VMnet (`Export…` trong Virtual Network Editor) — đã có sẵn quy trình ở `docs/01-ky-thuat/network/vmnet-config.md`.
   - Chụp snapshot cuối cùng mỗi VM (tắt, không RAM) — theo thói quen đã làm suốt dự án.
   - Đảm bảo repo git đã push đầy đủ lên GitHub (bao gồm bộ tài liệu này).
2. **Vô hiệu hoá kênh ra ngoài trước khi xoá**:
   - Rút khỏi mạng Tailscale (gỡ thiết bị `wazuh01` khỏi tailnet qua admin console) — tránh để lại thiết bị
     "ma" trong ACL của nhóm SOAR.
   - Xác nhận không còn traffic egress nào từ các VM trước khi xoá (chạy `egress-check.sh` lần cuối).
3. **Xoá dữ liệu nhạy cảm trước khi xoá VM** (xem `docs/03-phu-luc-pm-sdlc/phase8-ket-thuc/data-disposal-certificate.md` cho chi tiết và
   xác nhận):
   - Mật khẩu AD, API key SOAR (`SOAR_API_PASSWORD`), CA key riêng (nếu lưu trên VM).
4. **Xoá VM**: xoá file `.vmx`/đĩa ảo trên host sau khi đã xác nhận bước 1–3 hoàn tất.
5. **Giải phóng VMnet**: gỡ cấu hình VMnet2–5 trong Virtual Network Editor nếu không còn VM nào dùng.

## 3. Tài sản KHÔNG xoá (giữ lại vĩnh viễn)

- Repo git (`soc-infra-lab`) — là sản phẩm bàn giao chính của đồ án, không xoá.
- Evidence (`evidence/`) trong git — bằng chứng kiểm thử, giữ cho mục đích học thuật/tham khảo.
- Bộ tài liệu (`docs/`) — toàn bộ tài liệu hoá, giữ nguyên.

## 4. Trạng thái hiện tại

**Chưa thực hiện decommission** — lab vẫn đang hoạt động và có thể cần dùng tiếp cho buổi bảo vệ đồ án. Tài
liệu này chỉ chuẩn bị sẵn quy trình cho khi cần.
