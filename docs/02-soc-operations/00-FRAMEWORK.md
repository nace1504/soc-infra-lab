# Khung cấu trúc tài liệu chuyên biệt cho xây dựng hệ thống SOC

**Vấn đề của bộ tài liệu 61-mục trước đó**: khung 8-phase CNTT/ATTT (Project Charter, Business Case,
Stakeholder Register, RACI, UAT thương mại...) là khung **PM/SDLC doanh nghiệp chung**, áp cho mọi loại dự án
CNTT. Nó không phải khung dành riêng cho **xây dựng một SOC** — nhiều mục (Business Case $0, Stakeholder
Register 3 người, UI/UX N/A, Database Design N/A) tồn tại chỉ để "đủ catalog", không phản ánh công việc thật
của việc xây SOC: định nghĩa use case phát hiện, kỹ thuật rule/detection engineering, playbook phản ứng, đo
độ trưởng thành (maturity), vận hành ca trực. Tài liệu này đề xuất khung thay thế, bám sát 2 nguồn chuẩn ngành
cho riêng domain SOC (không phải PM chung):

- **MITRE — 11 Strategies of a World-Class Cybersecurity Operations Center** (Knerler/Parker/Zimmerman, 2022):
  trọng tâm vào mission context, mô hình tổ chức SOC, con người, threat-informed detection, instrumentation,
  triage/escalation, đo lường hiệu quả.
- **SOC-CMM** (Rob van Os): mô hình trưởng thành SOC theo 5 domain — **Business, People, Process, Technology,
  Services** — dùng làm khung phân loại tài liệu thay vì "8 phase".

## 1. Khung 5 domain (thay cho "8 phase")

| Domain | Câu hỏi domain này trả lời | Loại tài liệu thuộc domain |
|---|---|---|
| **A. Business** | SOC này tồn tại để làm gì, phục vụ ai, phạm vi tới đâu? | SOC Charter/Mission, phạm vi giám sát (scope of monitoring), stakeholder thật (không phải RACI hình thức) |
| **B. People** | Ai làm gì, cần kỹ năng gì? | Vai trò/trách nhiệm theo ca (không phải RACI dự án), kế hoạch đào tạo gắn kỹ năng cụ thể (Wazuh, OPNsense, AD) |
| **C. Process** | Quy trình phát hiện→xử lý→cải tiến diễn ra thế nào? | Triage/Escalation Matrix, Incident Response Playbook theo loại alert, Shift Handover, Change Mgmt cho rule |
| **D. Technology** | Kiến trúc, nguồn log, công cụ nào? | Architecture, Network/Zoning, Data Flow, Tool Stack — **phần này repo đã làm tốt nhất** (architecture.md, threat-model.md, network/) |
| **E. Services** | SOC cung cấp dịch vụ gì, đo hiệu quả ra sao? | **Use Case/Detection Catalog**, Service Catalog, KPI/Metrics, Maturity Assessment |

## 2. Danh mục tài liệu đề xuất theo domain (cụ thể cho repo này)

### A. Business
- **SOC Charter** (thay cho Project Charter PM chung): mission, phạm vi giám sát thật (4 vùng, 5 VM), ranh giới
  trách nhiệm hạ tầng ↔ SOAR — **có thể viết lại từ `phase1-.../project-charter.md`, bỏ phần ngân sách/business
  case không cần thiết cho lab.**
- **Scope of Monitoring**: chính xác tài sản nào được giám sát, tài sản nào miễn trừ (kali01) và vì sao.

### B. People
- **Vai trò vận hành SOC** (không phải RACI dự án): ai phân tích alert, ai duyệt Active Response (Four-Eyes —
  hiện đang thiếu thật, không chỉ thiếu tài liệu).
- **Kỹ năng/công cụ cần biết**: Wazuh rule syntax, OPNsense ACL, AD event ID — gắn với từng vai trò.

### C. Process — **đây là mảng yếu nhất của bộ 61-mục cũ, cần bổ sung thật**
- **Alert Triage & Escalation Matrix**: với mỗi rule ID (100101→100305), mức độ (level), ai xử lý, khi nào
  escalate, khi nào tự động AR. **Chưa tồn tại — cần viết mới, đây là tài liệu SOC "lõi" nhất còn thiếu.**
- **Incident Response Playbook theo loại alert** (không phải theo sự cố vận hành như bản cũ): playbook riêng
  cho "phát hiện SQLi", "phát hiện brute-force AD", "phát hiện leo thang đặc quyền" — mỗi playbook: dấu hiệu →
  xác minh → hành động → đóng case. **`docs/03-phu-luc-pm-sdlc/phase7-van-hanh-bao-tri/incident-response-playbook.md` hiện tại viết về sự cố
  vận hành (host sleep, lộ mật khẩu) — đúng nhưng KHÔNG PHẢI loại playbook SOC cần (playbook phản ứng alert).**
