# Acceptance Certificate (hồi cứu)

**Vai trò tài liệu**: Project Sponsor / QA Lead. Mẫu biên bản nghiệm thu nội bộ cho phần hạ tầng
(`soc-infra-lab`) của đồ án tốt nghiệp nhóm. Không thay thế biên bản chấm điểm chính thức của hội đồng PTIT.

## Thông tin dự án

- **Tên dự án**: Hệ thống SOC — đồ án tốt nghiệp nhóm (phần hạ tầng)
- **Repo**: `soc-infra-lab` (github.com/nace1504/soc-infra-lab)
- **Người thực hiện phần hạ tầng**: Doãn Hữu Nguyên (B22DCAT213)
- **Ngày lập biên bản**: 2026-12-07

## Hạng mục nghiệm thu

| Hạng mục | Tiêu chí | Kết quả | Chấp nhận? |
|---|---|---|---|
| Hạ tầng mạng phân vùng (4 vùng + Tailnet) | Đúng zoning, cô lập, không rò rỉ ra mạng thật | Đạt — `egress-check.sh`/`lab-netcheck` PASS | ✅ |
| WAF + DVWA | Chặn SQLi/XSS, ghi log | Đạt (2 rule từng có FP đã vá) | ✅ |
| Windows AD | Domain, user mẫu, giám sát nhóm đặc quyền | Đạt (rule 100304/100305) | ✅ |
| SIEM (Wazuh) | 7/7 kịch bản phát hiện đúng | Đạt | ✅ |
| Tích hợp SOAR (webhook) | Gửi alert qua HTTPS, TLS CA riêng | Đạt 6/7 kịch bản có bằng chứng (S8 thiếu) | ⚠️ Chấp nhận có điều kiện |
| Active Response tự động + Four-Eyes | Chặn IP tự động có duyệt người | **Chưa đạt** — 0/3 kịch bản hoàn thành trọn vẹn qua SOAR | ❌ Không chấp nhận ở mức "hoàn chỉnh" |
| Tài liệu hoá | Đầy đủ theo khung 8-phase CNTT/ATTT | Đạt (bộ tài liệu này) | ✅ |

## Kết luận

Phần hạ tầng **được chấp nhận ở mức "đạt mục tiêu lõi đồ án"** (chứng minh năng lực phát hiện tấn công qua
nhiều lớp phòng thủ, có tài liệu hoá đầy đủ, minh bạch về giới hạn). **Không được chấp nhận ở mức "hệ thống
SOC hoàn chỉnh production-ready"** — tầng phản ứng tự động (Active Response + Four-Eyes) còn là khoảng trống
đã biết, ghi công khai trong `docs/01-ky-thuat/risks-limitations.md` và không che giấu trong tài liệu nghiệm thu này.

## Chữ ký (hồi cứu — không phải quy trình ký thật đã diễn ra)

| Vai trò | Tên | Ngày | Ghi chú |
|---|---|---|---|
| Người thực hiện | Doãn Hữu Nguyên | 2026-12-07 | Tự đánh giá |
| Đồng đội (SOAR) | Quang | — | Chưa có xác nhận bằng văn bản trong repo |
| GVHD | `[CẦN BỔ SUNG: tên GVHD]` | — | Chưa có biên bản chính thức trong repo tại thời điểm viết |
