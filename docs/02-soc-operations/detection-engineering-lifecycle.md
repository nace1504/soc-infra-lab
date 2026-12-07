# Detection Engineering Lifecycle

**Vai trò tài liệu**: Detection Engineer. `docs/01-ky-thuat/decisions.md` đã ghi lại *lịch sử* 2 lần tune rule
thật (100103, 100304) như sự kiện theo ngày. Tài liệu này **khái quát hoá** quá trình đó thành quy trình lặp
lại được, dùng cho rule tiếp theo cần tune — không lặp lại chi tiết kỹ thuật (xem `docs/01-ky-thuat/design/LLD.md`
§4.3–4.4 cho case study đầy đủ).

## Vòng đời 7 bước (rút ra từ 2 lần làm thật)

```mermaid
flowchart LR
    A["1. Giả thuyết\n(nghi ngờ rule có vấn đề)"] --> B["2. Thu thập bằng chứng\n(alert thật, không suy luận)"]
    B --> C["3. Xác định nguyên nhân gốc\n(so khớp match condition với log)"]
    C --> D["4. Viết fix"]
    D --> E["5. Kiểm bằng wazuh-logtest\n(trước khi deploy)"]
    E --> F["6. Deploy + hồi quy toàn bộ\n(không chỉ rule vừa sửa)"]
    F --> G["7. Ghi ADR + cập nhật catalog"]
```

## Chi tiết từng bước (nguyên tắc rút ra, không phải lý thuyết suông)

### Bước 1–2: Giả thuyết + bằng chứng — **bài học quan trọng nhất từ BUG-04**
Không kết luận nguyên nhân chỉ từ suy luận tài liệu/kinh nghiệm chung. Luôn lấy **alert thật** từ
`alerts/*.json` hoặc evidence log trước khi tin một giả thuyết. BUG-04 (chẩn đoán "log_format sai") sai chính
vì bỏ qua bước này — xem `docs/01-ky-thuat/decisions.md` 2026-12-03/04.

### Bước 3: Xác định nguyên nhân gốc
Với rule dựa trên match string/regex (như 100103, 100304): kiểm **chính xác** chuỗi match đang dùng so với các
dòng log gây FP — phân loại FP theo pattern (ví dụ 100103: 25 FP ban đầu được phân loại thành nhiều nhóm trước
khi quyết định fix).

### Bước 4: Viết fix
Hai dạng fix đã áp dụng thật:
- **Neo theo ID cụ thể thay vì match tự do** (100103: `<match>XSS</match>` → `<match>id "941</match>`).
- **Anchor regex đầy đủ** (100304: thêm `^...$` cho từng nhánh OR).

### Bước 5: Kiểm bằng `wazuh-logtest` trước khi deploy
Chạy dòng log nguyên văn (từ alert thật, không phải log tự bịa) qua `wazuh-logtest` để xác nhận rule mới khớp
đúng case dương (TP) và không khớp case âm (FP) — làm **trước khi** đẩy vào manager.

### Bước 6: Deploy + hồi quy toàn bộ
Không chỉ test lại rule vừa sửa — chạy hồi quy **toàn bộ 7 kịch bản** (như đã làm 07/12: hồi quy 7/7 sau khi
gộp cả 2 bản vá 100103+100304), vì một thay đổi rule có thể ảnh hưởng rule khác qua decoder chung.

### Bước 7: Ghi ADR + cập nhật catalog
Thêm entry vào `docs/01-ky-thuat/decisions.md` (ngày, nguyên nhân, fix, số liệu hồi quy trước/sau) **và** cập
nhật dòng tương ứng trong `docs/02-soc-operations/detection-use-case-catalog.md` (cột "Trạng thái tune FP").
Nếu phát hiện chẩn đoán trước đó sai (như BUG-04): ghi đính chính, **không xoá** entry gốc.

## Ví dụ áp dụng quy trình cho rule tiếp theo cần tune (mẫu, chưa xảy ra thật)

Nếu phát hiện rule 100201 (port scan) có FP do một thiết bị quét cổng hợp lệ (ví dụ công cụ giám sát mạng nội
bộ) gây nhầm: bước 1 (giả thuyết: "IP X không phải tấn công") → bước 2 (lấy log thật xác nhận IP X là gì) →
bước 3 (so khớp điều kiện ngưỡng ≥15/60s có đúng là IP X vượt không) → … theo đúng 7 bước trên.

## Vì sao quy trình này KHÔNG mâu thuẫn với "thay đổi cấu hình" ở `patch-change-config-mgmt.md`

Tài liệu đó nói **thủ tục quản lý thay đổi chung** (backup trước khi sửa, idempotency). Tài liệu này nói
**riêng cho detection rule** — chi tiết hơn ở bước xác minh logic phát hiện (wazuh-logtest, phân loại FP),
không lặp lại nội dung chung.
