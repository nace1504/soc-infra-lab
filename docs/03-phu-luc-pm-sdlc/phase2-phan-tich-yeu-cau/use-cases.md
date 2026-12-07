# Use Case, User Story

> Hồi cứu 07/12/2026. Tóm tắt dạng use-case từ 5 User Story đầy đủ trong
> `specs/001-soc-infra-lab/spec.md` §User Scenarios (acceptance scenarios chi tiết không lặp lại ở đây).

| # | Tên use case | Actor chính | Mục tiêu | Điều kiện tiên quyết | Kết quả (postcondition) | Ưu tiên |
|---|---|---|---|---|---|---|
| UC1 | Phát hiện tấn công web vào DMZ | Người đánh giá | Quan sát chuỗi tấn công web → WAF chặn/cho qua → alert | WAF+DVWA (web01), Wazuh đang chạy | Alert xuất hiện trên dashboard, có IP nguồn + loại tấn công | P1 (MVP) |
| UC2 | Phân vùng mạng và giám sát firewall | Người đánh giá | Xác nhận least-privilege giữa 4 vùng, mọi vi phạm bị chặn + log | fw01 với ma trận chính sách đã áp | Kết nối trái phép bị chặn và có alert; luồng hợp lệ vẫn thông | P1 |
| UC3 | Giám sát xác thực trên Active Directory | Người đánh giá | Phát hiện hành vi đáng ngờ trên AD (brute force, đổi nhóm đặc quyền) | dc01 domain hoạt động, Wazuh nhận log Security | Alert mức cao tương ứng hành vi (100301/100304/100305) | P2 |
| UC4 | Interface cho nhóm SOAR/AI | Nhóm SOAR/AI | Lấy alert qua webhook/pull mà không cần hỏi thêm người vận hành lab | Tài liệu interface + tài khoản `soar_read` đã cấp | Nhóm SOAR/AI nhận alert đúng định dạng, không sửa được dữ liệu | P2 |
| UC5 | Tái lập và khôi phục lab | Người vận hành lab | Dựng lại/khôi phục lab về trạng thái sạch chỉ bằng tài liệu | Snapshot `20-demo-ready`, runbook trong repo | Lab hoạt động lại, log tiếp tục về Wazuh | P3 |

## Quan hệ giữa các use case

- UC1, UC2, UC3 phụ thuộc UC-nền (Foundational: fw01 + wazuh01 dựng xong) — xem WBS Phase 3 trong
  `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-plan.md`.
- UC4 phụ thuộc UC1–UC3 đã sinh alert (cần có dữ liệu thật để SOAR/AI tiêu thụ).
- UC5 độc lập về mặt chức năng nhưng là điều kiện để demo UC1–UC4 lặp lại nhiều lần an toàn.

## Sơ đồ luồng chính (UC1, tiêu biểu)

```mermaid
sequenceDiagram
    actor A as Attacker (kali01, WAN)
    participant W as WAF+DVWA (web01, DMZ)
    participant Z as Wazuh (SOC/Mgmt)
    participant D as Dashboard
    A->>W: Payload SQLi/XSS qua HTTP
    W->>W: ModSecurity + CRS đánh giá
    alt Bị chặn
        W-->>A: HTTP 403
        W->>Z: error log (CRS 942xxx/941xxx + 980130)
    else Cho qua
        W->>Z: access log + error log
    end
    Z->>Z: Rule 100101/100103/100110 khớp
    Z->>D: Alert level ≥10
    Z->>SOAR: Push webhook (song song)
```

---
*Phase 2/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/rtm.md`.*
