# Bảng thuật ngữ & mã tham chiếu — SOC infra lab

> Giải nghĩa các mã/thuật ngữ dùng xuyên suốt `docs/`. Người đọc báo cáo không tham gia làm lab dùng bảng này để
> tra nhanh mà không cần mở `specs/`. Nội dung chi tiết nằm ở cột "Nguồn / xem thêm".

## Mã quyết định & thay đổi

| Mã | Nghĩa | Nguồn / xem thêm |
|---|---|---|
| **ADR** | *Architecture Decision Record* — bản ghi một quyết định kiến trúc. | — |
| **ADR-63** | Quyết định mở rộng phạm vi Active Response (thêm S1/S2 ngoài S4/S7), `SOAR_EDR_RULE_IDS = 100101, 100103, 100110, 100120, 100301`, timeout 900 s, trigger bằng API từ SOAR. | `docs/01-ky-thuat/decisions.md` 2026-12-03; `docs/01-ky-thuat/architecture.md` §5.3 |
| **W-xx** (vd **W-05**) | Mã hạng mục công việc/thay đổi nhỏ trong tiến trình. W-05 = webhook sender ký thêm header `X-SOC-Signature-V2` (HMAC `timestamp + "." + body`), chạy song song V1. | `docs/01-ky-thuat/weekly-report.md` Tuần 4 |
| **T0xx** (vd T022, T093, T070–T075) | Mã *task* theo đặc tả gốc (spec-driven). "DEFERRED" = hoãn theo quyết định chế độ nhanh. | `specs/001-soc-infra-lab/tasks.md` |
| **FR-xx** | *Functional Requirement* — yêu cầu chức năng. | `specs/001-soc-infra-lab/spec.md`; đối chiếu ở `docs/01-ky-thuat/compliance-matrix.md` Bảng 1A |
| **V-xx** | *Verification / Acceptance criterion* — tiêu chí nghiệm thu. | `specs/001-soc-infra-lab/quickstart.md`; đối chiếu ở `docs/01-ky-thuat/compliance-matrix.md` Bảng 1B |
| **SC-0xx** | *Success Criteria* — chỉ tiêu đo lường (vd ≥ 95 %, < 60 s). Nhiều SC-0xx DEFERRED (chỉ smoke test). | `specs/001-soc-infra-lab/spec.md` |
| **R-xx** (R-AR1…R-WAF-1, R-OPS1/2, R-DC-1, R-NET-1) | Mã rủi ro trong mô hình mối đe doạ. | `docs/01-ky-thuat/threat-model.md` §4–§6; tóm tắt `docs/01-ky-thuat/risks-limitations.md` §5 |
| **P01–P15, P10k** | Mã rule firewall (ma trận chính sách phân vùng trên fw01). | `docs/01-ky-thuat/network/policy-matrix.md`; `docs/01-ky-thuat/architecture.md` §3 |
| **SP1–SP5** | Mã *spike* (nghiên cứu kỹ thuật ngắn): SP1 cgroup-egress, SP2 DNS, SP3 VMware-NAT, SP4 tailnet, SP5 vmrun-NIC. | `docs/01-ky-thuat/spikes/` |

## Thuật ngữ hạ tầng

| Thuật ngữ | Nghĩa |
|---|---|
| **chế độ nhanh (tối giản)** | Quyết định 2026-11-26 chuyển sang phạm vi rút gọn vì thời hạn đồ án: 7 kịch bản (S1, S2, S4–S8; **bỏ S3**), chỉ smoke test 3/3, nhiều hạng mục đo lường/tự động hoá DEFERRED. Xem `docs/01-ky-thuat/decisions.md` 2026-11-26, `docs/01-ky-thuat/architecture.md` §7. |
| **agent 001 / agent 002** | ID agent Wazuh cố định: **001 = web01** (DMZ), **002 = dc01** (Internal). |
| **profile `web` / `ad` / `integration`** | Nhóm VM bật cùng lúc (host chỉ đủ RAM một profile): `web` = fw01+wazuh01+web01+kali01 (S1–S6); `ad` = fw01+wazuh01+dc01+kali01 (S7/S8); `integration` = như `web` + thiết bị nhóm SOAR. Xem `docs/01-ky-thuat/test-plan.md` §0.1. |
| **WAN-sim** | Vùng mô phỏng "Internet ngoài" bằng dải RFC1918 `10.10.10.0/24` (không phải Internet thật). |
| **Four-Eyes** | Phê duyệt hai người (human-in-the-loop) trước khi gọi Active Response — **thuộc phía SOAR/AI, ngoài repo này**. Xem `docs/01-ky-thuat/architecture.md` §5.4, `docs/01-ky-thuat/threat-model.md` §4.3. |
| **mock / SOAR thật** | `SOAR_WEBHOOK_MOCK=1` → receiver giả trên wazuh01; `=0` → endpoint SOAR thật. |

## Rule Wazuh built-in (dùng trực tiếp, không phải rule lab)

| Rule | Ý nghĩa |
|---|---|
| **650** | "Active Response JSON Messages Grouped" (decoder `ar_log_json`) — cha của 100150. |
| **651 / 652** | Kết quả `firewall-drop` trên Linux (web01): **651** chặn IP / **652** gỡ IP. |
| **657** | "Active response" chung (mọi script AR) — cha của 100151/100152 (dùng cho `netsh` trên dc01). |
| **30401 / 30411** | Rule ModSecurity cha (cha của 100101/100103 và 100110). |
| **87701** | Rule pf/OPNsense cha (cha của 100200). |
| **60122** | Rule Windows "đăng nhập thất bại (4625)" cha (cha của 100301). |

> Rule **lab tùy chỉnh** (100101…100305, 100150–100152) và tham số đầy đủ: `docs/01-ky-thuat/architecture.md` §4.2 và
> `configs/wazuh/rules/*.xml`.
