# Giới thiệu, Mục tiêu & Phạm vi dự án

> Tài liệu này gộp nội dung từ 2 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/01-tong-quan/gioi-thieu-muc-tieu-pham-vi.md -->

# Điều lệ dự án (Project Charter) — Hạ tầng SOC mô phỏng doanh nghiệp (soc-infra-lab)

> Tài liệu hồi cứu (as-built), viết lại ngày 07/12/2026 dựa trên thực tế đã triển khai, không phải bản
> kế hoạch gốc. Nội dung gốc (mục tiêu, phạm vi dự kiến) tham chiếu `specs/001-soc-infra-lab/spec.md`
> (tạo ngày 24/11/2026); mọi chỗ thực tế khác với kế hoạch ban đầu được đánh dấu **Thực tế**.

## 1. Thông tin chung

| | |
|---|---|
| Tên đồ án | Đồ án tốt nghiệp PTIT — Hệ thống SOC (nhóm 2 người) |
| Hợp phần tài liệu này | Hạ tầng SOC mô phỏng doanh nghiệp (repo `soc-infra-lab`) |
| Người thực hiện hạ tầng | Doãn Hữu Nguyên — B22DCAT213, An Toàn Thông Tin, PTIT |
| Hợp phần liên quan (ngoài phạm vi repo này) | SOAR + AI agent (repo `SOC-AIsoar-HybridRAG`, do Quang thực hiện) |
| Giảng viên hướng dẫn | [CẦN BỔ SUNG: tên GVHD] |
| Ngày khởi tạo repo | 24/11/2026 |
| Ngày viết điều lệ này | 07/12/2026 (hồi cứu, sau khi phần lớn hạ tầng đã chạy được) |
| Trạng thái tại thời điểm viết | 7/7 kịch bản tấn công (S1, S2, S4–S8) có alert xác nhận qua traffic thật; S3 (command injection) đã loại khỏi phạm vi |

## 2. Bối cảnh & lý do

Đồ án tốt nghiệp của nhóm xây dựng một hệ thống SOC (Security Operation Center) mô phỏng theo mô hình
doanh nghiệp, chia làm hai hợp phần:

- **Hạ tầng** (repo này): dựng lab mạng phân vùng trên VMware, các mục tiêu bị tấn công (web + WAF,
  Active Directory), hệ thống thu log và sinh alert (Wazuh), và kênh tích hợp để đẩy alert sang nhóm
  SOAR/AI.
- **SOAR/AI** (repo khác, nhóm Quang): tiếp nhận alert, phân loại, truy xuất ngữ nghĩa (RAG), và thực
  thi ứng phó (Active Response) có kiểm soát (Four-Eyes/Break-Glass).

Lý do xây lab mô phỏng thay vì dùng hệ thống thật: cần môi trường có thể tấn công thật (SQLi, XSS,
brute force, leo thang đặc quyền AD, quét cổng) mà không ảnh hưởng hệ thống thật nào, đồng thời cho
phép đo log/alert đầu-cuối để đánh giá hệ thống SOC do nhóm tự xây.

## 3. Mục tiêu

Theo `specs/001-soc-infra-lab/spec.md`, mục tiêu ban đầu là một lab 4 vùng mạng (WAN/attacker, DMZ,
Internal, SOC/Mgmt) với 8 kịch bản tấn công, mỗi kịch bản sinh alert có bằng chứng, và một interface
công bố cho nhóm SOAR/AI đọc alert.

**Thực tế đạt được** (xem `docs/phu-luc/phien-ban-va-tien-do.md`, `docs/phu-luc/nhat-ky-quyet-dinh.md` để biết lý do từng thay đổi):

- 7/8 kịch bản còn trong phạm vi (S1 SQLi, S2 XSS, S4 brute-force web, S5 port scan, S6 truy cập liên
  vùng bị cấm, S7 brute-force SMB/AD, S8 leo thang đặc quyền AD); **S3** (command injection) bị loại do
  thời hạn đồ án.
- Không làm bằng chứng/nghiệm thu chính thức theo chuẩn ban đầu (SC-001); thay bằng smoke test 3/3 lần
  mỗi kịch bản + log gốc lưu `evidence/raw/`.
- Kênh tích hợp sang SOAR/AI: cả push (webhook, luồng chính) và pull (Wazuh Indexer, đối soát), qua
  Tailscale trên `wazuh01` — không dùng WireGuard/bridge như phương án đầu.
- Đã phát hiện và vá 4 lỗi rule Wazuh gây sai lệch phân loại alert (100103, 100202–100206, 100301,
  100304) qua đối chiếu log SOAR thật, hồi quy cuối cùng (07/12/2026) xác nhận 7/7 kịch bản PASS,
  không rule nào bắn lẫn kịch bản khác.

## 4. Phạm vi

**Trong phạm vi** (đã triển khai):

