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
**[`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md`](docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md)**.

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

Bộ tài liệu đầy đủ (7 phần thân bài + phụ lục) nằm ở [`docs/`](docs/) — chỉ mục chi tiết: [`docs/README.md`](docs/README.md).
Tóm tắt nhanh các file chính:

| # | Tài liệu | Nội dung |
|---|---|---|
| 1 | [`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md`](docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md) | Kiến trúc tổng thể: mạng, zoning, Wazuh, tích hợp SOAR, Tailscale, phiên bản — **đọc đầu tiên** |
| 2 | [`docs/04-trien-khai/trien-khai-cau-hinh.md`](docs/04-trien-khai/trien-khai-cau-hinh.md) | Chi tiết các bước đã cấu hình thật từng VM (fw01/wazuh01/web01/dc01/kali01) |
| 3 | [`docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md`](docs/phu-luc/kich-ban-kiem-thu-chi-tiet.md) | Chi tiết từng kịch bản tấn công S1, S2, S4–S8 |
| 4 | [`docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md`](docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md) | Kết quả & trạng thái kiểm thử từng kịch bản (ĐÃ PASS / chỉ API / chưa test) |
| 5 | [`docs/phu-luc/mo-hinh-moi-de-doa.md`](docs/phu-luc/mo-hinh-moi-de-doa.md) | Mô hình mối đe doạ (STRIDE, trust model Active Response/Four-Eyes) |
| 6 | [`docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md`](docs/05-kiem-thu-danh-gia/danh-gia-rui-ro-han-che.md) | Rủi ro & giới hạn ở mức đồ án (phạm vi cắt, môi trường lab) |
| 7 | [`docs/phu-luc/ma-tran-tuan-thu.md`](docs/phu-luc/ma-tran-tuan-thu.md) | Đối chiếu FR-xx/V-xx + MITRE ATT&CK |
| 8 | [`docs/phu-luc/phien-ban-va-tien-do.md`](docs/phu-luc/phien-ban-va-tien-do.md) | Phiên bản phần mềm đã pin, log thay đổi vs thiết kế, báo cáo tuần |
| 9 | [`docs/phu-luc/nhat-ky-quyet-dinh.md`](docs/phu-luc/nhat-ky-quyet-dinh.md) | Nhật ký quyết định — ADR (tra cứu khi cần "vì sao làm thế") |

> Tài liệu phụ: [`docs/phu-luc/interface-tich-hop-soar.md`](docs/phu-luc/interface-tich-hop-soar.md) (contract cho
> nhóm SOAR) + [`docs/01-ky-thuat/interface/`](docs/01-ky-thuat/interface/) (cert/khoá thật, không commit),
> [`docs/phu-luc/runbook-chi-tiet.md`](docs/phu-luc/runbook-chi-tiet.md) (runbook theo từng task),
> [`docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md`](docs/03-phan-tich-thiet-ke/thiet-ke-mang-zoning.md) (bảng IP/zoning),
> [`docs/phu-luc/snapshot-he-thong.md`](docs/phu-luc/snapshot-he-thong.md) (trạng thái chốt từng VM),
> [`docs/phu-luc/nghien-cuu-kha-thi.md`](docs/phu-luc/nghien-cuu-kha-thi.md) (SP1–SP6, nghiên cứu khả thi kỹ thuật).
>
> Tra cứu mã/thuật ngữ (ADR, T0xx, FR/V, P-xx, R-xx, "chế độ nhanh"…): [`docs/phu-luc/thuat-ngu.md`](docs/phu-luc/thuat-ngu.md).

## 3. Cấu trúc thư mục

| Thư mục | Nội dung |
|---|---|
| [`docs/`](docs/) | Toàn bộ tài liệu (xem §2 và [`docs/README.md`](docs/README.md)) |
| [`specs/001-soc-infra-lab/`](specs/001-soc-infra-lab/) | Đặc tả gốc: `spec.md`, `plan.md`, `tasks.md`, `quickstart.md`, `data-model.md`, `research.md`, `contracts/` |
| [`configs/`](configs/) | Cấu hình: `opnsense/` (firewall), `tailscale/` (ACL `policy.hujson`), `vmware/`, `wazuh/` (rule + cert + integration), `wazuh01-os/` (ufw/netplan/ssh/sudoers) |
| [`scripts/`](scripts/) | Script: `host/` (PowerShell — `lab-up.ps1`…), `wazuh01/`, `web01/` |
| [`tests/`](tests/) | Kiểm thử: `kali01/scenarios.sh` (kịch bản tấn công), `host/`, `wazuh01/`, `web01/` |
| [`evidence/`](evidence/) | Bằng chứng chạy thật: `raw/` (log smoke test), `P3-fw01/`, `T0xx/`, `S4-fix/`, `S7/`, `S8/`, `V-xx/`, `SPIKE-*/`… |
| `.specify/` | Khung spec-driven (constitution, template) |
| `.env.example` | Mẫu biến môi trường (bí mật thật nằm ở `.env`, **không** commit) |

## 4. Chạy lab nhanh

Chi tiết đầy đủ: [`docs/phu-luc/runbook-chi-tiet.md`](docs/phu-luc/runbook-chi-tiet.md). Tóm tắt (host Windows, PowerShell +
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
cấp API chặn/gỡ IP (`soar_response`) và webhook — xem
[`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md`](docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md) và
[`docs/phu-luc/mo-hinh-moi-de-doa.md`](docs/phu-luc/mo-hinh-moi-de-doa.md). **Ai cần xem phần SOAR/AI phải xin trực tiếp từ thành
viên phụ trách phần đó** — không suy ra từ repo này.

---

*Dữ liệu tailnet thật (IP/tên) đã được redact khỏi repo và lịch sử git (xem
[`docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md`](docs/03-phan-tich-thiet-ke/kien-truc-he-thong.md)).*