- **Detection Engineering Lifecycle**: quy trình từ "có giả thuyết phát hiện" → viết rule → test → tune FP →
  triển khai → review định kỳ. Dự án đã LÀM việc này thật (100103/100304) nhưng chưa có tài liệu hoá như một
  **quy trình lặp lại được**, chỉ ghi như lịch sử sự kiện (`decisions.md`).

### D. Technology (giữ nguyên, đã tốt)
- `architecture.md`, `network/`, `threat-model.md`, `phase3-thiet-ke/` — không cần viết lại, đây là phần mạnh
  nhất của bộ tài liệu hiện có.

### E. Services — **mảng thứ hai cần bổ sung thật**
- **Use Case / Detection Catalog**: bảng 1 dòng/rule ID — mục đích phát hiện, kỹ thuật ATT&CK ánh xạ, input
  log, logic, ngưỡng, trạng thái tune (FP đã xử lý hay chưa), chủ sở hữu rule. **Đây là tài liệu "phải có" của
  mọi SOC thật, và lab này có đủ dữ liệu để viết (15 rule, lịch sử tune 100103/100304) — nhưng CHƯA được viết
  dưới dạng use-case catalog, chỉ nằm rải rác trong architecture.md + threat-model.md.**
- **SOC Maturity Self-Assessment** (theo SOC-CMM 5 domain): tự chấm điểm lab theo từng domain — cho thấy rõ
  "lab này mạnh ở Technology, yếu ở Process/Services formalization" — khung đánh giá này phù hợp đồ án hơn
  nhiều so với "Statement of Applicability ISO 27001" (vốn dành cho tổ chức có ISMS thật).
- **Metrics/KPI thật**: MTTD (mean time to detect — đã có số liệu: 4-29s), MTTR, tỷ lệ FP đã xử lý, độ phủ
  ATT&CK — tổng hợp từ `testing/performance-load-test.md` và `testing/test-report.md` đã có, nhưng trình bày
  lại đúng ngôn ngữ KPI của SOC thay vì "Performance/Load Test" kiểu phần mềm thông thường.

## 3. Mục trong bộ 61-mục cũ nên **gộp/bỏ bớt vai trò chính** vì không đặc thù SOC

| Mục cũ | Vấn đề | Đề xuất |
|---|---|---|
| Business Case, Stakeholder Register, RACI Matrix (dự án) | Hình thức hoá quá mức cho lab 2 người | Giữ 1 bản rút gọn trong Business domain, không cần 3 file riêng |
| UAT Plan & Report (kiểu khách hàng thương mại) | SOC không có "end-user" nghiệm thu kiểu UAT phần mềm | Thay bằng **SOC Maturity Assessment** — đúng tinh thần nghiệm thu cho 1 SOC hơn |
| Statement of Applicability (ISO 27001) | Dành cho tổ chức có ISMS/chứng nhận thật | Thay bằng SOC-CMM self-assessment (mục 2.E) |
| Database Design/ERD, UI/UX Design (N/A) | Không áp dụng, tốn công viết "N/A" | Bỏ hẳn khỏi khung mới — không mất gì khi bỏ |
| Change Request Form (mẫu PM chung) | Tốt nhưng generic | Gộp vào Detection Engineering Lifecycle (mục 2.C) — change có bối cảnh rule/detection cụ thể hơn |

## 4. Việc thật sự còn thiếu, cần làm trước (ưu tiên nếu tiếp tục)

1. **Use Case / Detection Catalog** (ánh xạ ATT&CK) — chưa có, giá trị cao nhất.
2. **Alert Triage & Escalation Matrix** — chưa có.
3. **Incident Response Playbook theo loại alert** (khác bản hiện tại đang nói về sự cố vận hành) — chưa có.
4. **SOC Maturity Self-Assessment** (SOC-CMM 5 domain) — chưa có, thay thế SoA ISO 27001 không phù hợp.
5. **Detection Engineering Lifecycle** (hoá quy trình, không chỉ log lịch sử) — chưa có.

## 5. Bước tiếp theo

Framework này là **đề xuất cấu trúc**, chưa viết nội dung. Xác nhận với bạn trước khi triển khai: giữ nguyên
bộ 61-mục hiện có làm phụ lục PM (đã viết, không xoá) và viết thêm 5 tài liệu SOC-specific ở mục 4 vào thư mục
mới `docs/soc-core/`, hay làm khác đi?
