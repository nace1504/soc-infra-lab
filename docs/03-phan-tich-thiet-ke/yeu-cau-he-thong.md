# Phân tích Yêu cầu Hệ thống

> Tài liệu này gộp nội dung từ 5 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md -->

# BRD (Business Requirement Document)

> Hồi cứu 07/12/2026, viết lại ở mức nghiệp vụ (business) từ 5 User Story kỹ thuật trong
> `specs/001-soc-infra-lab/spec.md` §User Scenarios. Không lặp lại chi tiết acceptance scenario — xem
> `docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md` và spec.md cho phần đó.

## 1. Nhu cầu nghiệp vụ

Đồ án cần chứng minh một hệ thống SOC mô phỏng doanh nghiệp hoạt động đầu-cuối: từ hạ tầng mạng phân
vùng, tới các mục tiêu bị tấn công, tới hệ thống giám sát sinh alert, tới một nhóm phản ứng (SOAR/AI)
tiêu thụ alert đó. Hai "khách hàng nghiệp vụ" chính:

1. **Hội đồng/giảng viên đánh giá đồ án** — cần xem được kiến trúc, chạy kịch bản tấn công, và xác nhận
   hệ thống phát hiện đúng.
2. **Nhóm SOAR/AI (đồng đội)** — cần một nguồn alert thật, ổn định, đúng định dạng để phát triển và đánh
   giá phần phân loại/ứng phó của họ.

## 2. Yêu cầu nghiệp vụ theo nhóm (business needs → User Story)

