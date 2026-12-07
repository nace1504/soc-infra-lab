# Data Disposal Certificate (mẫu, chưa thực hiện)

**Vai trò tài liệu**: Compliance Officer. Mẫu biên bản xác nhận huỷ dữ liệu nhạy cảm khi decommission lab (xem
`docs/03-phu-luc-pm-sdlc/phase8-ket-thuc/decommission-plan.md`). **Tại thời điểm viết tài liệu này, lab chưa bị huỷ — đây là mẫu chuẩn bị
trước, các ô xác nhận dưới đây để trống.**

## 1. Dữ liệu cần huỷ khi decommission (kiểm kê trước)

| Dữ liệu | Vị trí | Mức nhạy cảm |
|---|---|---|
| `DC01_USER_PASSWORD` (alice, bob, carol, it_admin) | dc01 (AD), `.env` host | Trung bình (chỉ user demo, không phải người thật) |
| `SOAR_API_PASSWORD` | wazuh01 | Trung bình (chỉ dùng nội bộ tailnet) |
| CA key riêng (`SOC-AIsoar-Lab-CA`) nếu còn private key lưu đâu đó | Cần kiểm tra — CA public (`soar-ca.pem`) đã commit, **private key không nên có trong git** (đã kiểm theo `.gitignore`) | Cao nếu private key tồn tại ngoài ý muốn |
| Tailscale auth key | wazuh01 (đã dùng để join), admin console | Trung bình (key đã dùng 1 lần, có thể đã hết hạn) |
| Snapshot/VM có thể chứa cache mật khẩu | Toàn bộ 5 VM | Trung bình |

## 2. Xác nhận huỷ (để trống — điền khi thực hiện decommission thật)

| Hạng mục | Đã huỷ? | Phương pháp | Ngày | Người xác nhận |
|---|---|---|---|---|
| Mật khẩu AD | ☐ | Xoá VM dc01 hoàn toàn (không chỉ xoá domain) | | |
| API key SOAR | ☐ | Thu hồi phía SOAR + xoá biến môi trường trên wazuh01 | | |
| Thiết bị khỏi tailnet | ☐ | Gỡ qua Tailscale admin console | | |
| Xoá file `.vmx`/đĩa ảo | ☐ | Xoá vĩnh viễn trên host (không chỉ xoá snapshot) | | |

## 3. Lưu ý quan trọng

Dữ liệu trong lab **không phải dữ liệu cá nhân thật** (không áp dụng Nghị định 13/2023/NĐ-CP — xem
`docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/security-requirements.md`), nên không có nghĩa vụ pháp lý bắt buộc về huỷ dữ liệu theo quy
định bảo vệ dữ liệu cá nhân. Việc huỷ dữ liệu ở đây là thực hành bảo mật tốt (không để lộ mật khẩu/key dù chỉ
dùng nội bộ), không phải yêu cầu tuân thủ pháp lý.

## 4. Trạng thái

**CHƯA THỰC HIỆN.** Tài liệu này sẽ được cập nhật (điền bảng mục 2) khi quyết định decommission thật sự diễn
ra, theo `docs/03-phu-luc-pm-sdlc/phase8-ket-thuc/decommission-plan.md`.
