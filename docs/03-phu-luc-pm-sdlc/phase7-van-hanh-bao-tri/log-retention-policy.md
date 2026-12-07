# Log Retention Policy

**Vai trò tài liệu**: Compliance/Data Governance. **Nguồn**: `docs/01-ky-thuat/architecture.md` §4, cấu hình Wazuh mặc định
(indexer), `docs/01-ky-thuat/decisions.md` (snapshot/xoá). Lab không có chính sách retention chính thức bằng văn bản trước
đây — tài liệu này ghi nhận **thực tế vận hành** và đề xuất chính sách tối thiểu cho giai đoạn tới.

## 1. Nguồn log và nơi lưu trữ

| Nguồn | Lưu ở đâu | Định dạng |
|---|---|---|
| Alert Wazuh (đã qua rule) | Wazuh Indexer, index `wazuh-alerts-*` | JSON (OpenSearch) |
| Access/error log (web01) | File trên web01, đẩy về Wazuh qua agent | Text/JSON |
| Windows Security Event (dc01) | File trên dc01, đẩy về Wazuh qua agent | EVTX → JSON qua Wazuh |
| filterlog (fw01) | Syslog gửi tới wazuh01 | Syslog BSD |
| Active Response log | `active-responses.log` trên web01/dc01 | JSON (tiền tố timestamp) |
| integratord log | `integrations.log` trên wazuh01 | Text |

## 2. Thực tế retention hiện tại (quan sát, không phải chính sách đã định trước)

- **Không có chính sách xoay vòng (log rotation) tùy biến** ngoài mặc định của Wazuh/OpenSearch/hệ điều hành —
  chưa cấu hình ILM (Index Lifecycle Management) riêng cho `wazuh-alerts-*`.
- **Snapshot VM định kỳ xoá snapshot cũ** khi không còn cần (ví dụ `03-tailscale-joined` bị xoá khi có
  `05-egress-hardened`) — đây là retention ở mức hạ tầng, không phải log ứng dụng.
- **Evidence file** (`evidence/`) giữ vĩnh viễn trong git — đóng vai trò bằng chứng kiểm thử/audit, không bị
  xoá theo thời gian.

## 3. Chính sách đề xuất (nếu lab tiếp tục duy trì dài hạn)

| Loại log | Đề xuất giữ | Lý do |
|---|---|---|
| Alert level ≥ 10 (đã qua webhook SOAR) | Giữ vĩnh viễn trong evidence/báo cáo nếu dùng làm minh chứng đồ án | Giá trị học thuật/audit lâu dài |
| Alert level thấp (noise) | 30–90 ngày trên Indexer, không cần giữ vĩnh viễn | Hạn chế dung lượng ổ đĩa host (RAM/disk đã eo hẹp — 13,7GB RAM) |
| integratord/active-response log | Tối thiểu tới khi điều tra sự cố liên quan xong (ví dụ BUG-05) | Cần cho root-cause analysis |

## 4. Giới hạn

Không có yêu cầu pháp lý bắt buộc retention tối thiểu (không áp dụng Nghị định 13/2023 vì không có dữ liệu cá
nhân thật — xem `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/security-requirements.md`). Chính sách ở mục 3 là **khuyến nghị thực hành
tốt**, chưa được triển khai tự động hoá tại thời điểm viết tài liệu này.
