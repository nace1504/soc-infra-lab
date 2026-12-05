# soc-infra-lab — Hạ tầng SOC (đồ án tốt nghiệp)

Đây là **phần hạ tầng (infrastructure)** của đồ án nhóm "SOC + SOAR/AI": một mạng doanh nghiệp thu nhỏ trên
VMware Workstation dùng để chứng minh chuỗi **tấn công → phòng thủ → phát hiện → phản ứng**, và cung cấp
kênh/API cho nhóm SOAR/AI tích hợp.

> **Phạm vi**: repo này **chỉ** gồm hạ tầng — 4 vùng mạng + firewall OPNsense, web/WAF, AD, SIEM Wazuh, máy
> tấn công Kali, và kênh tích hợp Tailscale trên `wazuh01`. **Phần SOAR/AI** (triage, playbook, dashboard
> duyệt, luồng phê duyệt Four-Eyes) do **một thành viên khác phụ trách ở repo riêng — KHÔNG có trong repo
> này** (xem [§ Phần SOAR/AI](#phần-soarai-không-thuộc-repo-này)).

Thực thi theo **"chế độ nhanh tối giản"** (quyết định 2026-11-26): **7 kịch bản** S1, S2, S4, S5, S6, S7, S8
(**bỏ S3**); mỗi kịch bản smoke test 3/3 có alert tới nhóm SOAR.

---

## 1. Kiến trúc tóm tắt

4 vùng mạng VMware host-only (L2 cô lập, DHCP tắt) → mọi lưu lượng giữa các vùng **bắt buộc qua `fw01`**.
`wazuh01` có thêm một NIC NAT **chỉ** cho Tailscale ra ngoài. Sơ đồ đầy đủ (mermaid) + bảng phiên bản phần mềm:
**[`docs/architecture.md`](docs/architecture.md) §2**.

```mermaid
graph LR
    KALI["kali01 — attacker<br/>Kali 2024.4"]
    subgraph WAN["WAN-sim 10.10.10.0/24"]
      KALI
    end
    subgraph DMZ["DMZ 10.10.20.0/24"]
      WEB["web01 — Nginx→Apache<br/>mod_security2+CRS+DVWA<br/>agent 001"]
    end
    subgraph INT["Internal 10.10.30.0/24"]
      DC["dc01 — AD corp.internal<br/>Win Server 2022, agent 002"]
    end
    subgraph SOC["SOC/Mgmt 10.10.40.0/24"]
      WZ["wazuh01 — Wazuh 4.14.11<br/>+ Tailscale"]
    end
    FW["fw01 — OPNsense 26.7<br/>(router/firewall)"]
    KALI --- FW
    WEB --- FW
    DC --- FW
    WZ --- FW
    WZ -. "NIC NAT → Tailscale" .-> SOAR["Nhóm SOAR/AI<br/>(repo riêng, ngoài phạm vi)"]
```

## 2. Đọc tài liệu theo thứ tự này

| # | Tài liệu | Nội dung |
|---|---|---|
| 1 | [`docs/architecture.md`](docs/architecture.md) | Kiến trúc tổng thể: mạng, zoning, Wazuh, tích hợp SOAR, Tailscale, phiên bản — **đọc đầu tiên** |
| 2 | [`docs/implementation.md`](docs/implementation.md) | Chi tiết các bước đã cấu hình thật từng VM (fw01/wazuh01/web01/dc01/kali01) — dùng cho phụ lục báo cáo |
| 3 | [`docs/scenarios/S1.md`](docs/scenarios/S1.md) | S1 — SQL injection vào DVWA |
| 4 | [`docs/scenarios/S2.md`](docs/scenarios/S2.md) | S2 — XSS (phản xạ + lưu trữ) |
| 5 | [`docs/scenarios/S4.md`](docs/scenarios/S4.md) | S4 — Brute force đăng nhập DVWA |
| 6 | [`docs/scenarios/S5.md`](docs/scenarios/S5.md) | S5 — Quét cổng từ WAN-sim |
| 7 | [`docs/scenarios/S6.md`](docs/scenarios/S6.md) | S6 — Truy cập vùng bị cấm |
| 8 | [`docs/scenarios/S7.md`](docs/scenarios/S7.md) | S7 — Brute force SMB vào AD |
| 9 | [`docs/scenarios/S8.md`](docs/scenarios/S8.md) | S8 — Leo thang đặc quyền AD (Domain Admins) |
| 10 | [`docs/test-plan.md`](docs/test-plan.md) | Kế hoạch & trạng thái kiểm thử từng kịch bản (ĐÃ PASS / chỉ API / chưa test) |
| 11 | [`docs/threat-model.md`](docs/threat-model.md) | Mô hình mối đe doạ (STRIDE, trust model Active Response/Four-Eyes) |
| 12 | [`docs/risks-limitations.md`](docs/risks-limitations.md) | Rủi ro & giới hạn ở mức đồ án (phạm vi cắt, môi trường lab) |
| 13 | [`docs/compliance-matrix.md`](docs/compliance-matrix.md) | Đối chiếu FR-xx/V-xx + MITRE ATT&CK |
| 14 | [`docs/weekly-report.md`](docs/weekly-report.md) | Báo cáo tiến độ tuần 1–6 (theo git log thật) |
| 15 | [`docs/decisions.md`](docs/decisions.md) | Nhật ký quyết định (tra cứu khi cần "vì sao làm thế") |

> Tài liệu phụ: [`docs/interface/`](docs/interface/) (contract cho nhóm SOAR), [`docs/runbooks/`](docs/runbooks/)
> (các bước dựng/vận hành), [`docs/network/`](docs/network/), [`docs/snapshots/`](docs/snapshots/),
> [`docs/CHANGES-vs-design.md`](docs/CHANGES-vs-design.md) (thiết kế gốc vs thực tế),
> [`docs/versions.md`](docs/versions.md) (pin phiên bản phần mềm), [`docs/vm-build-notes.md`](docs/vm-build-notes.md)
> (ghi chú dựng VM), [`docs/spikes/`](docs/spikes/) (SP1–SP5, nghiên cứu kỹ thuật).
>
> Tra cứu mã/thuật ngữ (ADR, T0xx, FR/V, P-xx, R-xx, "chế độ nhanh"…): [`docs/glossary.md`](docs/glossary.md).

## 3. Cấu trúc thư mục

| Thư mục | Nội dung |
|---|---|
| [`docs/`](docs/) | Toàn bộ tài liệu (xem §2) |
| [`specs/001-soc-infra-lab/`](specs/001-soc-infra-lab/) | Đặc tả gốc: `spec.md`, `plan.md`, `tasks.md`, `quickstart.md`, `data-model.md`, `research.md`, `contracts/` |
| [`configs/`](configs/) | Cấu hình: `opnsense/` (firewall), `tailscale/` (ACL `policy.hujson`), `vmware/`, `wazuh/` (rule + cert + integration), `wazuh01-os/` (ufw/netplan/ssh/sudoers) |
| [`scripts/`](scripts/) | Script: `host/` (PowerShell — `lab-up.ps1`…), `wazuh01/`, `web01/` |
| [`tests/`](tests/) | Kiểm thử: `kali01/scenarios.sh` (kịch bản tấn công), `host/`, `wazuh01/`, `web01/` |
| [`evidence/`](evidence/) | Bằng chứng chạy thật: `raw/` (log smoke test), `P3-fw01/`, `T0xx/`, `SPIKE-*/`… |
| `.specify/` | Khung spec-driven (constitution, template) |
| `.env.example` | Mẫu biến môi trường (bí mật thật nằm ở `.env`, **không** commit) |

## 4. Chạy lab nhanh

Chi tiết đầy đủ: [`docs/runbooks/morning.md`](docs/runbooks/morning.md). Tóm tắt (host Windows, PowerShell +
Git Bash):

```powershell
# 1. Bật lab theo profile (RAM host chỉ đủ MỘT profile/lúc): web = S1/S2/S4/S5/S6; ad = S7/S8
.\scripts\host\lab-up.ps1 -ProfileName web
```
```bash
# 2. Chạy một kịch bản từ máy tấn công (Sn ∈ s1,s2,s4,s5,s6,s7,s8)
ssh -i ~/.ssh/soc-lab_ed25519 kali@10.10.10.66 "bash scenarios.sh s1"
# 3. Xem alert đã gửi (mock) — hoặc integrations.log nếu trỏ SOAR thật
ssh -i ~/.ssh/soc-lab_ed25519 nguyen@10.10.40.10 "tail -3 /var/log/soc-webhook-mock/alerts.jsonl"
```

## Phần SOAR/AI (KHÔNG thuộc repo này)

Luồng **phê duyệt Four-Eyes**, **dashboard duyệt**, triage và việc **gọi Active Response API** là trách nhiệm
của **thành viên phụ trách SOAR/AI**, nằm ở **repo riêng không có trong dự án này**. Repo hạ tầng **chỉ** cung
cấp API chặn/gỡ IP (`soar_response`) và webhook — xem [`docs/architecture.md`](docs/architecture.md) §5.3–5.4
và [`docs/threat-model.md`](docs/threat-model.md) §4. **Ai cần xem phần SOAR/AI phải xin trực tiếp từ thành
viên phụ trách phần đó** — không suy ra từ repo này.

---

*Dữ liệu tailnet thật (IP/tên) đã được redact khỏi repo và lịch sử git (xem `docs/architecture.md` §6.4).*