- Lab 4 vùng mạng trên VMware Workstation (firewall phân vùng OPNsense, DMZ có web+WAF, Internal có AD,
  SOC/Mgmt có Wazuh), máy tấn công ở WAN.
- Hệ thống Wazuh thu log, rule tuỳ biến, dashboard.
- 7 kịch bản tấn công kiểm thử (S1, S2, S4–S8), mỗi kịch bản có log/alert xác nhận qua traffic thật.
- Kênh tích hợp Tailscale cho nhóm SOAR/AI (push webhook + pull Indexer read-only).
- Tài liệu interface công bố cho nhóm SOAR/AI (`docs/01-ky-thuat/interface/`).

**Ngoài phạm vi** (giữ nguyên từ spec gốc):

- SOAR (playbook, phản ứng tự động), AI agent phân tích/triage alert — thuộc repo khác (Quang).
- Máy và endpoint của nhóm SOAR/AI.
- Mọi kết nối từ lab ra mạng thật ngoài kênh tích hợp có kiểm soát (constitution, nguyên tắc I).
- **S3 (command injection)** — loại khỏi phạm vi do thời hạn đồ án (xem Hướng phát triển).
- Đo lường định lượng SC-002 đến SC-013 (độ trễ ≥95%, phủ 100% ma trận chính sách, v.v.) — phần lớn
  **DEFERRED**, chỉ smoke test định tính; xem `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md` và Risk Register.

## 5. Ràng buộc & giả định chính

- **Tài nguyên host**: máy cá nhân chạy VMware Workstation; RAM khả dụng thực tế **13,7 GB** (không
  phải 16 GB như giả định ban đầu) → chỉ chạy được một profile VM một lúc (`web` hoặc `ad`), không bật
  đồng thời 5 VM.
- **Thời hạn đồ án**: là ràng buộc chi phối phần lớn các quyết định cắt giảm phạm vi (loại S3, bỏ đo
  SC-002…SC-013 định lượng, chuyển sang smoke test).
- **Phân chia 2 repo độc lập**: hạ tầng (repo này) và SOAR/AI (repo Quang) phát triển song song, chỉ
  ghép nối qua interface đã công bố; nhiều rủi ro/giả định (ví dụ cơ chế chống trùng lặp HMAC v2 phía
  SOAR) **chưa được lab hạ tầng tự kiểm chứng trực tiếp**, chỉ xác nhận qua tài liệu công khai của repo
  SOAR.
- **Giấy phép Windows Server**: dùng bản evaluation, đủ cho thời gian đồ án.
- Các giả định kỹ thuật chi tiết khác: xem `specs/001-soc-infra-lab/spec.md` §Assumptions và
  `.specify/memory/constitution.md`.

## 6. Tổ chức & vai trò (tóm tắt)

| Vai trò | Người | Phạm vi |
|---|---|---|
| Phụ trách hạ tầng SOC | Hữu | Toàn bộ repo `soc-infra-lab`: mạng, WAF/DVWA, AD, Wazuh, rule, kịch bản tấn công, kênh tích hợp |
| Phụ trách SOAR/AI | Quang | Repo `SOC-AIsoar-HybridRAG`: tiếp nhận alert, RAG, Active Response, Four-Eyes/Break-Glass |
| Giảng viên hướng dẫn | [CẦN BỔ SUNG] | Phê duyệt định hướng, đánh giá tiến độ |

Chi tiết phân vai theo từng nhóm công việc: xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/raci-matrix.md`.

## 7. Mốc thời gian chính (thực tế)

| Ngày | Sự kiện |
|---|---|
| 24/11/2026 | Khởi tạo repo, spec ban đầu (8 kịch bản, 16 GB RAM giả định) |
| 26/11/2026 | Đo RAM thực tế (13,7 GB) → thu hẹp phạm vi: 1 profile/lúc, bỏ S3, chuyển smoke test |
| 27/11/2026 | Chốt kiến trúc kênh tích hợp: Tailscale trong `wazuh01` (constitution v4.0.0) |
| 28/11/2026 – 01/12/2026 | Tích hợp SOAR thật (webhook, chữ ký HMAC v2, retry), phát hiện sai lệch phân loại S1 (100103 cross-fire) |
| 03/12/2026 | Bật chế độ phản hồi bất đồng bộ phía SOAR (giảm nghẽn hàng đợi) |
| 06/12/2026 | Xác định nguyên nhân gốc và vá rule 100103 (XSS cross-fire) |
| 07/12/2026 | Audit + vá rule 100304 (S8); hồi quy toàn bộ 7/7 kịch bản PASS; bổ sung kiểm thử 100204–100206 |

## 8. Tiêu chí thành công

Tiêu chí đo lường chi tiết (SC-001 đến SC-013) và trạng thái **Thực tế** của từng tiêu chí: xem
`specs/001-soc-infra-lab/spec.md` §Success Criteria (mỗi SC có ghi chú "Thay đổi"/"DEFERRED" kèm lý
do) và `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`.

## 9. Rủi ro & hạn chế đã biết

Xem `docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md` và `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md` (mục riêng, lập sau điều lệ này).

## 10. Phê duyệt

| | Tên | Ngày |
|---|---|---|
| Người thực hiện | Doãn Hữu Nguyên | 07/12/2026 |
| Giảng viên hướng dẫn | [CẦN BỔ SUNG] | |

---
*Tài liệu này thuộc Phase 1 (Khởi tạo/Lập kế hoạch) của bộ tài liệu chuẩn dự án CNTT/ATTT, áp dụng hồi
cứu cho repo `soc-infra-lab`. Xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/` cho các tài liệu Phase 1 còn lại.*


