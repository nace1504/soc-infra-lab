# Database Design / ERD

**Vai trò tài liệu**: Data Architect. **Kết luận chính**: phần hạ tầng (repo `soc-infra-lab`, thuộc tác giả
tài liệu này) **không có cơ sở dữ liệu quan hệ tự xây**. Dữ liệu được lưu trữ bởi các thành phần có sẵn
(Wazuh Indexer — dựa trên OpenSearch, Windows AD — dựa trên AD DS/NTDS.dit), không có schema tuỳ biến nào do
nhóm thiết kế.

## 1. Kho dữ liệu sử dụng (không tự thiết kế schema)

| Kho | Công nghệ | Vai trò trong lab | Ghi chú |
|---|---|---|---|
| Wazuh Indexer | OpenSearch, index `wazuh-alerts-*` | Lưu trữ alert, truy vấn dashboard, TCP 9200 | Schema mặc định của Wazuh, không chỉnh sửa mapping |
| Active Directory (dc01) | NTDS.dit (AD DS) | Lưu user/group/GPO | Schema chuẩn Microsoft AD, không mở rộng |
| Log file phẳng | JSON/syslog (`active-responses.log`, `integrations.log`, filterlog) | Nguồn log trước khi vào Wazuh | Không phải DB, chỉ file |

## 2. Thành phần có schema tự thiết kế — thuộc repo SOAR (ngoài phạm vi tài liệu này)

Nhóm SOAR (Quang, repo `SOC-AIsoar-HybridRAG`) có hàng đợi ingest riêng (`soar_ingest_queue`, ghi nhận qua
trao đổi liên nhóm khi điều tra R-INT-1/webhook) — đây là tài sản của repo kia, không thuộc phạm vi
`soc-infra-lab`. Tài liệu ERD/schema cho phần đó, nếu cần, nên nằm trong repo SOAR.

## 3. Vì sao không cần ERD cho `soc-infra-lab`

Theo `spec.md`/`data-model.md`, phạm vi infra chỉ xử lý: cấu hình mạng (VMnet/ACL), cấu hình agent/rule Wazuh,
cấu hình AD (user/group demo), và log luồng qua lại — tất cả là **cấu hình + log**, không phải dữ liệu nghiệp
vụ có quan hệ thực thể cần chuẩn hoá (3NF, khoá ngoại, v.v.). Mục catalog "Database Design/ERD" được đưa vào
bộ tài liệu Phase 3 cho đầy đủ theo khung chuẩn CNTT/ATTT, nhưng **không áp dụng (N/A)** cho phần hạ tầng này.
