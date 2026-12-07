# Change Request (CR) Form & Log

**Vai trò tài liệu**: Change Manager. Dự án quy mô 2 người không vận hành CR board chính thức (Jira/ServiceNow);
mọi thay đổi hạ tầng có ảnh hưởng thực tế đã được ghi lại trực tiếp vào `docs/01-ky-thuat/decisions.md` tại thời điểm xảy ra
(mô hình ADR nhẹ). Tài liệu này cung cấp (1) **mẫu CR** chuẩn cho phần còn lại của dự án/giai đoạn vận hành sau
go-live, và (2) ánh xạ các thay đổi quan trọng nhất **đã xảy ra** sang mẫu đó để minh hoạ.

## 1. Mẫu Change Request

```
CR-ID:           CR-YYYYMMDD-NN
Ngày đề xuất:
Người đề xuất:
Thành phần ảnh hưởng:    (VM / rule / network / script / tài liệu)
Mô tả thay đổi:
Lý do / nguyên nhân:
Đánh giá rủi ro (nếu không làm / nếu làm sai):
Phương án rollback:
Người phê duyệt:         (dự án 2 người: phê duyệt chéo giữa Hữu/Quang cho phần liên quan tới interface;
                          GVHD phê duyệt cho thay đổi phạm vi lớn, ví dụ bỏ S3)
Trạng thái:              Đề xuất / Đang làm / Đã áp dụng / Đã rollback
Bằng chứng xác minh:
```

## 2. Ví dụ ánh xạ thay đổi thật đã xảy ra (minh hoạ, không phải log đầy đủ — log đầy đủ là `docs/01-ky-thuat/decisions.md`)

| CR (hồi cứu) | Thành phần | Mô tả | Rollback thực hiện? |
|---|---|---|---|
| CR-20261126-01 | RAM/phạm vi | Đo RAM thực tế 13,7 GB → giảm phạm vi 1 profile/lúc, bỏ S3 (`project-charter.md` dòng 104) | Không cần — quyết định giữ |
| CR-20261128-01 | Webhook SOAR | Đổi cổng 8443→443, path `/wazuh`→`/api/webhook/wazuh` | Không — đã chốt production path |
| CR-20261203-01 | Wazuh rule 651/652 | Chẩn đoán "log_format sai" → sửa `configure.sh` section 1c | **Có** — revert tại commit 08d06dc sau khi đính chính 2026-12-04 phát hiện chẩn đoán sai |
| CR-20261206-01 | Rule 100103 | `<match>XSS</match>` → `<match>id "941</match>` | Không cần rollback — hồi quy xác nhận giảm FP 25→3 |
| CR-20261207-01 | Rule 100304 | Regex không anchor → anchor `^...$` | Không cần rollback — hồi quy 7/7 xác nhận |

## 3. Nhận xét quy trình

Điểm mạnh quan sát được: CR-20261203-01 cho thấy quy trình ghi cả **quyết định sai** (không chỉ quyết định đúng)
và tự sửa lại 1 ngày sau khi có bằng chứng phản bác — đây là thực hành tốt hơn nhiều dự án thật (thường chỉ giữ
lại kết luận cuối, mất dấu quá trình). Điểm hạn chế: không có bước phê duyệt độc lập trước khi áp dụng thay đổi
(team 2 người, áp dụng rồi mới ghi) — chấp nhận được ở quy mô đồ án, nhưng không phù hợp nếu mở rộng lên hệ
thống production nhiều người vận hành.