---

<!-- Nguồn gốc: docs/01-tong-quan/gioi-thieu-muc-tieu-pham-vi.md -->

# Phạm vi và ngân sách (Scope Statement, Budget/Cost Estimate)

> Hồi cứu 07/12/2026.

## 1. Scope Statement

### Sản phẩm bàn giao (deliverables) — đã hoàn thành

1. Lab mạng 4 vùng trên VMware Workstation (firewall OPNsense phân vùng, DMZ/Internal/SOC/WAN-sim).
2. Máy chủ web (DVWA) có WAF (Apache `mod_security2` + CRS 3.3.2) trong DMZ.
3. Active Directory (Windows Server 2022 evaluation) trong Internal.
4. Hệ thống Wazuh all-in-one (thu log, rule tuỳ biến, dashboard) trong SOC/Mgmt.
5. 7 kịch bản tấn công kiểm thử (S1, S2, S4–S8) với bằng chứng log thật trong `evidence/raw/`.
6. Kênh tích hợp Tailscale (push webhook + pull Indexer read-only) cho nhóm SOAR/AI.
7. Tài liệu interface công bố (`docs/01-ky-thuat/interface/`).
8. Bộ tài liệu dự án đầy đủ 8 phase (tài liệu này thuộc bộ đó).

### Ngoài phạm vi (xem chi tiết `docs/01-tong-quan/gioi-thieu-muc-tieu-pham-vi.md` §4)

- SOAR, AI agent, máy/endpoint của nhóm SOAR (repo khác).
- Kịch bản S3 (command injection) — loại bỏ 26/11/2026.
- Đo lường định lượng đầy đủ các tiêu chí SC-002…SC-013 (phần lớn DEFERRED, chỉ smoke test định tính).
- Kết nối lab ra mạng thật ngoài kênh tích hợp có kiểm soát.

### Tiêu chí chấp nhận (acceptance criteria) — tóm tắt

Hệ thống được coi là đạt khi: cả 7 kịch bản trong phạm vi sinh alert đúng, không rule nào bắn lẫn kịch
bản khác (hồi quy xác nhận 07/12/2026), và kênh tích hợp gửi được alert tới SOAR thật qua webhook có chữ
ký hợp lệ. Chi tiết: `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`.

## 2. Ngân sách / Ước tính chi phí

| Hạng mục | Loại chi phí | Ước tính | Ghi chú |
|---|---|---|---|
| VMware Workstation | Phần mềm | 0 | Giấy phép sẵn có |
| Windows Server 2022 | Phần mềm | 0 | Bản evaluation (180 ngày), đủ cho thời gian đồ án; cần rearm trước 24/05/2027 nếu kéo dài |
| OPNsense, Wazuh, DVWA, Kali Linux | Phần mềm | 0 | Mã nguồn mở/miễn phí |
| Tailscale | Dịch vụ | 0 | Gói Personal Free (1/6 seat, 0/50 tagged resource dùng — xem `docs/phu-luc/nghien-cuu-kha-thi.md`) |
| Máy host (CPU/RAM/ổ cứng) | Phần cứng | 0 (chi phí chìm) | Máy cá nhân sẵn có, 13,7 GB RAM khả dụng thực tế |
| Nhân lực | Thời gian | ~12 ngày có commit thật (24/11–05/12/2026), 118 commit + ~15 commit bổ sung 06–07/12 | Một người làm phần hạ tầng; xem `docs/phu-luc/phien-ban-va-tien-do.md` |
| **Tổng chi phí bằng tiền** | | **0 VNĐ** | Toàn bộ công cụ miễn phí/evaluation/sẵn có |

### Ràng buộc ngân sách thời gian

Ràng buộc thực sự của dự án là **thời gian**, không phải tiền: thời hạn đồ án là lý do trực tiếp của mọi
quyết định cắt giảm phạm vi (xem `docs/phu-luc/nhat-ky-quyet-dinh.md` 2026-11-26, `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`).

---
*Phase 1/8 hoàn tất. Tiếp theo: Phase 2 — `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/`.*
