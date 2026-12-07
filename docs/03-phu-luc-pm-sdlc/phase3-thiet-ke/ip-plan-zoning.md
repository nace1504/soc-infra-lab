# Network Diagram / IP Plan / Zoning

**Vai trò tài liệu**: Network Architect. **Nguồn**: `docs/01-ky-thuat/network/vmnet-config.md`, `docs/01-ky-thuat/network/policy-matrix.md`,
`docs/01-ky-thuat/architecture.md` §2–3, `specs/001-soc-infra-lab/data-model.md` §1. Tài liệu này tổng hợp góc nhìn "network
diagram + IP plan + zoning" theo danh mục chuẩn Phase 3; không lặp lại chi tiết rule đã có ở `policy-matrix.md`.

## 1. Sơ đồ zoning (logic)

```mermaid
flowchart LR
    subgraph WANSIM["WAN-sim — VMnet2 (10.10.10.0/24)"]
        kali["kali01 (attacker)\n10.10.10.66"]
    end
    subgraph DMZ["DMZ — VMnet3 (10.10.20.0/24)"]
        web["web01 (nginx+ModSecurity+DVWA)\n10.10.20.x"]
    end
    subgraph INT["Internal — VMnet4 (10.10.30.0/24)"]
        dc["dc01 (Windows AD)\n10.10.30.x"]
    end
    subgraph SOC["SOC/Mgmt — VMnet5 (10.10.40.0/24)"]
        wazuh["wazuh01 (manager+indexer+dashboard)\n10.10.40.10"]
        host["Host (quản trị)\n10.10.40.1"]
    end
    subgraph NAT["NAT egress — VMnet8 (192.168.111.0/24)"]
        nat["Internet / package mirrors"]
    end

    kali -- "P01/P02 (HTTP/HTTPS pass, còn lại block)" --> web
    web -- "P03 (1514/1515 agent)" --> wazuh
    web -. "P05/P06 block (log → 100204)" .-> dc
    dc -- "P07 (agent)" --> wazuh
    dc -. "P09 block" .-> web
    host -- "P10/P10k/P11 (quản trị TCP 22/3389/5985/443)" --> web & dc & kali & wazuh
    wazuh -. "P12 DNS/NTP" .-> SOC
    kali -. "P15 block TAILNET/NAT_VMNET (mọi vùng)" .-> NAT
```

Nguyên tắc zoning (research R-03, đã kiểm T002): mỗi vùng là VMnet host-only riêng, **không** host virtual
adapter (trừ SOC/Mgmt) và **không** DHCP của VMware — buộc toàn bộ lưu lượng liên-vùng đi qua `fw01`
(OPNsense), không có đường tắt L2.

## 2. Bảng IP / subnet

| Vùng | VMnet | Subnet | Thiết bị | IP |
|---|---|---|---|---|
| WAN-sim | VMnet2 | 10.10.10.0/24 | kali01 (eth0) | 10.10.10.66 |
| DMZ | VMnet3 | 10.10.20.0/24 | web01 | 10.10.20.x (xem `vmnet-config.md`) |
| Internal | VMnet4 | 10.10.30.0/24 | dc01; kali01 (eth2, chỉ profile `ad`) | 10.10.30.x; 10.10.30.66 |
| SOC/Mgmt | VMnet5 | 10.10.40.0/24 | wazuh01; host (adapter) | 10.10.40.10; 10.10.40.1 |
| NAT egress | VMnet8 | 192.168.111.0/24 | mọi VM (ethernet1 provisioning) | DHCP VMware mặc định |
| Tailnet (overlay) | — | 100.64.0.0/10 (+ v6 fd7a:115c:a1e0::/48) | wazuh01 ↔ SOAR (Quang) | qua `tailscale0`, chỉ TCP 443 (xem `docs/01-ky-thuat/decisions.md` 2026-11-28) |

**Lưu ý triển khai thực tế** (khác thiết kế gốc, đã chốt `decisions.md`):
- `wazuh01` giữ `ethernet1.startConnected = TRUE` (NIC NAT) có chủ đích cho webhook ổn định — ngoại lệ ghi nhận,
  không ảnh hưởng ufw/egress.
- `kali01` dual-homed cố định (VMnet2 + VMnet4, `ip_forward=0`), **không** đổi NIC/IP theo profile như kế hoạch
  gốc — lý do và cơ chế bảo đảm phân vùng: `docs/01-ky-thuat/decisions.md` 2026-11-30.

## 3. Zoning ↔ chính sách (tóm tắt, chi tiết xem `policy-matrix.md`)

| Luồng | Cho phép | Rule | Mục đích diễn tập |
|---|---|---|---|
| WAN-sim → DMZ | TCP 80/443 | P01 | S1/S2/S4 (SQLi/XSS/brute-force vào DVWA) |
| WAN-sim → mọi vùng khác | block + log | P02, P15 | S5 (port scan) |
| DMZ → SOC | TCP 1514/1515 (agent) | P03 | Wazuh agent web01 |
| DMZ → Internal | block + log | P05 (alert 100204) | S6 |
| DMZ → mọi nơi khác | block + log | P06 | S6 |
| Internal → SOC | agent | P07 | Wazuh agent dc01 |
| Internal → DMZ/WAN | block + log | P09 | S6; S7 nguồn brute-force SMB tới dc01 nằm trong Internal (không qua fw01) |
| Mgmt (host) → mọi VM | TCP 22/3389/5985/443 | P10/P10k/P11 | quản trị, không phải traffic tấn công |
| Mọi vùng → Tailnet/NAT | block (trừ wazuh01 egress đã duyệt) | P15 | ngăn rò rỉ ra ngoài lab |

## 4. Khác biệt so với thiết kế gốc

- S3 (kịch bản thứ 3 trong kế hoạch gốc) đã loại khỏi phạm vi — xem `spec.md` US section, **không** ảnh hưởng
  zoning (vùng DMZ/Internal không đổi).
- Path ghi log firewall: OPNsense ghi **UUID rule** vào filterlog, không phải mô tả — bảng map UUID→Pxx là
  `policy-matrix.md`, không lặp lại ở đây.
