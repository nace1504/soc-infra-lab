# Snapshot notes: web01

## 00-os-installed — 2026-11-24 18:29:51 UTC (T023)

Chụp lúc VM **tắt** (`vmrun stop soft` → `snapshot`): `web01-Snapshot1.vmsn` 29 KB, không có `.vmem` (không kèm RAM).

| Mục | Trạng thái |
|---|---|
| OS | Ubuntu Server 22.04.5 LTS, kernel 5.15.0-119-generic; hostname `web01` |
| Phần cứng | 1 vCPU, 2048 MB, 20 GB (LVM, `ubuntu-lv` 18.2 GB); NIC e1000, MAC tĩnh |
| `.vmx` | `rtc.diffFromUTC = "0"`; `ethernet0` VMnet3 `startConnected=TRUE` (`00:50:56:0A:03:03`); `ethernet1` NAT `startConnected=FALSE` (`00:50:56:0A:03:08`); CD `sata0:1.startConnected=FALSE` |
| Mạng | `ens32` `10.10.20.10/24`, default via `10.10.20.254`, DNS `10.10.20.254`; `ens33` UP **không địa chỉ, không DHCP** (`/etc/netplan/60-soc-web01-nat.yaml`) → carrier đọc được (0 khi ngắt) |
| SSH | user `nguyen`, chỉ khoá `soc-lab_ed25519`; `PasswordAuthentication no` + `KbdInteractiveAuthentication no` (`/etc/ssh/sshd_config.d/10-soc-nopass.conf`); host key ed25519 `SHA256:b4lg41PvQT8/SKQWm3jsYtKCU0nY3LQu3u05E8nDCTM` |
| Gói | chưa `apt update` (cài offline); snap nền `core20`, `lxd`, `snapd` |
| Kiểm trước khi chụp | SSH khoá BatchMode OK; đăng nhập không khoá → exit 255 `Permission denied (publickey)`; lab-netcheck `-Vms wazuh01,web01`: mọi mục web01 PASS (`nat-state-readable` carrier ens33=0, `vmx-startConnected-false`, `only-wazuh01-on-nat`); lệch giờ +0.58…+0.71 s (≤ 2 s) |
| Chưa làm | Nginx/ModSecurity/DVWA, agent Wazuh, netplan DHCP cho cửa sổ provisioning, chrony (T037) |
| Bằng chứng | `evidence/T023/20261124-1727/` (`vmx-prep.txt`, `console-facts.png`, `installer-storage.png`, `web01-nic1-mac.png`, `web01-nic2-mac.png`), `evidence/T023/20261124-1828/finish.txt`, `evidence/T023/20261124-1829/lab-netcheck.txt` |

Khôi phục: chưa có dịch vụ web; NIC NAT ngắt mặc định — mở bằng `lab-provision.ps1 -Open -Vm web01`.

## 20-demo-ready — 2026-11-26 00:58 UTC — sẵn sàng demo (sau chế độ nhanh qua đêm)

Chụp lúc VM **tắt**, không kèm RAM; `vmrun stop soft` (tắt ~5 s). NIC NAT `ethernet1` ngắt (mặc định).

Trạng thái (sau T046–T054): Nginx `:80` → Apache `127.0.0.1:8080` **mod_security2 2.9.5 + OWASP CRS 3.3.2** + **DVWA**
(MariaDB); agent Wazuh 4.14.11 → `10.10.40.10`; localfiles nginx/apache access + apache error. Kịch bản đạt 3/3:
S1 (SQLi → 100101/100110), S2 (XSS → 100103), S4 (brute force /login.php → 100120).

## 30-soar-connected — 2026-11-27 19:16 UTC — webhook HTTPS thật tới SOAR

Chụp lúc **cả lab tắt**, không kèm RAM (`.vmsn` ~29 KB, không `.vmem` mới). Tắt mềm theo thứ tự kali01 → web01 →
wazuh01 → fw01 (dc01 đã tắt sẵn), không hard stop. Không xoá snapshot nào.

Tắt bằng `ssh … sudo -S systemd-run --no-block systemctl poweroff` (tắt sau 13 s). Cấu hình web01 **không đổi** so với
`20-demo-ready` (WAF + DVWA + agent). Mốc chung của lab: webhook HTTPS thật tới SOAR, CA nhóm SOAR đã cài trên wazuh01,
NIC NAT wazuh01 tự nối; **chưa sửa lỗi 500 phía SOAR**. NIC NAT `ethernet1` của web01 vẫn ngắt (mặc định).
