# Cơ sở Lý thuyết

## 1. SOC (Security Operations Center)
Trung tâm giám sát, phát hiện và phản ứng sự cố an toàn thông tin, vận hành liên tục dựa trên 3 trụ cột:
con người, quy trình, công nghệ (People/Process/Technology — mô hình SOC-CMM).

## 2. WAF & OWASP ModSecurity CRS
Web Application Firewall đặt trước ứng dụng web, lọc request theo tập luật (CRS — Core Rule Set) nhận diện
OWASP Top 10 (SQLi, XSS...). Chế độ `block` (chặn) vs `detect-only` (chỉ ghi log).

## 3. SIEM (Wazuh)
Thu thập log tập trung (agent-based), áp luật phát hiện (decoder + rule), tương quan sự kiện, sinh alert theo
mức độ (level). Dùng OpenSearch (Indexer) làm kho lưu trữ, Kibana-based Dashboard để truy vấn.

## 4. Active Directory & Windows Security Events
Dịch vụ danh tính tập trung (AD DS). Các Event ID quan trọng cho giám sát: 4625 (đăng nhập sai), 4720 (tạo
tài khoản), 4728/4732/4756 (thêm thành viên vào nhóm bảo mật — bao gồm nhóm đặc quyền).

## 5. SOAR (Security Orchestration, Automation and Response)
Lớp tự động hoá phản ứng — nhận alert từ SIEM (qua webhook/API), áp logic nghiệp vụ, có thể tự động ra lệnh
phản ứng (ví dụ chặn IP) về lại SIEM/endpoint.

## 6. MITRE ATT&CK
Khung phân loại kỹ thuật tấn công (Tactics & Techniques) dùng để đánh giá độ phủ phát hiện của một hệ thống
giám sát — áp dụng trong `thiet-ke-phat-hien.md`.

## 7. STRIDE
Phương pháp mô hình hoá mối đe doạ (threat modeling): Spoofing, Tampering, Repudiation, Information disclosure,
Denial of service, Elevation of privilege — áp dụng trong `phu-luc/mo-hinh-moi-de-doa.md`.
