# Handover Document

**Vai trò tài liệu**: Project Manager. Bàn giao trạng thái cuối của phần hạ tầng (`soc-infra-lab`) tại thời
điểm hoàn tất tài liệu hoá, cho người kế tiếp (thành viên khác, hoặc chính tác giả quay lại sau một thời gian).

## 1. Trạng thái bàn giao tại 2026-12-07

- **Đã hoàn thành**: 5 VM dựng xong, 7/7 kịch bản tấn công có rule phát hiện đúng, webhook SOAR hoạt động cho
  6/7 kịch bản, bộ tài liệu đầy đủ theo khung 8-phase (repo này).
- **Chưa hoàn thành / cần người kế tiếp lưu ý**:
  - R-INT-1: chưa xác minh SOAR gọi lại Active Response thật qua webhook end-to-end.
  - BUG-05 (rủi ro vận hành): mất alert nếu restart `wazuh-manager` lúc hàng đợi integratord tồn đọng — chưa
    sửa code, chỉ có quy tắc vận hành (kiểm `integrations.log` trước khi restart).
  - R-DC-1: Windows Server Evaluation hết hạn 180 ngày từ 2026-11-25 (~2027-05-24) — cần gia hạn hoặc cài lại
    trước hạn nếu còn dùng lab.
  - Four-Eyes (duyệt người trước AR) chưa có bằng chứng triển khai cho bất kỳ kịch bản nào.

## 2. Tài sản bàn giao

| Tài sản | Vị trí |
|---|---|
| Mã nguồn/script hạ tầng | `scripts/`, `configs/` (repo) |
| Tài liệu kỹ thuật | `docs/` (bao gồm bộ tài liệu Phase 1–8 vừa hoàn thành) |
| Spec gốc (nguồn sự thật yêu cầu) | `specs/001-soc-infra-lab/` |
| Snapshot VM | Lưu cục bộ trên máy host (không nằm trong git — chỉ cấu hình/export) |
| Bí mật vận hành (`.env*`) | **Không** trong repo — bàn giao qua kênh riêng (không ghi trong tài liệu này) |

## 3. Đầu mối liên hệ

| Vai trò | Người | Kênh |
|---|---|---|
| Tác giả phần hạ tầng | Doãn Hữu Nguyên (B22DCAT213) | GitHub `nace1504` |
| Đội SOAR | Quang | repo `SOC-AIsoar-HybridRAG` |
| GVHD | `[CẦN BỔ SUNG: tên và kênh liên hệ GVHD]` | — |

## 4. Khuyến nghị cho người kế tiếp

1. Đọc `docs/03-phu-luc-pm-sdlc/phase6-nghiem-thu-golive/training-admin-guide.md` trước khi thao tác.
2. Ưu tiên xử lý R-INT-1 và BUG-05 nếu tiếp tục phát triển lab theo hướng production-like.
3. Theo dõi hạn Windows Server Evaluation (R-DC-1) nếu còn dùng dc01 sau 2027-05-24.
4. Giữ nguyên nguyên tắc ghi `docs/01-ky-thuat/decisions.md` cho mọi quyết định mới — kể cả quyết định sau này bị phát
   hiện là sai (xem BUG-04 làm ví dụ về giá trị của việc ghi lại quá trình, không chỉ kết luận).
