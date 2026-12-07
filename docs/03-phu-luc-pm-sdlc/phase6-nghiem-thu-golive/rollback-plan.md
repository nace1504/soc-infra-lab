# Rollback Plan

**Vai trò tài liệu**: Release Manager. **Nguồn**: `docs/01-ky-thuat/decisions.md` (các lần rollback thật đã xảy ra),
`docs/01-ky-thuat/runbooks/morning.md`, cơ chế snapshot VMware.

## 1. Cơ chế rollback chính: VMware Snapshot

Mọi thay đổi lớn ở mức VM có thể hoàn tác bằng khôi phục snapshot gần nhất đã biết tốt. Snapshot chuẩn:
`20-demo-ready` (cả 5 VM, tắt, không giữ RAM — `docs/01-ky-thuat/decisions.md` 2026-11-26).

| Tình huống cần rollback | Hành động | Thời gian ước tính |
|---|---|---|
| Thay đổi cấu hình VM làm hỏng trạng thái | Khôi phục snapshot `20-demo-ready` | Vài phút (tắt → revert → bật lại) |
| Rule Wazuh mới gây false positive nghiêm trọng | Sửa file rule trong `configs/wazuh/rules/`, chạy lại `wazuh-analysisd -t`, restart có kiểm hàng đợi integratord trước (xem mục 3) | Vài phút, không cần snapshot |
| Script `configure.sh` gây lỗi | Revert bằng git (ví dụ commit 08d06dc revert section 1c) | Theo git, tức thì |

## 2. Ví dụ rollback thật đã xảy ra trong dự án (minh hoạ, không phải hướng dẫn giả định)

- **2026-12-04**: revert sửa đổi `configure.sh` section 1c (commit 08d06dc) sau khi xác định chẩn đoán "log_format
  sai" là **sai** (xem `docs/01-ky-thuat/decisions.md`, `docs/03-phu-luc-pm-sdlc/phase5-kiem-thu/defect-log.md` BUG-04). wazuh01 được trả `ossec.conf`
  về bản `syslog` gốc (`ossec.conf.bak-manual-1796322368`), xác nhận `wazuh-analysisd -t` OK trước khi restart.
- **2026-11-28**: `sync-to-wazuh01.ps1` được sửa để **tự trả NIC NAT wazuh01 về trạng thái trước khi chạy**
  (rollback hành vi mặc định cũ là "để ngắt" sau khi đồng bộ) — một dạng rollback hành vi script, không phải
  rollback dữ liệu.

## 3. Quy tắc an toàn trước khi rollback có restart `wazuh-manager`

**Bắt buộc kiểm `tail /var/ossec/logs/integrations.log` trước khi restart** — nếu alert đang gửi có `alert.id`
(epoch giây) cũ hơn nhiều so với giờ hiện tại, nghĩa là hàng đợi integratord còn tồn đọng: restart lúc này có
thể làm mất alert chưa gửi (xem BUG-05, rủi ro vận hành vẫn còn mở — `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`). Đợi hàng đợi
xử lý xong hoặc chấp nhận rủi ro mất alert đã biết trước khi tiếp tục rollback.

## 4. Rollback KHÔNG áp dụng

- Không có rollback dữ liệu nghiệp vụ (không có DB nghiệp vụ — xem `docs/03-phu-luc-pm-sdlc/phase3-thiet-ke/database-design.md`).
- Không có rollback phiên bản phần mềm third-party (OPNsense/Wazuh/Windows) — các phiên bản được pin cố định
  ngay từ đầu (`docs/01-ky-thuat/versions.md`), không có kế hoạch nâng cấp trong phạm vi đồ án nên không cần kịch bản
  rollback nâng cấp.
