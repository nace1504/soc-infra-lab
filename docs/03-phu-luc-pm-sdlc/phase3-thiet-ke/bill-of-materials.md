# Bill of Materials (BOM)

**Vai trò tài liệu**: System/Infra Architect. **Nguồn**: `docs/01-ky-thuat/architecture.md` §2–3, `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md`,
`docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/business-case.md` (cost $0), `docs/01-ky-thuat/network/vmnet-config.md`.

## 1. Phần cứng (host vật lý)

| Hạng mục | Thông số | Ghi chú |
|---|---|---|
| Máy chủ host | Máy cá nhân, Windows, 16 GB RAM danh nghĩa | RAM khả dụng thực tế đo được **13,7 GB** — ràng buộc chính buộc chạy 1 profile VM/lúc |
| Ảo hoá | VMware Workstation | Không license (dùng bản cá nhân có sẵn) |

## 2. Máy ảo (software-defined compute)

| VM | vCPU | RAM | Vai trò | Hệ điều hành |
|---|---|---|---|---|
| fw01 | 1 | 2 GB | Router + Firewall (4 vùng) | OPNsense 26.7 (FreeBSD 15.1-RELEASE-p1) |
| web01 | 1 | 2 GB | DMZ — nginx reverse proxy + DVWA | (theo `architecture.md` §3) |
| dc01 | 2 | 3 GB | Internal — Active Directory Domain Services | Windows Server 2022 Standard **Evaluation**, build 20348.587 |
| wazuh01 | 2 | 4 GB | SOC/Mgmt — SIEM all-in-one | Ubuntu 22.04 |
| kali01 | 2 | 2 GB | WAN-sim — máy tấn công mô phỏng (dual-homed) | Kali Linux 2024.4 |
| **Tổng** | **8** | **13 GB** | | (khớp ràng buộc 13,7 GB RAM khả dụng) |

## 3. Phần mềm / thành phần chính

| Phần mềm | Phiên bản | Chạy trên | Giấy phép |
|---|---|---|---|
| OPNsense | 26.7 | fw01 | Mã nguồn mở (BSD) |
| Wazuh (indexer + manager + dashboard) | 4.14.11-1 | wazuh01 | Mã nguồn mở (GPL v2) |
| Filebeat | 7.10.2-2 | wazuh01 | Mã nguồn mở (Elastic/Apache 2.0, bản cũ) |
| nginx + mod_security2 | 2.9.5 + OWASP CRS 3.3.2 | web01 | Mã nguồn mở |
| DVWA | (theo cấu hình repo) | web01 | Mã nguồn mở (GPL) |
| Windows Server | 2022 Standard **Evaluation** | dc01 | Microsoft Evaluation (hạn 180 ngày — xem R-DC-1, cần gia hạn trước 2027-05-24, `decisions.md` 2026-11-27) |
| Kali Linux | 2024.4 | kali01 | Mã nguồn mở |
| Tailscale | (free-tier) | wazuh01 ↔ SOAR | Free tier — SP4 trong `docs/01-ky-thuat/spikes/` |
| VMware Workstation | (bản cá nhân host) | host | Không thuộc chi phí dự án |

## 4. Mạng ảo / overlay (không phải vật lý, liệt kê để đầy đủ BOM hạ tầng)

Xem chi tiết subnet tại `docs/03-phu-luc-pm-sdlc/phase3-thiet-ke/ip-plan-zoning.md` §2: VMnet2 (WAN-sim), VMnet3 (DMZ), VMnet4 (Internal),
VMnet5 (SOC/Mgmt), VMnet8 (NAT egress) + overlay Tailscale (100.64.0.0/10).

## 5. Chi phí

Theo `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/business-case.md`: toàn bộ hạng mục trên có chi phí **$0** — mọi phần mềm dùng bản mã nguồn mở,
evaluation hoặc free-tier; không mua license thương mại. Chi phí thực tế của dự án là thời gian (xem
`docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/scope-budget.md`).

## 6. Rủi ro liên quan vòng đời license (tham chiếu)

- R-DC-1 (Windows Server Evaluation hết hạn 180 ngày) — xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`.
- Tailscale free-tier giới hạn số thiết bị/tính năng — SP4 (`docs/01-ky-thuat/spikes/SP4-*.md`) ghi nhận "partial" do giới
  hạn này, không phải lỗi kỹ thuật.
