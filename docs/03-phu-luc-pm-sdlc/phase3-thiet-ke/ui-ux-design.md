# UI/UX Design

**Vai trò tài liệu**: UI/UX Designer. **Kết luận chính**: phần hạ tầng (`soc-infra-lab`) **không xây dựng giao
diện người dùng tuỳ biến nào**. Toàn bộ tương tác người dùng/vận hành viên diễn ra qua giao diện có sẵn của các
sản phẩm third-party đã triển khai, không phải do nhóm tự thiết kế.

## 1. Giao diện sử dụng (có sẵn, không tự thiết kế)

| Giao diện | Nguồn | Người dùng | Mục đích |
|---|---|---|---|
| Wazuh Dashboard (Kibana-based) | Wazuh 4.14.11 (có sẵn) | Vận hành viên SOC | Xem alert, truy vấn, dashboard mặc định |
| OPNsense WebGUI | OPNsense 26.7 (có sẵn) | Quản trị mạng | Cấu hình rule firewall (`policy-matrix.md`) |
| DVWA (Damn Vulnerable Web Application) | DVWA (có sẵn, nguồn mở) | kali01 (tấn công mô phỏng) | Mục tiêu tấn công web (SQLi/XSS) — **không phải sản phẩm của nhóm** |
| Windows AD GUI (ADUC, dsa.msc) | Windows Server (có sẵn) | Quản trị AD | Tạo user/group demo |

## 2. Vì sao không có thiết kế UI/UX riêng

Mục tiêu của đồ án (xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md`, `spec.md`) là chứng minh năng lực phát hiện/phản ứng của
hạ tầng SOC (WAF → SIEM → SOAR), không phải xây dựng sản phẩm có người dùng cuối cần giao diện tối ưu hoá. Mục
catalog "UI/UX Design" được giữ lại trong bộ tài liệu Phase 3 để đầy đủ theo khung chuẩn, nhưng đánh dấu
**N/A** cho phần hạ tầng này.

Nếu nhóm SOAR (Quang) có xây dashboard/giao diện riêng cho AI agent, tài liệu UI/UX tương ứng (nếu cần) nên
nằm trong repo `SOC-AIsoar-HybridRAG`, ngoài phạm vi tài liệu này.
