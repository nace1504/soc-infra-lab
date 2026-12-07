# SOC Maturity Self-Assessment (theo mô hình SOC-CMM 5 domain)

**Vai trò tài liệu**: SOC Manager. Tự chấm điểm lab theo 5 domain của SOC-CMM (Business, People, Process,
Technology, Services) — thang 0–5 (0 = không có, 1 = ad-hoc, 2 = lặp lại được nhưng không chính thức, 3 = tài
liệu hoá, 4 = đo lường được, 5 = tối ưu liên tục). Đây là **tự đánh giá nội bộ**, không phải audit SOC-CMM
chính thức của tổ chức phát hành mô hình.

## 1. Bảng tự chấm điểm

| Domain | Điểm (0–5) | Lý do |
|---|---|---|
| **Business** | 2 | Có mission/phạm vi rõ (`phase1-.../project-charter.md`) nhưng chưa có SOC Charter đúng nghĩa (ai là khách hàng của SOC, SLA cam kết với ai) — chỉ có 2 người tự hiểu ngầm với nhau |
| **People** | 1 | Không có vai trò phân biệt rõ (1 người làm hết: analyst, engineer, manager); không có kế hoạch đào tạo hình thức; không có ca trực |
| **Process** | **3** (sau đợt bổ sung tài liệu này) | Trước đây chỉ có lịch sử sự kiện (`decisions.md`) — giờ đã có Triage Matrix, Playbook theo loại alert, Detection Engineering Lifecycle hoá quy trình. Chưa đạt mức 4 vì chưa đo lường tuân thủ quy trình (có làm đúng playbook mỗi lần không — không kiểm tra được với 1 người) |
| **Technology** | **4** — domain mạnh nhất | Kiến trúc đầy đủ, 15 rule phát hiện phủ 7/7 kịch bản, tích hợp SOAR qua webhook có TLS, egress hardening, Active Response hoạt động. Chưa đạt 5 vì chưa có tối ưu hoá dựa trên dữ liệu vận hành dài hạn (mới chạy ~2 tuần) |
| **Services** | 2 | Có Detection/Use Case Catalog (mới viết) nhưng chưa có service catalog chính thức (SOC cam kết cung cấp dịch vụ gì, cho ai, mức độ nào); KPI có số liệu thô (MTTD 4-29s) nhưng chưa theo dõi liên tục |

**Điểm trung bình: 2.4/5** — phản ánh đúng thực tế: **mạnh về công nghệ/kỹ thuật phát hiện, yếu về tổ chức/con
người/dịch vụ** — điều hợp lý cho một SOC lab học thuật 2 người, không phải khiếm khuyết cần "sửa gấp".

## 2. So sánh trước/sau đợt bổ sung tài liệu SOC-core (2026-12-07)

| Domain | Trước (chỉ có bộ 61-mục PM/SDLC) | Sau (có thêm 02-soc-operations/) |
|---|---|---|
| Process | 1 (chỉ có lịch sử sự kiện rải rác) | 3 (có matrix/playbook/lifecycle hoá) |
| Services | 1 (dữ liệu rule rải rác, không có catalog) | 2 (có Detection Use Case Catalog) |

Đây là bằng chứng cụ thể cho nhận định ở `docs/02-soc-operations/00-FRAMEWORK.md`: bộ PM/SDLC cũ không nâng
được điểm Process/Services vì nó không phải tài liệu SOC-specific.

## 3. Khuyến nghị nâng điểm (nếu tiếp tục duy trì/mở rộng lab)

| Domain | Việc cần làm để lên 1 bậc |
|---|---|
| Business | Viết SOC Charter thật (dù chỉ 2 người, định nghĩa rõ "khách hàng" là GVHD + nhóm SOAR, cam kết gì với mỗi bên) |
| People | Dù không thể có nhiều người, có thể định nghĩa rõ **vai trò luân phiên** (khi đóng vai analyst vs khi đóng vai engineer) thay vì làm lẫn lộn |
| Process | Đo lường: có bao nhiêu lần đi đúng playbook / tổng số alert thật đã xử lý — hiện chưa có số liệu này |
| Technology | Giải quyết R-INT-1 (AR end-to-end qua SOAR) và Four-Eyes — đây là khoảng trống kỹ thuật lớn nhất còn lại |
| Services | Viết Service Catalog + theo dõi KPI liên tục (không chỉ đo 1 lần như hiện tại) |

## 4. Giới hạn của tự đánh giá này

Điểm số mang tính **chủ quan, tự chấm bởi chính người xây dựng hệ thống** — không có đánh giá độc lập bên
ngoài. Giá trị của tài liệu là **tính minh bạch và có căn cứ cụ thể** (trỏ tới file nào chứng minh điểm đó),
không phải độ chính xác tuyệt đối của con số.
