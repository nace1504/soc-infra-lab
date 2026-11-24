# SP5 — `vmrun` đọc trạng thái NIC khi VM đang chạy

**Task**: T010 · **Trạng thái**: ⏳ CHƯA KẾT LUẬN (chưa chạy đủ 3 lần đo theo T010)

## Giả định cần kiểm (research R-20)

`vmrun -T ws readVariable <vmx> runtimeConfig ethernet1.startConnected` đổi giá trị theo
`connectNamedDevice` / `disconnectNamedDevice`, nên `Get-NicRuntimeConnected` trong
`scripts/host/LabCommon.psm1` đọc được trạng thái kết nối của NIC khi VM đang chạy.

## Quan sát sớm (trong T003, 2026-11-24 — chưa phải lần đo của T010)

Bằng chứng: `evidence/T003/20261124-0907/ip-route-nic2-toggle.txt`,
`evidence/T003/20261124-0907/after-rtc-reboot.txt` (VMware Workstation 17.6.4 build-24832109).

| Bước | Lệnh vmrun trước đó | carrier `ens33` trong guest (`ip -br link`) | `readVariable runtimeConfig ethernet1.startConnected` |
|---|---|---|---|
| 0 | (NIC ngắt từ lúc boot) | DOWN / NO-CARRIER | `FALSE` |
| 1 | `connectNamedDevice ethernet1` | UP | **`FALSE`** |
| 2 | `disconnectNamedDevice ethernet1` | DOWN / NO-CARRIER | `FALSE` |
| 3 | `connectNamedDevice ethernet1` | UP | **`FALSE`** |
| 4 | `disconnectNamedDevice ethernet1` | DOWN / NO-CARRIER | `FALSE` |
| sau reboot | — | DOWN / NO-CARRIER | `FALSE` |

→ Ở cả hai lần NIC đang kết nối (bước 1, 3), biến runtime vẫn `FALSE`: có vẻ nó phản ánh giá trị
`startConnected` lúc khởi động chứ không phải trạng thái kết nối hiện tại. Nếu T010 xác nhận, giả định R-20
**không đúng** và nhiều khả năng phải dùng phương án dự phòng của T010: hỏi carrier qua SSH
(`ip -br link show ${WAZUH_NAT_IFACE}`, biến `SSH_TARGET_<VM>`), dùng trong `tests/host/lab-netcheck.ps1`
thay cho `readVariable`.

Lưu ý an toàn: với kết quả trên, `Get-NicRuntimeConnected` hiện tại sẽ báo NIC NAT của VM khác là "ngắt"
ngay cả khi nó đang kết nối → `lab-netcheck.ps1` có thể PASS sai. Chưa dùng `lab-netcheck.ps1` làm bằng
chứng cô lập cho tới khi SP5 kết luận.

## Quan sát thêm (T008, 2026-11-24) — `vmrun reset soft` giữ trạng thái kết nối NIC

`evidence/T008/20261124-1042/host-run.txt`: NIC NAT đã được `connectNamedDevice` trước khi `vmrun reset <vmx> soft`;
sau reset SSH thấy `carrier=1`. Đây là hành vi đúng: `reset soft` chỉ khởi động lại **guest** trong cùng tiến trình
VM, trạng thái kết nối runtime của `ethernet1` được giữ; `ethernet1.startConnected = "FALSE"` chỉ áp dụng lúc **bật
nguồn**. Vì vậy **không** phải bằng chứng `startConnected` hỏng, và cũng không nói gì về `readVariable`.
Hệ quả vận hành: reboot guest (kể cả `sudo reboot` trong VM) **không** ngắt kênh — chỉ `disconnectNamedDevice` hoặc
tắt nguồn mới ngắt.

## Còn phải làm (T010)

- Chạy đủ 3 lần connect/disconnect theo T010, thử thêm biến khác (vd. `readVariable runtimeConfig
  ethernet1.connectionType`, `guestVar`, `vmrun getGuestIPAddress`) trước khi kết luận.
- **Power cycle**: với NIC đang cắm, `vmrun stop <vmx> soft` → `vmrun start <vmx> nogui` → đọc carrier qua SSH
  (kỳ vọng 0 vì `startConnected = FALSE`); so với `reset soft` (carrier giữ nguyên). Ghi cả hai vào bảng T010.
- Ghi kết luận Đạt/Không đạt và sửa đúng mục nêu trong T010.
