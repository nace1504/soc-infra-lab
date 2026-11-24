# Snapshot notes: wazuh01

## 00-os-installed — 2026-11-24 09:14–09:22 UTC (T003)

Chụp lúc VM đang chạy (kèm RAM), bằng `vmrun -T ws snapshot <vmx> 00-os-installed`.

| Mục | Trạng thái |
|---|---|
| OS | Ubuntu Server 22.04 LTS, hostname `wazuh01`, TZ `Etc/UTC` |
| Phần cứng | 2 vCPU, 4096 MB, 60 GB; NIC e1000 |
| `.vmx` | `ethernet0` → VMnet5 (custom); `ethernet1` → NAT (VMnet8), `startConnected = "FALSE"`; `rtc.diffFromUTC = "0"` (docs/vm-build-notes.md §1) |
| Tài khoản | `nguyen` (sudo cần mật khẩu), đăng nhập SSH bằng khoá `soc-lab_ed25519` |
| NIC | `ens32` = NIC1 VMnet5 `10.10.40.10/24`; `ens33` = NIC2 NAT `192.168.111.10/24` tĩnh, `dhcp4: false` |
| Netplan | chỉ `/etc/netplan/50-lab.yaml` (render từ `configs/wazuh01-os/netplan/50-lab.yaml.tmpl`, `--check` PASS); `50-cloud-init.yaml` cũ ở `/var/backups/soc-lab/netplan/`; cloud-init tắt cấu hình mạng (`99-soc-lab-disable-network-config.cfg`) |
| Route | NIC1: 3 route lab `10.10.{10,20,30}.0/24 via 10.10.40.254`, không default. NIC2 kết nối → đúng 1 `default via 192.168.111.2 dev ens33`; ngắt → không default |
| `/opt/soc-lab` | cài bằng `bootstrap-opt.sh`, `root:root`, không file nào ghi được bởi nhóm/người khác; `.env.wazuh01` 600 |
| sudoers | `/etc/sudoers.d/soc-lab` (440): NOPASSWD cho `nguyen` chỉ với `egress-check.sh` (chưa có — T014) và `render-netplan.sh --check|--apply` |
| Đồng hồ | khớp UTC host (lệch 0 s); chưa có NTP (`fw01` chưa dựng) |
| Trạng thái lúc chụp | NIC2 **ngắt**; chưa có ufw/Tailscale/Wazuh; chưa có egress hardening |
| Bằng chứng | `evidence/T003/20261124-0907/` (`ip-route-nic2-toggle.txt`, `netplan-check.txt`, `no-dhcp-ens33.txt`, `opt-perms.txt`, `after-rtc-reboot.txt`) |

Lưu ý khi khôi phục: snapshot này **chưa có biện pháp bù egress** — không chạy `lab-up.ps1` (không kết nối
`ethernet1`) từ snapshot này cho tới khi qua Phase 1 (snapshot `05-egress-hardened`, T018).
