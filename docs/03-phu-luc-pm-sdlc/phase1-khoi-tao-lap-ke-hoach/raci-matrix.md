# RACI Matrix (Phân vai trò)

> Hồi cứu 07/12/2026. Đồ án gồm 2 hợp phần độc lập ghép nối qua interface công bố; RACI dưới đây phản
> ánh phân công thực tế, không phải phân công lý thuyết.
>
> R = Responsible (thực hiện), A = Accountable (chịu trách nhiệm cuối), C = Consulted (được hỏi ý kiến),
> I = Informed (được thông báo)

| Nhóm công việc | Hữu (hạ tầng) | Quang (SOAR/AI) | GVHD |
|---|---|---|---|
| Thiết kế mạng, phân vùng, firewall (OPNsense) | R/A | I | I |
| WAF + DVWA (web01) | R/A | I | I |
| Active Directory (dc01) | R/A | I | I |
| Wazuh (cài đặt, rule, dashboard) | R/A | C (yêu cầu định dạng alert) | I |
| Kênh tích hợp (Tailscale ACL, webhook, API Wazuh) | R/A | C | I |
| Kịch bản tấn công (S1–S8) & kiểm thử | R/A | I | I |
| SOAR nhận alert, phân loại, RAG | I | R/A | I |
| Active Response — thực thi lệnh | C (cung cấp API) | R/A | I |
| Four-Eyes / Break-Glass approval | I | R/A | I |
| Phát hiện & vá lỗi rule Wazuh (100103, 100304, …) | R/A | C (đối chiếu log SOAR nhận được — nguồn phát hiện ban đầu) | I |
| Tài liệu phần hạ tầng (`soc-infra-lab`) | R/A | I | C (phê duyệt) |
| Tài liệu phần SOAR/AI | I | R/A | C (phê duyệt) |
| Báo cáo đồ án tổng hợp (ghép 2 phần) | R (phần hạ tầng) | R (phần SOAR) | A (phê duyệt cuối) |
| Bảo vệ đồ án | R | R | A |

## Ghi chú

- Vì chỉ có 2 thành viên phụ trách 2 hợp phần tách biệt, phần lớn công việc trong mỗi hợp phần có
  Responsible = Accountable = cùng một người (không có tầng phê duyệt trung gian trong nhóm).
- Các lỗi rule phát hiện trong phiên 06–07/12/2026 (100103, 100304) được phát hiện qua **đối chiếu log
  SOAR thật nhận được** — minh hoạ giá trị thực tế của việc 2 bên trao đổi dữ liệu chéo dù phát triển
  độc lập (xem `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-charter.md` §3).

---
*Phase 1/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/stakeholder-register.md`.*
