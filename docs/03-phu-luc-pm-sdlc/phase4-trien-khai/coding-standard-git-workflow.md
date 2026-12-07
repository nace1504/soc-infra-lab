# Coding Standard & Git Workflow

**Vai trò tài liệu**: Tech Lead. **Nguồn**: lịch sử commit thật của repo (`git log`), `.specify/memory/constitution.md`,
`.gitignore`, cấu trúc Spec-Kit (`specs/001-soc-infra-lab/`). Tài liệu mô tả quy ước **đã áp dụng thực tế**
trong suốt dự án, không phải chuẩn lý tưởng chưa kiểm chứng.

## 1. Quy ước commit message

Quan sát từ lịch sử commit thật của repo: `<type>(<scope>): <mô tả tiếng Việt, động từ đầu câu>`.

| Type | Dùng khi |
|---|---|
| `docs` | Thêm/sửa tài liệu (phổ biến nhất trong repo này — tài liệu hoá song song triển khai) |
| `feat` / `fix` | Thêm rule/script mới, sửa bug (ví dụ sửa rule 100103/100304) |
| `chore` | Việc vụn (gitignore, dọn dẹp) |

Scope thường là thư mục/thành phần bị ảnh hưởng: `(pm)`, `(requirements)`, `(design)`, `(network)`, `(adr)`,
`(wazuh)`, `(threat-model)`. Mỗi commit gắn chuẩn attribution cuối message khi tạo qua phiên làm việc với Claude
Code (`Co-Authored-By`, `Claude-Session`).

## 2. Git workflow thực tế

- **Nhánh**: làm việc trực tiếp trên nhánh chính trong suốt giai đoạn tài liệu hoá/triển khai (dự án 2 người,
  không có PR review chính thức giữa 2 thành viên hạ tầng/SOAR vì ở 2 repo riêng biệt).
- **Bảo mật trước khi push**: `.gitignore` chặn `.env*`, khoá (`*.key`, `*.pem` trừ CA công khai đã whitelist),
  khoá SSH (`id_rsa*`, `id_ed25519*`). **Bắt buộc chạy gitleaks (T103)** trên toàn lịch sử git trước khi đẩy
  lên GitHub công khai (`docs/01-ky-thuat/decisions.md` 2026-11-28) — phát hiện IP/tên tailnet thật còn sót trong commit cũ,
  xử lý bằng thay thế placeholder (`<WAZUH_TAILNET_IP>`, …) ở bản hiện tại.
- **Danh tính commit**: khớp đúng tác giả đã thiết lập trong repo (`git config user.name/user.email` theo tác
  giả gốc), không tạo danh tính mới.

## 3. Quy ước đặt tên / cấu trúc mã

- **Rule ID Wazuh**: dải số theo kịch bản — 1001xx (S1/S2/S4 web), 1002xx (S5/S6 firewall), 1003xx (S7/S8 AD),
  100150–100152 (Active Response phụ trợ). Không tái sử dụng ID đã gán cho kịch bản khác.
- **Task ID**: `Txxx` theo `specs/001-soc-infra-lab/tasks.md`, tham chiếu xuyên suốt trong `docs/01-ky-thuat/implementation.md`,
  `docs/01-ky-thuat/runbooks/`, `docs/01-ky-thuat/decisions.md` — mọi thay đổi hạ tầng truy ngược được về task gốc.
- **Risk ID**: `R-<nhóm>-<số>` (R-AR, R-OPS, R-WAF, R-NET, R-DC, R-TEST, R-INT) — canonical tại `docs/01-ky-thuat/threat-model.md`.
- **ADR**: ghi trong `docs/01-ky-thuat/decisions.md`, mỗi dòng gắn ngày + mô tả quyết định/nguyên nhân/bằng chứng — **không
  xoá dòng cũ dù bị bác bỏ sau này** (xem mục 2026-12-03 "ĐÃ BÁC BỎ" — giữ nguyên văn kèm đính chính, để lưu quá
  trình suy luận, không chỉ kết luận cuối).
- **Spec-Kit**: `specs/001-soc-infra-lab/{spec.md,plan.md,data-model.md,research.md,quickstart.md,tasks.md}` là
  nguồn sự thật duy nhất cho yêu cầu/thiết kế gốc; thay đổi so với kế hoạch gốc đánh dấu **"Thay đổi (ngày)"**
  hoặc **"DEFERRED"** ngay tại chỗ trong `spec.md`, không tạo tài liệu thay đổi riêng rời rạc.

## 4. Coding standard cho script hạ tầng

- Script host: PowerShell, module dùng chung `LabCommon.psm1` (tránh lặp code đọc `.env`/SSH helper).
- Script VM (wazuh01): Bash, cài vào `/opt/soc-lab` qua `bootstrap-opt.sh`, quyền `root:root`.
- Mọi thay đổi cấu hình nhạy cảm (sudoers, firewall, rule) đều có **runbook kèm bước kiểm chứng** (không chỉ
  bước thực hiện) — xem mẫu tại `docs/01-ky-thuat/runbooks/`.
- Test tự động cho script/webhook nằm ở `tests/host/` (ví dụ `test_socwebhook_tls.py`).
