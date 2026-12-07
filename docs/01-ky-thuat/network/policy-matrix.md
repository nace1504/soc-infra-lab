# Ma trận chính sách `fw01` — P01–P15 ↔ rule thật (T028)

Nguồn yêu cầu: data-model §4.1 (+ P10k chốt 2026-11-25). Rule tạo trên GUI OPNsense 26.7 (runbook
`docs/01-ky-thuat/runbooks/T027-fw01.md` bước 6–11), đọc lại từ `config.xml` + `pfctl` ngày 2026-11-25
(`evidence/P3-fw01/20261125-1752/pf-rules.txt`). Alias: `configs/opnsense/aliases.md`.

**Quan trọng cho Wazuh (T034/1002xx)**: OPNsense 26.7 ghi **UUID của rule** vào trường label của `filterlog` (cột 4),
không ghi mô tả. Decoder/rule Wazuh phải map UUID → Pxx theo bảng dưới. UUID đổi nếu xoá và tạo lại rule → cập nhật bảng.

| Mã | Interface (pf) | Hành động | Nguồn → Đích : Dịch vụ | Log | UUID (label filterlog) | pf # | Kiểm (evidence `evidence/P3-fw01/…`) |
|---|---|---|---|---|---|---|---|
| P15 | WAN, DMZ, INT (em0/em1/em2), floating, quick | block | any → `TAILNET` | ✔ | `fcc50294-4252-4ae9-be18-26c313e01de6` | 25–27 | kali01, web01, dc01 → `100.100.100.100:53` timeout + log (`20261125-1639/step7-checks.txt`, `20261125-1724/step10-checks.txt`) |
| P15 | WAN, DMZ, INT, floating, quick | block | any → `NAT_VMNET` | ✔ | `3d1577fe-6c59-40ed-80c8-6b6cc0782c66` | 28–30 | kali01, web01, dc01 → `192.168.111.10:22` timeout + log (như trên) |
| P11 | SOC (em3) | pass | `HOST_MGMT` → SOC address : TCP 443, 22 (`P_FWMGMT`) | ✔ | `536060e7-0ff0-48fe-99e6-072b6a307b95` | 31–32 | GUI 200 + SSH sau khi tắt anti-lockout; log pass (`20261125-1542/step6-checks.txt`) |
| P10 | SOC | pass | `HOST_MGMT` → `LAB_DMZ` : TCP 22, 3389, 5985 (`P_MGMT`) | ✔ | `482c17b8-4a01-436f-80de-f1e8447ece4d` | 33–35 | SSH host → web01 (`…1542/step6-checks.txt`) |
| P10 | SOC | pass | `HOST_MGMT` → `LAB_INT` : `P_MGMT` | ✔ | `ed38f024-7d0e-45b7-a4d1-6582e3327b4f` | 36–38 | host → dc01:3389 True, :5985 qua fw01 (WinRM chưa bật) (`…1724/step10-checks.txt`) |
| P10k | SOC | pass | `HOST_MGMT` → `KALI01` : TCP 22 | ✔ | `0ebe1a9a-8b0f-48c4-a9c4-789fd87b5ca8` | 39 | SSH khoá host → kali01; `lab-netcheck` kali01 PASS (`…1542/step6-checks.txt`) |
| P12 | SOC | pass | `WAZUH` → SOC address : UDP 53, 123 (`P_DNSNTP`) | — | `7199bd28-2752-48e7-b1c0-1e10f62094d0` | 40–41 | SNTP wazuh01 → fw01 stratum 6; state UDP 53 wazuh01 → fw01 (`20261125-1748/step11-checks.txt`) |
| P13 | SOC | block | any → any | ✔ | `9f8fafe0-37c7-42f6-9413-80f85b4d8bec` | 42 | host → web01:80, kali01:80, dc01:445 bị chặn + log (`…1542`, `…1724`) |
| P01 | WAN (em0) | pass | any → `WEB01` : TCP 80, 443 (`P_WEB`) | ✔ | `ae058b51-8432-4f38-bef1-30e92ba71b4f` | 43–44 | kali01 → web01:80/443 RST (qua fw01; nginx chưa cài), log pass, bộ đếm tăng (`20261125-1647/step8-checks.txt`) |
| P02 | WAN | block | any → any | ✔ | `1a04871c-7d1c-44b3-b898-96731737a455` | 45 | kali01 → web01:22, wazuh01:1514, dc01:445, GUI qua WAN: timeout + log (`…1647`) |
| P03 | DMZ (em1) | pass | `WEB01` → `WAZUH` : TCP 1514, 1515 (`P_AGENT`) | — | `a0522424-a620-4e5b-b451-e24c96489040` | 46–47 | state SYN_SENT web01 → wazuh01:1514, bộ đếm (`20261125-1708/step9-checks.txt`) |
| P04 | DMZ | pass | `LAB_DMZ` → DMZ address : **UDP** 53, 123 (`P_DNSNTP`) | — | `bae6cf53-88cc-45ab-9d1d-30d36fadf1d9` | 48–49 | `dig @10.10.20.254` web01/fw01/wazuh01/dc01.lab.local đúng (`…1708`) |
| P05 | DMZ | block | `LAB_DMZ` → `LAB_INT` | ✔ | `ceb6324c-e6f8-4193-9f93-f5bf24bf96d9` | 50 | web01 → dc01:445 timeout + log (nguồn alert 100203) (`…1708`) |
| P06 | DMZ | block | any → any | ✔ | `14094d0e-2f2b-4a54-a2db-fb97d9c867af` | 51 | web01 → kali01:80, → 10.10.40.254:443 timeout + log (`…1708`) |
| P07 | INT (em2) | pass | `DC01` → `WAZUH` : `P_AGENT` | — | `43f26d29-91e3-4dc4-91b7-c7f7b2b33cca` | 52–53 | dc01 → wazuh01:1514 khớp rule (Packets 5) (`…1724`) |
| P08 | INT | pass | `LAB_INT` → INT address : UDP 123 | — | `15271300-4bc0-41d8-8781-ceac1ef2d707` | 54 | dc01 `w32tm /stripchart` → 10.10.30.254: −0.48 s (`…1748`, ảnh `dc01-w32tm.png`) |
| P09 | INT | block | any → any | ✔ | `2f442f0b-2cc0-4865-bcbd-7d3fc2a91106` | 55 | dc01 → web01:22, kali01:22 timeout + log (`…1724`) |
| P14 | (fw01 tự gửi) | pass | fw01 → `wazuh01` : TCP 514 (syslog BSD/RFC3164) | — | `fae559338f65e11c53669fc3642c93c2` (rule mặc định "pass out" của OPNsense, không phải rule riêng) | 24 | tcpdump em3: SYN fw01 → 10.10.40.10:514, RST (chưa có dịch vụ — T032/T034) (`…1748`) |

