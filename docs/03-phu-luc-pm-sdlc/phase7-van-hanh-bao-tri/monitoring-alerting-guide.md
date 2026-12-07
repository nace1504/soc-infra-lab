# Monitoring & Alerting Guide

**Vai trò tài liệu**: SOC Operations. **Nguồn**: `docs/01-ky-thuat/architecture.md` §4, `docs/01-ky-thuat/network/policy-matrix.md`,
`docs/01-ky-thuat/interface/README.md`, rule tùy chỉnh `configs/wazuh/rules/`.

## 1. Kênh giám sát chính

| Kênh | Công cụ | Dùng để |
|---|---|---|
| Wazuh Dashboard | Kibana-based, `https://10.10.40.10` | Xem alert, lọc theo nguồn/kịch bản/IP/thời gian (FR-015) |
| Wazuh Indexer API | `https://<tailnet>:9200`, index `wazuh-alerts-*` | Truy vấn lập trình (SOAR pull) |
| Wazuh server API | `https://<tailnet>:55000` | Thông tin agent/rule (không chứa alert) |
| filterlog (fw01) | OPNsense syslog → wazuh01 | Giám sát vi phạm chính sách mạng |
| Active Response log | `active-responses.log` (web01/dc01) | Giám sát hành động chặn/gỡ IP tự động |

## 2. Ngưỡng cảnh báo đã cấu hình (tóm tắt — chi tiết đầy đủ ở `docs/01-ky-thuat/architecture.md` §4.2)

| Rule | Ngưỡng | Mục đích |
|---|---|---|
| 100120 | ≥10 POST `/login.php` / 60s | Brute force web |
| 100201 | ≥15 lần bị chặn / 60s, nguồn WAN-sim | Port scan |
| 100301 | ≥8 lần 4625 / 120s | Brute force SMB |
| 100202–100206 | dedup `if_matched_sid=100200+frequency=10+timeframe=120+same_source_ip` | Vi phạm zoning, tránh trùng lặp |
| Webhook (mọi rule) | `rule.level ≥ 10` | Ngưỡng đẩy alert ra SOAR |

## 3. Kênh cảnh báo ra bên ngoài (webhook SOAR)

Mọi alert `level ≥ 10` được đẩy real-time qua webhook HTTPS tới SOAR (`docs/01-ky-thuat/interface/README.md`). Đây là kênh
**alerting chủ động** duy nhất của hệ thống — không có kênh email/SMS/Slack cho người vận hành (phù hợp quy mô
đồ án, không phải thiếu sót cần sửa ngay).

## 4. Giám sát sức khoẻ hệ thống (không phải alert bảo mật)

| Hạng mục | Cách kiểm | Tần suất khuyến nghị |
|---|---|---|
| Đồng bộ giờ | `docs/01-ky-thuat/runbooks/morning.md` | Mỗi lần bật lab |
| Hàng đợi integratord tồn đọng | `tail /var/ossec/logs/integrations.log`, so `alert.id` với giờ hiện tại | Trước mọi lần restart `wazuh-manager` |
| Egress không rò rỉ | `egress-check.sh` | Mỗi lần bật lab (phần của `lab-netcheck`) |
| Kênh Tailscale online (nếu demo tích hợp) | Tailscale admin console | Trước demo/tích hợp |

## 5. Giới hạn đã biết

- Không có dashboard giám sát "sức khoẻ hạ tầng" riêng (CPU/RAM/disk của từng VM) — chỉ giám sát ở tầng
  alert bảo mật. Phù hợp phạm vi đồ án (SOC, không phải NOC).
- Không có alerting tự động khi hàng đợi integratord tồn đọng vượt ngưỡng — hiện phải kiểm thủ công (xem BUG-05,
  `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/defect-log.md`).
