# Quy trình Kỹ thuật (Hardening / Coding Standard / Detection Engineering Lifecycle)

> Tài liệu này gộp nội dung từ 3 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/04-trien-khai/quy-trinh-ky-thuat.md -->

# Config Baseline & Hardening Checklist

**Vai trò tài liệu**: System Administrator / Security Engineer. **Nguồn**: `docs/phu-luc/phien-ban-va-tien-do.md` (baseline phiên
bản đã pin), `docs/04-trien-khai/trien-khai-cau-hinh.md` (lệnh cấu hình thật), `.specify/memory/constitution.md` (nguyên tắc bắt
buộc), `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`. Đây là checklist **đã áp dụng thực tế**, không phải khuyến nghị CIS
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
| Firewall mặc định | Deny-by-default cuối mỗi interface + log (P02/P06/P09/P13) | `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md` |
| Anti-lockout | Bật khi cấu hình ban đầu, tắt sau khi xác nhận quản trị qua kênh SOC/Mgmt | `docs/phu-luc/runbook-chi-tiet.md` |
| WAF | ModSecurity CRS 3.3.2, chế độ `block` (không phải detect-only) — ngoại trừ mở R-WAF-1 chưa kiểm fail-closed đầy đủ | `docs/phu-luc/mo-hinh-moi-de-doa.md` R-WAF-1 |
| Egress wazuh01 | ufw [T2]: chỉ `tailscale0` ra tcp 443 tới dải tailnet; không mở cổng cũ 8443 | `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-28 |
| TLS webhook | Chỉ tin CA riêng (`SOAR_WEBHOOK_CA`), kiểm SAN, không tắt verify, không retry khi lỗi chứng chỉ | `docs/phu-luc/interface-tich-hop-soar.md` §1 |
| Quản lý bí mật | `.env`/`.env.wazuh01` không commit (`.gitignore`); gitleaks (T103) chạy trên toàn lịch sử git trước khi đẩy GitHub | `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-28; `.gitignore` |
| Mật khẩu AD | Đổi `DC01_USER_PASSWORD` sau sự cố lộ 18 ký tự cuối lúc debug `.env` | `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-30 |
| Phân quyền sudo (wazuh01) | `/etc/sudoers.d/soc-lab` NOPASSWD **giới hạn đúng script cần**, không wildcard toàn quyền | `docs/04-trien-khai/trien-khai-cau-hinh.md` §0 |
| Phân quyền sudo (nmcli, kali01) | `/etc/sudoers.d/soc-lab-nmcli` chỉ cho đúng 2 lệnh `nmcli connection up/down` | `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-30 |
| Phân vùng mạng (no-forward) | kali01 `net.ipv4.ip_forward=0`, `net.ipv6.conf.{all,default}.forwarding=0` (`/etc/sysctl.d/99-soc-no-forward.conf`) | `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-30 |
| API Wazuh (SOAR) | User `soar` role `soar_read` — chỉ đọc, ghi → 403 | `docs/phu-luc/interface-tich-hop-soar.md` §2 |
| Đồng hồ hệ thống | NTP nguồn trong lab (không ra Internet) — rủi ro lệch giờ khi host sleep đã xảy ra, có runbook xử lý | `docs/06-van-hanh/huong-dan-van-hanh.md`; `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-02 |

## 3. KHÔNG áp dụng / giới hạn đã biết (ghi rõ để tránh hiểu nhầm)

- **Không chạy CIS Benchmark scanner tự động** (ví dụ CIS-CAT) trên bất kỳ VM nào — checklist này là tập hợp
  biện pháp hardening thủ công đã làm, không phải điểm số CIS compliance chính thức.
- **Windows Update / apt upgrade định kỳ**: tắt có chủ đích (lab không có Internet ở các vùng cô lập) —
  đánh đổi chấp nhận được cho mục tiêu đồ án, không phù hợp cho môi trường production thật.
- Danh sách rủi ro hardening còn mở: xem `docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md` (R-WAF-1, R-NET-1, R-AR1–5).


---

