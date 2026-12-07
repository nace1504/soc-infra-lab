# SP3 — VMware Workstation chỉ có một mạng NAT (VMnet8)

**Task**: T001 · **Ngày**: 2026-11-24 · **Trạng thái**: ✅ ĐẠT
**Bằng chứng thô**: `evidence/SPIKE-SP3/20261124-0412/` (bản sao `vmnetnat.conf`, `vmnetdhcp.conf` đã che MAC
thành `XX:XX:XX:XX:XX:XX`)

## Giả định cần kiểm

VMware Workstation trên host chỉ cho **một** VMnet ở chế độ NAT (research R-19). Nếu đúng, giữ thiết kế
"VMnet8 dùng chung có kiểm soát": chỉ `wazuh01/ethernet1` khi lab chạy, VM khác chỉ dùng trong cửa sổ
provisioning lúc NIC kênh của `wazuh01` đang ngắt.

## Môi trường

| Mục | Giá trị |
|---|---|
| VMware Workstation | 17.6.4 build-24832109 |
| Dịch vụ | `VMware NAT Service` Running, `VMnetDHCP` Running |
| VMnet có subnet đã cấu hình | VMnet1 (host-only, `192.168.75.0/24`), VMnet8 (NAT, `192.168.111.0/24`) |
| VMnet2–VMnet5 | chưa cấu hình (sẽ tạo ở T002) |
| Host adapter | VMnet1 = `192.168.75.1`, VMnet8 = `192.168.111.1` |

## Kết quả phần tự động (chỉ đọc, không đổi cấu hình)

1. **`C:\ProgramData\VMware\vmnetnat.conf`** chỉ có **một** mục `[host]` với `device = vmnet8`, NAT gateway
   `ip = 192.168.111.2/24`. Tệp cấu hình của dịch vụ NAT chỉ mô tả một thiết bị → dấu hiệu mạnh rằng dịch vụ
   NAT chỉ phục vụ một VMnet.
2. **Registry `VMnetLib\VMnetConfig`**: chỉ `vmnet1` và `vmnet8` có `IPSubnetAddress`; không VMnet nào khác
   được gắn NAT.
3. **`vmnetdhcp.conf`** cho VMnet8:

   | Tham số | Giá trị |
   |---|---|
   | Subnet | `192.168.111.0/24` |
   | Gateway NAT | `192.168.111.2` |
   | Host | `192.168.111.1` |
   | Dải DHCP | `192.168.111.128` – `192.168.111.254` |
   | `default-lease-time` | 1800 s (dùng cho tiêu chí (e) của SP1: ≥ 2 × 1800 s = 60 phút) |

4. **Hệ quả cho C2 (IP tĩnh `${WAZUH_NAT_IFACE}`)**: dải tĩnh dùng được là `192.168.111.3` – `192.168.111.127`.
   Đề xuất `WAZUH_NAT_IP = 192.168.111.10/24`, `NAT_VMNET_GW = 192.168.111.2`,
   `NAT_VMNET_CIDR = 192.168.111.0/24` (ghi vào `.env` ở T003).

Phần tự động **chưa đủ** để kết luận: cần thử bật NAT cho VMnet thứ hai trong Virtual Network Editor (bước tay).

## Bước tay (người dùng)

1. Mở **VMware Workstation** → **Edit** → **Virtual Network Editor** → bấm **Change Settings** (cần quyền
   admin).
2. Bấm **Add Network…** → chọn **VMnet6** → **OK**.
3. Chọn VMnet6 trong danh sách, ở phần **VMnet Information** bấm chọn **NAT (shared host's IP address with VMs)**.
4. Quan sát và **chụp màn hình** một trong hai trường hợp:
   - (A) VMware không cho chọn NAT, hoặc báo lỗi/cảnh báo kiểu chỉ một mạng được dùng NAT, hoặc tự đổi VMnet8
     về chế độ khác → giả định **ĐÚNG**.
   - (B) VMware cho VMnet6 ở NAT trong khi VMnet8 vẫn là NAT → giả định **SAI**.
5. **KHÔNG bấm Apply/OK.** Bấm **Cancel** để huỷ, sau đó (nếu đã lỡ thêm VMnet6) chọn VMnet6 → **Remove
   Network** → **Cancel/OK** sao cho cấu hình quay về như trước. Mở lại Virtual Network Editor xác nhận VMnet8
   vẫn là NAT `192.168.111.0`.
6. Lưu ảnh vào `evidence/SPIKE-SP3/20261124-0412/` (ví dụ `vne-vmnet6-nat.png`, `vne-after-cancel.png`) và
   báo lại kết quả A hay B.

## Tiêu chí

- **Đạt** (A): chỉ VMnet8 được NAT → giữ R-19; không sửa thiết kế.
- **Không đạt** (B): cho phép nhiều NAT → theo task T001: tạo VMnet NAT riêng cho `wazuh01`, sửa research R-19,
  data-model §1 (`NAT egress`), `Get-VmxNics` trong `scripts/host/LabCommon.psm1`. (Theo chỉ đạo: dừng, báo cáo,
  không tự sửa.)

## Kết quả bước tay (2026-11-24, người dùng thực hiện)

- Thêm VMnet6 (Host-only, `192.168.133.0`) rồi chọn **NAT** → VMware báo lỗi:
  **"Cannot change network to NAT: Only one network can be set to NAT."**
  Ảnh: `evidence/SPIKE-SP3/20261124-0412/vne-only-one-nat.png`.
- Đã bấm **Cancel**; VMnet6 không còn trong danh sách. Kiểm lại sau đó: registry `VMnetConfig\vmnet8`
  `IPSubnetAddress = 192.168.111.0`, `vmnetnat.conf` `device = vmnet8`, `ip = 192.168.111.2/24`; `vmnet6` không có
  subnet → cấu hình host không đổi.

## Kết luận

**ĐẠT (trường hợp A)**: VMware Workstation 17.6.4 trên host chỉ cho **một** mạng NAT, và đó là VMnet8. Giữ
nguyên thiết kế research R-19 (VMnet8 là "mạng egress" dùng chung có kiểm soát: chỉ `wazuh01/ethernet1` khi
lab chạy; VM khác chỉ trong cửa sổ provisioning khi NIC kênh của `wazuh01` đang ngắt). Không cần sửa
research, data-model hay `LabCommon.psm1`.

## Ghi nhận cho task sau

- **T003 / C2**: `.env` → `NAT_VMNET_CIDR=192.168.111.0/24`, `NAT_VMNET_GW=192.168.111.2`, đề xuất
  `WAZUH_NAT_IP=192.168.111.10/24` (ngoài dải DHCP `.128–.254`, khác `.1` host và `.2` gateway).
- **T008 (SP1, tiêu chí e)**: `default-lease-time` = 1800 s → theo dõi `${WAZUH_NAT_IFACE}` ≥ 60 phút.
- **T043 (`lab-netcheck.ps1`, C2)**: nguồn đọc subnet thực tế đã xác định — registry
  `HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMnetLib\VMnetConfig\vmnet8\IPSubnetAddress`, `vmnetnat.conf` (`ip =`),
  `vmnetdhcp.conf` (`range`).
- **T002**: Virtual Network Editor có nút **Export…** — dùng để lưu cấu hình VMnet2–5 vào repo (đã thấy trong ảnh).
- Host có sẵn VMnet1 (host-only `192.168.75.0/24`, adapter `192.168.75.1`) của cài đặt mặc định; không thuộc
  lab, không VM lab nào được gắn vào VMnet1 (sẽ thêm kiểm tra này khi làm T043 nếu cần).
