# Chỉ mục tài liệu — soc-infra-lab

Bộ tài liệu được thiết kế theo cấu trúc 7 phần, bám sát bố cục một báo cáo đồ án tốt nghiệp, cộng với phụ lục
chứa chi tiết kỹ thuật tham chiếu. Không còn tách riêng "PM/SDLC" và "SOC operations" — mỗi file gộp tất cả
nội dung liên quan vào một chỗ duy nhất.

## Thân bài (theo thứ tự đọc)

| # | File | Nội dung |
|---|---|---|
| 1 | [`01-tong-quan/gioi-thieu-muc-tieu-pham-vi.md`](01-tong-quan/gioi-thieu-muc-tieu-pham-vi.md) | Bối cảnh, mục tiêu, phạm vi, kế hoạch thực hiện (WBS/tiến độ) |
| 2 | [`02-co-so-ly-thuyet/nen-tang-cong-nghe.md`](02-co-so-ly-thuyet/nen-tang-cong-nghe.md) | Nền tảng lý thuyết: SOC, WAF/ModSecurity, SIEM/Wazuh, AD, SOAR, MITRE ATT&CK, STRIDE |
| 3 | [`03-phan-tich-thiet-ke/`](03-phan-tich-thiet-ke/) | Yêu cầu hệ thống, kiến trúc, thiết kế mạng/zoning, thiết kế chi tiết (HLD/LLD/SDD), thiết kế phát hiện (detection use-case + ATT&CK mapping) |
| 4 | [`04-trien-khai/`](04-trien-khai/) | Triển khai & cấu hình từng VM, quy trình kỹ thuật (coding standard, hardening, detection engineering lifecycle) |
| 5 | [`05-kiem-thu-danh-gia/`](05-kiem-thu-danh-gia/) | Kết quả kiểm thử (7 kịch bản, defect, security/perf test), đánh giá rủi ro & giới hạn |
| 6 | [`06-van-hanh/`](06-van-hanh/) | Hướng dẫn vận hành SOC: runbook hàng ngày, triage/escalation, playbook xử lý theo từng loại alert, backup/DR, chính sách bảo mật |
| 7 | [`07-ket-luan/`](07-ket-luan/) | Bài học rút ra, kết quả đạt được, hướng phát triển |

## Phụ lục (chi tiết tham chiếu, không cần đọc tuần tự)

| File | Nội dung |
|---|---|
| [`phu-luc/nhat-ky-quyet-dinh.md`](phu-luc/nhat-ky-quyet-dinh.md) | ADR — log quyết định kỹ thuật theo ngày (bao gồm BUG-04) |
| [`phu-luc/mo-hinh-moi-de-doa.md`](phu-luc/mo-hinh-moi-de-doa.md) | Threat model STRIDE + bảng rủi ro R-xxx |
| [`phu-luc/thuat-ngu.md`](phu-luc/thuat-ngu.md) | Bảng thuật ngữ |
| [`phu-luc/ma-tran-tuan-thu.md`](phu-luc/ma-tran-tuan-thu.md) | Ma trận FR/Risk ↔ MITRE ATT&CK, yêu cầu bảo mật |
| [`phu-luc/phien-ban-va-tien-do.md`](phu-luc/phien-ban-va-tien-do.md) | Phiên bản phần mềm đã pin, ghi chú build VM, log thay đổi vs thiết kế, báo cáo tuần |
| [`phu-luc/interface-tich-hop-soar.md`](phu-luc/interface-tich-hop-soar.md) | Hợp đồng API/webhook với nhóm SOAR |
| [`phu-luc/kich-ban-kiem-thu-chi-tiet.md`](phu-luc/kich-ban-kiem-thu-chi-tiet.md) | Chi tiết từng kịch bản tấn công S1–S8 |
| [`phu-luc/runbook-chi-tiet.md`](phu-luc/runbook-chi-tiet.md) | Runbook theo từng task T0xx |
| [`phu-luc/snapshot-he-thong.md`](phu-luc/snapshot-he-thong.md) | Trạng thái chốt từng VM |
| [`phu-luc/nghien-cuu-kha-thi.md`](phu-luc/nghien-cuu-kha-thi.md) | 5 spike nghiên cứu khả thi kỹ thuật (SP1–SP5) |

## Nguyên tắc tổ chức

- Mỗi file trong thân bài là **một điểm dừng duy nhất** cho chủ đề đó — không còn tách theo khung PM/SDLC
  8 pha hay khung SOC-CMM song song như trước, tránh trùng lặp.
- Phụ lục chỉ chứa nội dung tham chiếu/chi tiết (log, snapshot, runbook cụ thể) — không phải nội dung cần
  đọc để hiểu hệ thống.
- Các tài liệu PM thuần thủ tục không phục vụ mục tiêu đồ án (Stakeholder Register, RACI, UAT thương mại,
  SLA/OLA, Statement of Applicability ISO 27001, Change Request Form, Data Disposal Certificate, SOC
  Maturity self-score, Business Case/Feasibility Study độc lập, Database/UI-UX design N/A, Go-live Checklist,
  Handover Document, Rollback Plan, Training Admin Guide, Asset Inventory, Risk Treatment Plan, Version
  Control Document Log...) đã được loại bỏ hoàn toàn, không gộp vào đâu cả — toàn bộ lịch sử các file này vẫn
  còn trong Git.
