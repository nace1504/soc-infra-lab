# Cấu hình mạng ảo VMware (VMnet) của lab

**Task**: T002 · **Nguồn sự thật**: `specs/001-soc-infra-lab/data-model.md` §1 · **Trạng thái**: ✅ ĐẠT (2026-11-24)
**Export cấu hình**: `configs/vmware/vmnet-export.reg` (registry hive nhị phân `regf` do Virtual Network Editor
→ Export… sinh ra; nhập lại bằng Virtual Network Editor → Import…; đã kiểm: không có MAC, tên user hay đường dẫn)

## Cấu hình mong muốn

| VMnet | Vùng | Kiểu | Subnet | Mask | Host virtual adapter | DHCP của VMware |
|---|---|---|---|---|---|---|
| VMnet2 | WAN-sim | Host-only | `10.10.10.0` | `255.255.255.0` | **không** | **tắt** |
| VMnet3 | DMZ | Host-only | `10.10.20.0` | `255.255.255.0` | **không** | **tắt** |
| VMnet4 | Internal | Host-only | `10.10.30.0` | `255.255.255.0` | **không** | **tắt** |
| VMnet5 | SOC/Mgmt | Host-only | `10.10.40.0` | `255.255.255.0` | **có** — host = `10.10.40.1` | **tắt** |
| VMnet8 | NAT egress | NAT (có sẵn) | `192.168.111.0` | `255.255.255.0` | có (mặc định) | bật (mặc định) — **giữ nguyên** |

Không đụng tới: VMnet0 (Bridged, không VM lab nào dùng), VMnet1 (host-only mặc định `192.168.75.0`, không VM lab
nào dùng), VMnet8 (chỉ dùng như SP3 đã ghi).

"Host-only + bỏ host virtual adapter" = mạng L2 cô lập hoàn toàn: host không có IP trên đó, nên lưu lượng giữa
các vùng bắt buộc đi qua `fw01` (research R-03).

## Bước thực hiện (tay, trong Virtual Network Editor)

1. Tắt mọi VM đang chạy. VMware Workstation → **Edit → Virtual Network Editor** → **Change Settings** (quyền admin).
2. Với **từng** VMnet2, VMnet3, VMnet4 (lần lượt):
   1. **Add Network…** → chọn VMnet tương ứng → **OK**.
   2. Chọn VMnet đó trong danh sách → **Host-only (connect VMs internally in a private network)**.
   3. **Bỏ tích** "Connect a host virtual adapter to this network".
   4. **Bỏ tích** "Use local DHCP service to distribute IP address to VMs".
   5. **Subnet IP** và **Subnet mask** theo bảng trên.
3. Với **VMnet5**: như bước 2, nhưng **giữ tích** "Connect a host virtual adapter to this network"
   (vẫn **bỏ tích** DHCP); Subnet `10.10.40.0` / `255.255.255.0`.
4. Không thay đổi VMnet0, VMnet1, VMnet8.
5. Bấm **Apply**, chờ VMware dựng lại mạng ảo, rồi **OK**.
6. Mở lại Virtual Network Editor → **Export…** → lưu file vào
   `configs/vmware/vmnet-export.txt` (trong repo); chụp ảnh danh sách mạng, lưu vào
   `evidence/T002-vmnet/<YYYYMMDD-HHMM>/vne-list.png`.
7. Báo lại để chạy kiểm tra tự động (registry `VMnetLib\VMnetConfig`, `vmnetdhcp.conf`, IP của host adapter,
   che MAC trong bản export trước khi lưu vào repo).

## Kết quả kiểm tra (2026-11-24, tự động, chỉ đọc)

Bằng chứng: `evidence/T002-vmnet/20261124-0502/` — `vne-list.png` (ảnh Virtual Network Editor sau khi áp dụng),
`registry.txt`, `vmnetdhcp-subnets.txt`, `vmnetnat.txt`, `host-adapters.txt`.

| Yêu cầu | Thực tế | Kết quả |
|---|---|---|
| VMnet2 `10.10.10.0/24`, không host adapter, DHCP tắt | registry `IPSubnetAddress=10.10.10.0`, mask `/24`, không có subkey `Adapter`; không có `subnet 10.10.10.0` trong `vmnetdhcp.conf`; không có adapter VMnet2 trên host; VNE: Custom, DHCP `-` | ✅ |
| VMnet3 `10.10.20.0/24`, không host adapter, DHCP tắt | như trên với `10.10.20.0` | ✅ |
| VMnet4 `10.10.30.0/24`, không host adapter, DHCP tắt | như trên với `10.10.30.0` | ✅ |
| VMnet5 `10.10.40.0/24`, có host adapter `10.10.40.1`, DHCP tắt | registry `IPSubnetAddress=10.10.40.0`, subkey `Adapter{UseAdapter=1}`; không có `subnet 10.10.40.0` trong `vmnetdhcp.conf`; host adapter `VMware Network Adapter VMnet5` = `10.10.40.1` (Up); VNE: Host-only, Connected, DHCP `-` | ✅ |
| VMnet8 vẫn NAT `192.168.111.0` | registry `192.168.111.0`; `vmnetnat.conf` `device = vmnet8`, `ip = 192.168.111.2/24`; adapter host `192.168.111.1`; VNE: NAT | ✅ |
| Không còn VMnet6 | key `vmnet6` không có subnet (giống các VMnet chưa dùng); không có trong VNE | ✅ |
| Không VMnet nào khác thay đổi | VMnet0 Bridged, VMnet1 Host-only `192.168.75.0` như trước | ✅ |

Ghi chú:
- Virtual Network Editor hiển thị VMnet2–4 là **Custom** (host-only không có host adapter) — đúng ý đồ thiết kế.
- Host vẫn có adapter VMnet1 (`192.168.75.1`) và VMnet8 (`192.168.111.1`) của cài đặt mặc định; VM lab không
  được gắn vào VMnet1 (sẽ kiểm trong `lab-netcheck.ps1`, T043).
