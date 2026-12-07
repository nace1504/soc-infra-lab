# Asset Inventory

**Vai trò tài liệu**: Asset Manager. Kiểm kê tài sản của dự án (hạ tầng + thông tin), bổ sung góc nhìn "asset
management" cho đầy đủ danh mục — không lặp lại chi tiết kỹ thuật đã có ở `docs/03-phu-luc-pm-sdlc/phase3-thiet-ke/bill-of-materials.md`
(phần cứng/phần mềm) và `docs/03-phu-luc-pm-sdlc/phase3-thiet-ke/ip-plan-zoning.md` (địa chỉ IP).

## 1. Tài sản hạ tầng (tham chiếu BOM, không lặp lại)

Xem `docs/03-phu-luc-pm-sdlc/phase3-thiet-ke/bill-of-materials.md` — 5 VM, phần mềm chính, chi phí $0.

## 2. Tài sản thông tin (information assets) — kiểm kê bổ sung

| Tài sản | Phân loại | Chủ sở hữu | Nơi lưu | Mức nhạy cảm |
|---|---|---|---|---|
| Mã nguồn/script hạ tầng | Tài sản trí tuệ dự án | Hữu | git repo (công khai) | Thấp (mã nguồn mở theo tinh thần đồ án) |
| Tài liệu thiết kế/vận hành (`docs/`) | Tài sản tri thức | Hữu | git repo (công khai) | Thấp |
| `.env`/`.env.wazuh01` (bí mật vận hành) | Bí mật | Hữu | Ngoài git, trên host/VM | **Cao** |
| CA private key (nếu có, `SOC-AIsoar-Lab-CA`) | Khoá mật mã | Nhóm SOAR (Quang) phát hành CA | Ngoài git (chỉ public cert `soar-ca.pem` trong repo) | **Cao** |
| Evidence kiểm thử (`evidence/`) | Bằng chứng/audit trail | Hữu | git repo (công khai, đã rà soát gitleaks) | Thấp (đã redact IP/tên thật) |
| Snapshot VM | Trạng thái hệ thống | Hữu | Local host (không trong git) | Trung bình (có thể chứa cache mật khẩu — xem `docs/03-phu-luc-pm-sdlc/phase8-ket-thuc/data-disposal-certificate.md`) |
| Tài khoản AD demo (alice, bob, carol, it_admin) | Danh tính | Hữu | dc01 | Thấp (không phải người thật) |

## 3. Phân loại theo mức nhạy cảm (tổng hợp)

- **Cao**: `.env*`, private key — không commit, nằm ngoài phạm vi quản lý tài liệu công khai.
- **Trung bình**: snapshot VM, mật khẩu demo AD — có kỷ luật xử lý khi phát hiện lộ (đã xảy ra thật, xem
  `docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/incident-response-playbook.md` §2.2).
- **Thấp**: mã nguồn, tài liệu, evidence (đã redact) — công khai trên GitHub theo tinh thần đồ án mã nguồn mở.

## 4. Đầu mối chịu trách nhiệm

Xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/raci-matrix.md` và `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/stakeholder-register.md` cho phân công trách nhiệm chi tiết theo từng
hạng mục công việc — không lặp lại ở đây.
