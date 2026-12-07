# Config Baseline & Hardening Checklist

**Vai trò tài liệu**: System Administrator / Security Engineer. **Nguồn**: `docs/01-ky-thuat/versions.md` (baseline phiên
bản đã pin), `docs/01-ky-thuat/implementation.md` (lệnh cấu hình thật), `.specify/memory/constitution.md` (nguyên tắc bắt
buộc), `docs/01-ky-thuat/network/policy-matrix.md`. Đây là checklist **đã áp dụng thực tế**, không phải khuyến nghị CIS
đầy đủ (lab không chạy benchmark CIS tự động — ghi rõ để không gây hiểu nhầm đã đạt chứng nhận).

## 1. Baseline hệ điều hành (tham chiếu `versions.md`, không lặp lại số phiên bản)

| Máy | Baseline | Trạng thái |
|---|---|---|
| fw01 | OPNsense 26.7, cài từ ISO, chưa update (không có đường ra Internet) | ✅ Pin theo thiết kế |
| web01/wazuh01 | Ubuntu 22.04 LTS, cài offline, gói pin bằng `apt-mark hold` (Tailscale) | ✅ |
| dc01 | Windows Server 2022 Standard Evaluation, không Windows Update | ✅ (xem R-DC-1: hết hạn eval) |
| kali01 | Kali 2024.4, ảnh dựng sẵn, chưa cập nhật (NAT ngắt) | ✅ Có chủ đích — không phải tài sản giám sát |

## 2. Hardening đã áp dụng (theo thành phần)

| Hạng mục | Biện pháp | Bằng chứng/tham chiếu |
|---|---|---|
| Firewall mặc định | Deny-by-default cuối mỗi interface + log (P02/P06/P09/P13) | `docs/01-ky-thuat/network/policy-matrix.md` |
| Anti-lockout | Bật khi cấu hình ban đầu, tắt sau khi xác nhận quản trị qua kênh SOC/Mgmt | `docs/01-ky-thuat/runbooks/T027-fw01.md` |
| WAF | ModSecurity CRS 3.3.2, chế độ `block` (không phải detect-only) — ngoại trừ mở R-WAF-1 chưa kiểm fail-closed đầy đủ | `docs/01-ky-thuat/threat-model.md` R-WAF-1 |
| Egress wazuh01 | ufw [T2]: chỉ `tailscale0` ra tcp 443 tới dải tailnet; không mở cổng cũ 8443 | `docs/01-ky-thuat/decisions.md` 2026-11-28 |
| TLS webhook | Chỉ tin CA riêng (`SOAR_WEBHOOK_CA`), kiểm SAN, không tắt verify, không retry khi lỗi chứng chỉ | `docs/01-ky-thuat/interface/README.md` §1 |
| Quản lý bí mật | `.env`/`.env.wazuh01` không commit (`.gitignore`); gitleaks (T103) chạy trên toàn lịch sử git trước khi đẩy GitHub | `docs/01-ky-thuat/decisions.md` 2026-11-28; `.gitignore` |
| Mật khẩu AD | Đổi `DC01_USER_PASSWORD` sau sự cố lộ 18 ký tự cuối lúc debug `.env` | `docs/01-ky-thuat/decisions.md` 2026-11-30 |
| Phân quyền sudo (wazuh01) | `/etc/sudoers.d/soc-lab` NOPASSWD **giới hạn đúng script cần**, không wildcard toàn quyền | `docs/01-ky-thuat/implementation.md` §0 |
| Phân quyền sudo (nmcli, kali01) | `/etc/sudoers.d/soc-lab-nmcli` chỉ cho đúng 2 lệnh `nmcli connection up/down` | `docs/01-ky-thuat/decisions.md` 2026-11-30 |
| Phân vùng mạng (no-forward) | kali01 `net.ipv4.ip_forward=0`, `net.ipv6.conf.{all,default}.forwarding=0` (`/etc/sysctl.d/99-soc-no-forward.conf`) | `docs/01-ky-thuat/decisions.md` 2026-11-30 |
| API Wazuh (SOAR) | User `soar` role `soar_read` — chỉ đọc, ghi → 403 | `docs/01-ky-thuat/interface/README.md` §2 |
| Đồng hồ hệ thống | NTP nguồn trong lab (không ra Internet) — rủi ro lệch giờ khi host sleep đã xảy ra, có runbook xử lý | `docs/01-ky-thuat/runbooks/morning.md`; `docs/01-ky-thuat/decisions.md` 2026-12-02 |

## 3. KHÔNG áp dụng / giới hạn đã biết (ghi rõ để tránh hiểu nhầm)

- **Không chạy CIS Benchmark scanner tự động** (ví dụ CIS-CAT) trên bất kỳ VM nào — checklist này là tập hợp
  biện pháp hardening thủ công đã làm, không phải điểm số CIS compliance chính thức.
- **Windows Update / apt upgrade định kỳ**: tắt có chủ đích (lab không có Internet ở các vùng cô lập) —
  đánh đổi chấp nhận được cho mục tiêu đồ án, không phù hợp cho môi trường production thật.
- Danh sách rủi ro hardening còn mở: xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` (R-WAF-1, R-NET-1, R-AR1–5).