| Nhu cầu nghiệp vụ | User Story tương ứng | Trạng thái |
|---|---|---|
| Chứng minh được chuỗi "tấn công web → WAF chặn/cho qua → alert" hoạt động | US1 — Phát hiện tấn công web vào DMZ (P1, MVP) | ✅ Đạt (S1, S2, S4) |
| Chứng minh mạng được phân vùng đúng least-privilege, mọi vi phạm bị chặn và ghi log | US2 — Phân vùng mạng và giám sát firewall (P1) | ✅ Đạt (S5, S6, đủ cả 5 zone-pair từ 07/12) |
| Mô phỏng được môi trường doanh nghiệp có Active Directory, phát hiện hành vi đáng ngờ trên đó | US3 — Giám sát xác thực AD (P2) | ✅ Đạt (S7, S8) |
| Cho nhóm SOAR/AI một nguồn alert thật, có tài liệu, không cần hỏi thêm | US4 — Interface cho nhóm SOAR/AI (P2) | ✅ Đạt phần lõi (webhook+pull hoạt động với SOAR thật); một số phần đo lường DEFERRED |
| Lab dựng lại được / khôi phục được bởi người khác | US5 — Tái lập và khôi phục lab (P3) | 🟡 Đạt một phần (snapshot + runbook có; đo thời gian khôi phục <30' DEFERRED) |

## 3. Giá trị kỳ vọng vs. giá trị thực đạt được

Giá trị kỳ vọng ban đầu (chứng minh năng lực hạ tầng + cấp dữ liệu cho SOAR) đã đạt được ở mức lõi:
7/7 kịch bản trong phạm vi sinh alert đúng, kênh tích hợp hoạt động với SOAR thật, và quá trình đối
chiếu dữ liệu 2 phía (hạ tầng ↔ SOAR) đã phát hiện và sửa được 4 lỗi thiết kế rule thật — một giá trị
nghiệp vụ phát sinh ngoài dự kiến ban đầu (minh hoạ lợi ích của tích hợp sớm giữa 2 hợp phần).

## 4. Giới hạn nghiệp vụ đã chấp nhận

Xem `docs/01-tong-quan/gioi-thieu-muc-tieu-pham-vi.md` §4 và `docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md` — quyết định cắt giảm phạm vi (bỏ S3,
chuyển sang smoke test) được đưa ra có chủ đích vì ràng buộc thời gian/tài nguyên, không phải do năng
lực kỹ thuật.

---
*Phase 2/8 — tiếp theo: `docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md`.*


---

<!-- Nguồn gốc: docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md -->

# SRS (Software/System Requirement Specification)

> Hồi cứu 07/12/2026. Đây là tài liệu **tổ chức lại** theo khung SRS chuẩn; nội dung MUST-statement đầy
> đủ của từng yêu cầu **không chép lại** ở đây — nguồn chính thức duy nhất là
> `specs/001-soc-infra-lab/spec.md` §Requirements (39 FR, từ FR-001 đến FR-029g).

## 1. Giới thiệu

- **Mục đích**: đặc tả yêu cầu hệ thống cho hạ tầng SOC mô phỏng doanh nghiệp.
- **Phạm vi**: xem `docs/01-tong-quan/gioi-thieu-muc-tieu-pham-vi.md` §4.
- **Định nghĩa/thuật ngữ**: `docs/phu-luc/thuat-ngu.md`.

## 2. Mô tả tổng quan hệ thống

Hệ thống gồm 4 vùng mạng (WAN/attacker, DMZ, Internal, SOC/Mgmt), 5 VM (fw01, web01, dc01, wazuh01,
kali01), vận hành theo run-profile (`web` hoặc `ad`) do giới hạn RAM host. Kiến trúc chi tiết:
`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md`, `docs/03-phan-tich-thiet-ke/thiet-ke-chi-tiet-he-thong.md`.

## 3. Yêu cầu cụ thể (specific requirements)

Nhóm theo chủ đề, mỗi nhóm trỏ về đúng mã FR trong spec.md (không diễn giải lại nội dung MUST để tránh
hai nguồn sự thật):

| Nhóm | Mã FR | Chủ đề |
|---|---|---|
| Phân vùng mạng & firewall | FR-001 – FR-005 | 4 vùng, default-deny, ma trận chính sách, logging, không ra mạng thật |
| DMZ: WAF + DVWA | FR-006 – FR-011 | WAF bắt buộc trước DVWA, log request, fail-closed |
| Internal: Active Directory | FR-012 – FR-013 | Domain controller, log sự kiện xác thực |
| SOC/Mgmt: Wazuh | FR-014 – FR-018 | Vị trí, dashboard, rule/alert, đồng bộ giờ, không mất log |
| Attacker & kịch bản | FR-019 – FR-021 | Vị trí máy attacker, tài liệu kịch bản, kịch bản AD không cần mở WAN→Internal |
| Interface SOAR/AI | FR-022 – FR-025g | Push+pull, quyền tối thiểu, tài liệu interface, kênh tích hợp Tailscale (7 yêu cầu con FR-025a–g) |
| Vận hành, tái lập, bảo mật | FR-026 – FR-029b | Snapshot, lưu cấu hình trong repo, đổi mật khẩu mặc định, ngân sách RAM, run profile |

Trạng thái đạt/chưa đạt của từng FR: `docs/phu-luc/ma-tran-tuan-thu.md` BẢNG 1A (đã có, không lặp lại).

## 4. Yêu cầu phi chức năng (Non-functional Requirements)

Spec gốc không tách riêng mục NFR; các yêu cầu phi chức năng được rút ra và tổng hợp tại
`docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md` (tài liệu kế tiếp trong Phase 2).

## 5. Yêu cầu giao diện ngoài (external interface requirements)

- Giao diện cho nhóm SOAR/AI: `docs/phu-luc/interface-tich-hop-soar.md`, `specs/001-soc-infra-lab/contracts/`.
- Giao diện quản trị: Wazuh dashboard (mặc định, chưa tuỳ biến — FR-015).
- Giao diện vận hành: `docs/06-van-hanh/huong-dan-van-hanh.md`, `docs/06-van-hanh/huong-dan-van-hanh.md`.

## 6. Ràng buộc thiết kế

RAM host 13,7 GB khả dụng → run-profile; không ra mạng thật (constitution nguyên tắc I); chỉ Tailscale
trên `wazuh01` ra Internet. Chi tiết: `.specify/memory/constitution.md`.

---
*Phase 2/8 — tiếp theo: `docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md`.*


---

<!-- Nguồn gốc: docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md -->

# Functional và Non-functional Requirements

> Hồi cứu 07/12/2026. FR đầy đủ: `specs/001-soc-infra-lab/spec.md` (39 mục, FR-001–FR-029g — xem
> `docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md` §3 cho bảng nhóm). Tài liệu này tập trung **rút ra và tổng hợp NFR**, vốn
> không được tách riêng trong spec gốc.

## Non-functional Requirements (rút ra từ spec + assumptions + thực tế vận hành)

| Loại NFR | Yêu cầu | Nguồn | Trạng thái thực tế |
|---|---|---|---|
| **Hiệu năng (Performance)** | Alert xuất hiện trên dashboard trong ≤ 60s từ hành vi tấn công (SC-002) | spec.md SC-002 | DEFERRED — chưa đo định lượng ≥95% |
| **Hiệu năng** | Webhook tới SOAR/AI trong ≤ 60s (SC-011) | spec.md SC-011 | 🟡 Smoke 3/3 tới mock; chưa đo ≥95% với SOAR thật |
| **Tài nguyên (Resource)** | Tổng RAM các VM chạy đồng thời ≤ ngân sách host (FR-029) | spec.md FR-029 | ✅ Đạt — run-profile giới hạn 13,7 GB thực tế |
| **Thời gian khởi động** | Mỗi profile sẵn sàng demo trong < 10 phút, không treo vì thiếu RAM (SC-012) | spec.md SC-012 | DEFERRED — chưa đo |
| **Khả năng phục hồi (Recoverability)** | Khôi phục toàn bộ lab về baseline trong < 30 phút (SC-008) | spec.md SC-008 | DEFERRED — có snapshot, chưa đo thời gian |
| **Độ tin cậy (Reliability)** | Log phát sinh khi Wazuh tạm dừng ≤ 10 phút không bị mất (FR-018) | spec.md FR-018 | ❌ Chưa đạt — liên quan R-AR3 |
| **Bảo mật (Security)** | Default-deny giữa mọi vùng mạng; chỉ 3 luồng được allowlist qua kênh tích hợp (FR-002, FR-025b) | spec.md | ✅ Đạt (ACL quản lý tay, chưa tự kiểm — R-NET-1) |
| **Bảo mật** | Tài khoản SOAR/AI quyền tối thiểu, không sửa được dữ liệu (FR-023) | spec.md FR-023 | ✅ Đạt — role `soar_read`, ghi → 403 |
| **Bảo mật** | Không lưu lượng nào từ lab ra mạng thật ngoài kênh tích hợp (FR-005, SC-009) | spec.md, constitution | ✅ Đạt — `egress-check` PASS |
| **Toàn vẹn dữ liệu (Integrity)** | Không có bí mật nào trong lịch sử repo (SC-010) | spec.md SC-010 | ✅ Đạt — gitleaks quét sạch, đã rewrite lịch sử dọn 3 giá trị tailnet |
| **Khả năng bảo trì (Maintainability)** | Mọi cấu hình/script/ma trận lưu trong repo, có version control (FR-027) | spec.md FR-027 | ✅ Đạt |
| **Khả năng chuyển giao (Portability/Reproducibility)** | Người khác dựng lại được lab chỉ bằng tài liệu trong repo (US5, V-43) | spec.md | 🟡 Có runbook đầy đủ; **chưa kiểm bởi người thứ ba** |
| **Khả năng quan sát (Observability)** | Dashboard xem alert theo nguồn/kịch bản/IP/thời gian (FR-015) | spec.md FR-015 | 🟡 Dùng dashboard Wazuh mặc định, chưa dựng dashboard riêng |

## Ghi chú

- Phần lớn NFR về đo lường định lượng (hiệu năng, thời gian khôi phục) bị **DEFERRED** có chủ đích do
  ràng buộc thời gian đồ án — xem `docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md` và `docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md` §1.
- NFR bảo mật là nhóm được ưu tiên và đạt tốt nhất trong các nhóm NFR, phù hợp với trọng tâm đồ án
  An Toàn Thông Tin.

---
*Phase 2/8 — tiếp theo: `docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md`.*


---

<!-- Nguồn gốc: docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md -->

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
  `docs/01-tong-quan/gioi-thieu-muc-tieu-pham-vi.md`.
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
*Phase 2/8 — tiếp theo: `docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md`.*


---

<!-- Nguồn gốc: docs/03-phan-tich-thiet-ke/yeu-cau-he-thong.md -->

# Requirements Traceability Matrix (RTM)

> Hồi cứu 07/12/2026. Mức chi tiết FR-xx ↔ trạng thái đã có đầy đủ tại `docs/phu-luc/ma-tran-tuan-thu.md`
> BẢNG 1A/1B (70+ dòng, không chép lại). Tài liệu này cho **góc nhìn ở mức User Story**, dễ tra cứu từ
> nhu cầu nghiệp vụ (BRD) xuống thiết kế, rule, và bằng chứng kiểm thử.

| User Story | FR liên quan | Thiết kế (HLD/LLD) | Rule Wazuh | Kịch bản kiểm thử | Bằng chứng | Trạng thái |
|---|---|---|---|---|---|---|
| US1 — Web DMZ | FR-001–FR-011 | `docs/03-phan-tich-thiet-ke/thiet-ke-chi-tiet-he-thong.md` §DMZ | 100101, 100103, 100110, 100119, 100120 | S1, S2, S4 | `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md` S1/S2/S4; `evidence/raw/s1-s2-crossfire-root-cause-20261206.txt` | ✅ |
| US2 — Phân vùng & firewall | FR-001–FR-005 | `docs/03-phan-tich-thiet-ke/thiet-ke-chi-tiet-he-thong.md` §Firewall, `docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md` | 100200, 100201, 100202–100206 | S5, S6 | `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md` S5/S6; `evidence/raw/s6-zonepairs-20261207.txt` | ✅ |
| US3 — AD | FR-012–FR-013 | `docs/03-phan-tich-thiet-ke/thiet-ke-chi-tiet-he-thong.md` §Internal/AD | 100301, 100304, 100305 | S7, S8 | `docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md` S7/S8; `evidence/raw/s8-privgroup-audit-20261207.txt` | ✅ |
| US4 — Interface SOAR/AI | FR-022–FR-025g | `docs/phu-luc/interface-tich-hop-soar.md`, `specs/001-soc-infra-lab/contracts/` | — (webhook/pull, không phải rule phát hiện) | Smoke 3/3 mọi kịch bản tới SOAR thật | `docs/phu-luc/nhat-ky-quyet-dinh.md` (28/11–01/12), `evidence/raw/final-regression-20261207.txt` | 🟡 (lõi đạt; đo định lượng DEFERRED; S8→SOAR webhook chưa kiểm chứng — R-INT-1) |
| US5 — Tái lập/khôi phục | FR-026, FR-029–FR-029b | `docs/06-van-hanh/huong-dan-van-hanh.md`, `docs/06-van-hanh/huong-dan-van-hanh.md` | — | — | Snapshot `20-demo-ready` | 🟡 (chưa đo thời gian khôi phục) |

## Liên kết ngược (test → requirement)

Mỗi kịch bản S1–S8 trong `docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md` đã ghi rõ FR/rule liên quan ở đầu file — RTM này chỉ tổng
hợp lại, không phải nguồn dữ liệu gốc.

## Khoảng trống truy vết còn lại

- US4, US5: chưa có bằng chứng định lượng đầy đủ (chỉ smoke test định tính) — xem
  `docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md` (R-INT-1 và các mục DEFERRED).

---
*Phase 2/8 — tiếp theo: `docs/phu-luc/ma-tran-tuan-thu.md`.*