<!-- Nguồn gốc: docs/04-trien-khai/quy-trinh-ky-thuat.md -->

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
  lên GitHub công khai (`docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-28) — phát hiện IP/tên tailnet thật còn sót trong commit cũ,
  xử lý bằng thay thế placeholder (`<WAZUH_TAILNET_IP>`, …) ở bản hiện tại.
- **Danh tính commit**: khớp đúng tác giả đã thiết lập trong repo (`git config user.name/user.email` theo tác
  giả gốc), không tạo danh tính mới.

## 3. Quy ước đặt tên / cấu trúc mã

- **Rule ID Wazuh**: dải số theo kịch bản — 1001xx (S1/S2/S4 web), 1002xx (S5/S6 firewall), 1003xx (S7/S8 AD),
  100150–100152 (Active Response phụ trợ). Không tái sử dụng ID đã gán cho kịch bản khác.
- **Task ID**: `Txxx` theo `specs/001-soc-infra-lab/tasks.md`, tham chiếu xuyên suốt trong `docs/04-trien-khai/trien-khai-cau-hinh.md`,
  `docs/06-van-hanh/huong-dan-van-hanh.md`, `docs/phu-luc/nhat-ky-quyet-dinh.md` — mọi thay đổi hạ tầng truy ngược được về task gốc.
- **Risk ID**: `R-<nhóm>-<số>` (R-AR, R-OPS, R-WAF, R-NET, R-DC, R-TEST, R-INT) — canonical tại `docs/phu-luc/mo-hinh-moi-de-doa.md`.
- **ADR**: ghi trong `docs/phu-luc/nhat-ky-quyet-dinh.md`, mỗi dòng gắn ngày + mô tả quyết định/nguyên nhân/bằng chứng — **không
  xoá dòng cũ dù bị bác bỏ sau này** (xem mục 2026-12-03 "ĐÃ BÁC BỎ" — giữ nguyên văn kèm đính chính, để lưu quá
  trình suy luận, không chỉ kết luận cuối).
- **Spec-Kit**: `specs/001-soc-infra-lab/{spec.md,plan.md,data-model.md,research.md,quickstart.md,tasks.md}` là
  nguồn sự thật duy nhất cho yêu cầu/thiết kế gốc; thay đổi so với kế hoạch gốc đánh dấu **"Thay đổi (ngày)"**
  hoặc **"DEFERRED"** ngay tại chỗ trong `spec.md`, không tạo tài liệu thay đổi riêng rời rạc.

## 4. Coding standard cho script hạ tầng

- Script host: PowerShell, module dùng chung `LabCommon.psm1` (tránh lặp code đọc `.env`/SSH helper).
- Script VM (wazuh01): Bash, cài vào `/opt/soc-lab` qua `bootstrap-opt.sh`, quyền `root:root`.
- Mọi thay đổi cấu hình nhạy cảm (sudoers, firewall, rule) đều có **runbook kèm bước kiểm chứng** (không chỉ
  bước thực hiện) — xem mẫu tại `docs/06-van-hanh/huong-dan-van-hanh.md`.
- Test tự động cho script/webhook nằm ở `tests/host/` (ví dụ `test_socwebhook_tls.py`).


---

<!-- Nguồn gốc: docs/04-trien-khai/quy-trinh-ky-thuat.md -->

# Detection Engineering Lifecycle

**Vai trò tài liệu**: Detection Engineer. `docs/phu-luc/nhat-ky-quyet-dinh.md` đã ghi lại *lịch sử* 2 lần tune rule
thật (100103, 100304) như sự kiện theo ngày. Tài liệu này **khái quát hoá** quá trình đó thành quy trình lặp
lại được, dùng cho rule tiếp theo cần tune — không lặp lại chi tiết kỹ thuật (xem `docs/03-phan-tich-thiet-ke/thiet-ke-chi-tiet-he-thong.md`
§4.3–4.4 cho case study đầy đủ).

## Vòng đời 7 bước (rút ra từ 2 lần làm thật)

```mermaid
flowchart LR
    A["1. Giả thuyết\n(nghi ngờ rule có vấn đề)"] --> B["2. Thu thập bằng chứng\n(alert thật, không suy luận)"]
    B --> C["3. Xác định nguyên nhân gốc\n(so khớp match condition với log)"]
    C --> D["4. Viết fix"]
    D --> E["5. Kiểm bằng wazuh-logtest\n(trước khi deploy)"]
    E --> F["6. Deploy + hồi quy toàn bộ\n(không chỉ rule vừa sửa)"]
    F --> G["7. Ghi ADR + cập nhật catalog"]
```

## Chi tiết từng bước (nguyên tắc rút ra, không phải lý thuyết suông)

### Bước 1–2: Giả thuyết + bằng chứng — **bài học quan trọng nhất từ BUG-04**
Không kết luận nguyên nhân chỉ từ suy luận tài liệu/kinh nghiệm chung. Luôn lấy **alert thật** từ
`alerts/*.json` hoặc evidence log trước khi tin một giả thuyết. BUG-04 (chẩn đoán "log_format sai") sai chính
vì bỏ qua bước này — xem `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-12-03/04.

### Bước 3: Xác định nguyên nhân gốc
Với rule dựa trên match string/regex (như 100103, 100304): kiểm **chính xác** chuỗi match đang dùng so với các
dòng log gây FP — phân loại FP theo pattern (ví dụ 100103: 25 FP ban đầu được phân loại thành nhiều nhóm trước
khi quyết định fix).

### Bước 4: Viết fix
Hai dạng fix đã áp dụng thật:
- **Neo theo ID cụ thể thay vì match tự do** (100103: `<match>XSS</match>` → `<match>id "941</match>`).
- **Anchor regex đầy đủ** (100304: thêm `^...$` cho từng nhánh OR).

### Bước 5: Kiểm bằng `wazuh-logtest` trước khi deploy
Chạy dòng log nguyên văn (từ alert thật, không phải log tự bịa) qua `wazuh-logtest` để xác nhận rule mới khớp
đúng case dương (TP) và không khớp case âm (FP) — làm **trước khi** đẩy vào manager.

### Bước 6: Deploy + hồi quy toàn bộ
Không chỉ test lại rule vừa sửa — chạy hồi quy **toàn bộ 7 kịch bản** (như đã làm 07/12: hồi quy 7/7 sau khi
gộp cả 2 bản vá 100103+100304), vì một thay đổi rule có thể ảnh hưởng rule khác qua decoder chung.

### Bước 7: Ghi ADR + cập nhật catalog
Thêm entry vào `docs/phu-luc/nhat-ky-quyet-dinh.md` (ngày, nguyên nhân, fix, số liệu hồi quy trước/sau) **và** cập
nhật dòng tương ứng trong `docs/03-phan-tich-thiet-ke/thiet-ke-phat-hien.md` (cột "Trạng thái tune FP").
Nếu phát hiện chẩn đoán trước đó sai (như BUG-04): ghi đính chính, **không xoá** entry gốc.

## Ví dụ áp dụng quy trình cho rule tiếp theo cần tune (mẫu, chưa xảy ra thật)

Nếu phát hiện rule 100201 (port scan) có FP do một thiết bị quét cổng hợp lệ (ví dụ công cụ giám sát mạng nội
bộ) gây nhầm: bước 1 (giả thuyết: "IP X không phải tấn công") → bước 2 (lấy log thật xác nhận IP X là gì) →
bước 3 (so khớp điều kiện ngưỡng ≥15/60s có đúng là IP X vượt không) → … theo đúng 7 bước trên.

## Vì sao quy trình này KHÔNG mâu thuẫn với "thay đổi cấu hình" ở `patch-change-config-mgmt.md`

Tài liệu đó nói **thủ tục quản lý thay đổi chung** (backup trước khi sửa, idempotency). Tài liệu này nói
**riêng cho detection rule** — chi tiết hơn ở bước xác minh logic phát hiện (wazuh-logtest, phân loại FP),
không lặp lại nội dung chung.