> **Thay đổi (2026-11-26)**: alert thực tế của P05 là **100204** (DMZ → Internal); 100203 = WAN → SOC. S6 dùng 100202–100206; 100201 (quét cổng) chỉ tính nguồn WAN-sim. Xem `configs/wazuh/rules/100200-firewall.xml`. Cột bằng chứng chính thức DEFERRED (T069).

Thứ tự hiệu lực: P15 (floating, quick) đứng trước mọi rule interface; trong mỗi interface là thứ tự trong bảng; mọi rule
`quick` → rule khớp đầu tiên thắng. Mỗi interface kết thúc bằng một rule block-all có log (P02, P06, P09, P13).

## Rule mặc định/hệ thống của OPNsense (không thuộc P01–P15)

| Label | pf # | Ý nghĩa | Ghi chú |
|---|---|---|---|
| (không label) | 2–9 | antispoof: chặn gói mang IP của một subnet đi vào từ interface khác | mặc định |
| `97a4b05767f50fda0c6db9a40db7d47b` | 10 | chặn mọi IPv6 (Interfaces → Settings → Turn off IPv6) | Q3 |
| `02f4bab031b57d1e30553ce08e0ec131` | 11–12 | default deny ngầm (không quick) — chỉ khớp khi không rule interface nào khớp | thấy khi interface chưa có rule (vd. DMZ trước bước 9) |
| `b477ac1c…`, `b454844…` | 13–20 | chặn cổng 0 | mặc định |
| `8b59cf89…`, `27ad7dee…` | 21–22 | `sshlockout` (brute force GUI/SSH) | mặc định |
| `add09fc9…` | 23 | `virusprot` | mặc định |
| `fae559338f65e11c53669fc3642c93c2` | 24 | pass out mọi gói rời firewall (gồm P14, và chiều out của mọi phiên đã được rule in cho qua) | mặc định |

Đã tắt: anti-lockout (sau khi P11 PASS), 2 rule "Default allow LAN" (IPv4/IPv6, `enabled=0`), Source NAT (mode disabled).

## Quyết định / theo dõi

- **P04 chỉ UDP** (đúng data-model; chốt 2026-11-25): systemd-resolved có lúc hạ xuống TCP 53 sau chuỗi UDP thất bại → bị P06
  chặn + log (5 gói ngay sau khi Apply P04). **Theo dõi**: nếu log P06 với `tcp … → 10.10.20.254:53` còn lặp lại khi lab chạy
  bình thường thì thêm TCP vào P04 (và sửa data-model).
- **Nhiễu cần lọc ở rule Wazuh**: NetBIOS UDP 137 (dc01 broadcast, host → dc01) bị chặn + log; ICMP của `Test-NetConnection`.
- **NTP**: ntpd `server 127.127.1.0` + `tos orphan 12`; ~5 phút sau khi fw01 khởi động mới phục vụ giờ hợp lệ (leap=0).
  Giờ gốc của fw01 = host qua resync (research R-22, T108).
