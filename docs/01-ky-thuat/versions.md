# Phiên bản phần mềm đã pin

Mỗi dòng: thành phần, phiên bản cài thật, nguồn, cách giữ (pin/hold), task, bằng chứng. Nâng cấp chỉ làm trong
cửa sổ provisioning và cập nhật bảng này (constitution: không dùng "latest").

| Thành phần | Máy | Phiên bản | Nguồn | Pin | Task | Bằng chứng |
|---|---|---|---|---|---|---|
| VMware Workstation Pro | host | 17.6.4 build-24832109 | — | — | T001 | `evidence/SPIKE-SP3/20261124-0412/vmware-version.txt` |
| Ubuntu Server | `wazuh01` | 22.04 LTS (jammy), kernel 5.15.0-119-generic | ISO | — | T003 | `evidence/ISO/20261124-0440/sha256.txt`, `evidence/T005/20261124-1008/machines-wazuh01.png` |
| Ubuntu Server | `web01` | 22.04.5 LTS, kernel 5.15.0-119-generic; snap nền có sẵn: core20 20240416, lxd 5.0.3-80aeff7, snapd 2.63 (không chọn thêm) | ISO `ubuntu-22.04.5-live-server-amd64.iso` (cài offline) | — (chưa apt update — không có mạng lúc cài) | T023 | `evidence/T023/20261124-1727/console-facts.png`, `docs/01-ky-thuat/snapshots/web01.md` |
| Kali Linux | `kali01` | **2024.4** (Kali Rolling, ảnh VMware amd64 ngày 2024-11-30) | ảnh dựng sẵn `kali-linux-2024.4-vmware-amd64` (kali.org) | chưa cập nhật (NAT ngắt) | T025 | `evidence/T025/20261125-1117/vmx-prep.txt` |
| Windows Server | `dc01` | 2022 Standard **Evaluation** (Desktop Experience), build **20348.587**; Licensed eval 180 ngày từ 2026-11-25 (→ ~2027-05-24), rearm còn 6 | ISO `SERVER_EVAL_x64FRE_en-us.iso` (SHA-256 `evidence/ISO/20261124-0440/sha256.txt`) | không Windows Update (không có mạng) | T024 | `evidence/T024/20261125-1144/os-facts.png`, `slmgr-activated.png`, `docs/01-ky-thuat/snapshots/dc01.md` |
| OPNsense | `fw01` | **26.7** (amd64), base **FreeBSD 15.1-RELEASE-p1** | ISO `OPNsense-26.7-dvd-amd64.iso` (SHA-256 `evidence/ISO/20261124-0440/sha256.txt`) | chưa cập nhật (không có đường ra Internet; cập nhật = gói tải trên host, T011/SP6) | T022 | `evidence/T022/20261124-1650/shell-checks.png` (`uname -r` = `15.1-RELEASE-p1`), `assign-interfaces.png` (`OPNsense 26.7 (amd64)`) |
| Wazuh (indexer, manager, dashboard) + Filebeat | `wazuh01` | **4.14.11-1** (filebeat 7.10.2-2) | installer `packages.wazuh.com/4.14/wazuh-install.sh` (assisted, từng thành phần) | `apt-mark hold`; repo Wazuh tắt sau cài | T032 | `evidence/T031-T033/20261125-1951/services.txt` |
| Tailscale | `wazuh01` | **1.104.7** (long `1.104.7-tfb3b9b296-g0651cc45e`, go1.27.4) | apt `https://pkgs.tailscale.com/stable/ubuntu jammy/main` | `apt-mark hold tailscale` | T005 | `evidence/T005/20261124-1008/t005-verify.txt` |

## Khoá ký repo apt

| Repo | Keyring | Fingerprint |
|---|---|---|
| pkgs.tailscale.com (stable) | `/usr/share/keyrings/tailscale-archive-keyring.gpg` | `2596 A99E AAB3 3821 893C 0A79 458C A832 957F 5868` (Tailscale Inc. Package repository signing key, rsa4096 2020-02-25) |

## Ghi chú

- `tailscale` đang **hold**: `apt upgrade` / unattended-upgrades không nâng. Nâng cấp = `apt-mark unhold` trong
  cửa sổ provisioning → cài bản cụ thể → `apt-mark hold` → cập nhật bảng.
- Repo Tailscale được thêm qua `scripts/wazuh01/tailscale-join.sh` (`apt-get update` chỉ đọc list của repo này).
