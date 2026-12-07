# Security Policy (nội bộ dự án)

**Vai trò tài liệu**: Security Officer. Chính sách bảo mật áp dụng cho phạm vi lab `soc-infra-lab` — tổng hợp
từ `.specify/memory/constitution.md` (nguyên tắc bắt buộc, NON-NEGOTIABLE) và thực hành đã áp dụng xuyên suốt
dự án. Không phải chính sách cấp tổ chức (dự án học thuật 2 người).

## 1. Nguyên tắc cốt lõi (trích từ constitution.md, không lặp lại toàn văn)

1. **Cô lập hoàn toàn trên VMware Workstation** (NON-NEGOTIABLE) — mọi VM trên mạng ảo cô lập, không Bridged,
   không port-forward; không traffic nào (đặc biệt traffic tấn công) ra mạng thật, trừ kênh tích hợp SOAR đã
   kiểm soát chặt (Tailscale, chỉ tailnet, egress hardening).
2. **Mọi thành phần phải log về Wazuh** (NON-NEGOTIABLE) — trừ miễn trừ có điều kiện cho kali01 (máy tấn công
   mô phỏng, không phải tài sản giám sát; bằng chứng phía attacker lấy từ output/pcap lưu evidence/).
3. **Không commit bí mật** — `.gitignore` chặn `.env*`, khoá, mật khẩu; gitleaks (T103) bắt buộc trước khi push
   công khai.

## 2. Chính sách mật khẩu/bí mật

- Mật khẩu demo AD (alice, bob, carol, it_admin) không phải mật khẩu người dùng thật — nhưng vẫn áp dụng kỷ
  luật: đổi ngay khi nghi ngờ lộ (đã xảy ra thật 30/11 — in ra lúc debug `.env`).
- TLS webhook SOAR: chỉ tin CA riêng, kiểm SAN, không tắt verify dưới bất kỳ lý do gì (kể cả debug).
- Quyền tối thiểu: user API `soar`/`soar_read` chỉ đọc; sudoers giới hạn đúng script cần, không wildcard.

## 3. Chính sách quản lý thay đổi bảo mật

Mọi thay đổi ảnh hưởng tới rule phát hiện/firewall/AD phải: (1) có bằng chứng kiểm chứng trước khi coi là hoàn
tất, (2) ghi vào `docs/01-ky-thuat/decisions.md`, (3) nếu phát hiện sai sau này, đính chính công khai (không xoá lịch sử).
Chi tiết đầy đủ: `docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/patch-change-config-mgmt.md`.

## 4. Chính sách rà soát/audit

Rà soát bí mật bắt buộc trước mỗi lần push công khai (gitleaks + đọc lại thủ công — bài học từ sự kiện IP
tailnet SOAR lộ trong LLD.md, `docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/periodic-audit-vuln-mgmt.md`). Không coi gitleaks là đủ — luôn
kèm rà soát thủ công cho văn xuôi tự do (case study, ví dụ log trích dẫn).

## 5. Phạm vi không áp dụng

Chính sách này không thay thế chính sách bảo mật của tổ chức thật (không có Nghị định 13/2023 áp dụng — không
có dữ liệu cá nhân thật). Xem `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/security-requirements.md` cho ánh xạ compliance đầy đủ.
