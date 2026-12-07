# Security Architecture

**Vai trò tài liệu**: Security Architect. **Nguồn**: `docs/01-ky-thuat/threat-model.md` (STRIDE + rủi ro), `docs/01-ky-thuat/architecture.md`,
`docs/01-ky-thuat/network/policy-matrix.md`, `docs/01-ky-thuat/decisions.md` (ADR-63). Tài liệu này trình bày các lớp phòng thủ
(defense-in-depth) đã triển khai thực tế, không lặp lại chi tiết STRIDE từng thành phần (xem `threat-model.md` §3).

## 1. Mô hình phòng thủ theo lớp

| Lớp | Kiểm soát | Thành phần | Trạng thái |
|---|---|---|---|
| Network perimeter | Zoning + ACL quick-match, mặc định block+log | `fw01` (OPNsense), 15 policy P01–P15 | ✅ Hoạt động, kiểm T028 |
| Application (WAF) | ModSecurity CRS 3.3.2, chế độ `block` | web01 (nginx reverse proxy + DVWA) | ✅ Hoạt động — 2 rule đã vá FP (100103) |
| Host/Endpoint | Active Response tự động (firewall-drop Linux, netsh Windows) | web01 (agent 001), dc01 (agent 002) | ✅ ADR-63: 5 rule trigger AR |
| Detection (SIEM) | Wazuh manager + 15 rule tùy chỉnh (100101–100305) + decoder | wazuh01 | ✅ 7/7 kịch bản xác nhận |
| Identity (AD) | Nhóm đặc quyền giám sát (4728/4732/4756), tạo user giám sát (4720) | dc01 | ✅ Rule 100304 đã vá anchor regex |
| Response tự động hoá (SOAR) | Webhook HTTPS + TLS CA riêng, lọc rule_id, retry | wazuh01 → SOAR (Quang, repo riêng) | ✅ TLS/SAN xác thực, ⚠️ R-INT-1 chưa xác minh end-to-end |
| Egress control | `harden-egress.sh`, chỉ tailnet 443 + NAT provisioning | wazuh01 | ✅ `egress-check.sh` PASS |

## 2. Nguyên tắc kiến trúc áp dụng

- **Zero trust liên-vùng**: không có đường L2 trực tiếp giữa các vùng (VMnet host-only, không DHCP) — mọi
  traffic liên vùng bắt buộc qua `fw01`, log mặc định bật ở rule block cuối mỗi interface.
- **Fail-closed có ghi chú ngoại lệ**: CRS WAF mặc định `block` (không phải `detect-only`) — xem R-WAF-1
  (`threat-model.md`), còn mở (chưa kiểm T056/T058/T059, DEFERRED).
- **Defense ở tầng phát hiện lẫn tầng phản ứng**: Active Response không thay thế ACL — nó bổ sung phản ứng
  tức thời (chặn IP 15 phút) khi SIEM phát hiện ngưỡng tấn công, trong khi ACL vẫn chặn tĩnh theo zoning.
- **Giảm thiểu false positive có bằng chứng đo lường**: mọi thay đổi rule phát hiện (100103, 100304) đều có
  hồi quy trước/sau ghi lại ở `docs/01-ky-thuat/design/LLD.md` §4.3–4.4, không chỉ "sửa rồi tin".
- **Tách kênh quản trị khỏi kênh dữ liệu**: SOC/Mgmt (VMnet5) là vùng duy nhất có host virtual adapter —
  quản trị viên vào qua đây (P10/P10k/P11), không qua đường tấn công mô phỏng.

## 3. Rủi ro bảo mật còn mở (tham chiếu, không lặp lại chi tiết)

Xem bảng tổng hợp đầy đủ tại `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` và `docs/01-ky-thuat/threat-model.md` §6. Rủi ro chưa đóng tại
thời điểm viết tài liệu này: R-AR1–R-AR5 (Active Response/Four-Eyes), R-OPS1–R-OPS2, R-DC-1, R-NET-1, R-INT-1
(webhook SOAR end-to-end chưa xác minh thật).

## 4. Ánh xạ compliance (tham chiếu)

Chi tiết đầy đủ ISO 27001 Annex A / NIST CSF 2.0 / TCVN 11930 / Nghị định 13/2023: `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/security-requirements.md`.
