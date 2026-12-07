# High-Level Design (HLD) — soc-infra-lab
2026-12-06 · Phiên bản 1.0 — phụ lục đồ án tốt nghiệp

> **Mục đích tài liệu**: trình bày bức tranh tổng thể của hạ tầng SOC cho người đọc không đi sâu chi tiết
> kỹ thuật (hội đồng chấm, người ngoài nhóm). Tài liệu giữ ở mức cao; cấu hình chi tiết, rule_id, ma trận
> firewall và contract tích hợp thuộc tài liệu Low-Level Design (LLD) và `docs/01-ky-thuat/architecture.md`.
>
> **Nguồn**: tổng hợp từ `docs/01-ky-thuat/architecture.md` (§1, §2, §7). Địa chỉ/tên tailnet thật đã được thay bằng
> placeholder vì repo sẽ công khai.

---

## 1. Mục tiêu & phạm vi

### 1.1 Mục tiêu

Lab mô phỏng một mạng doanh nghiệp thu nhỏ trên VMware Workstation (host Windows, 16 GB RAM / 8 luồng) để
chứng minh chuỗi **"tấn công → phòng thủ → phát hiện → phản ứng"** đầu-cuối, đồng thời cung cấp một môi trường
ổn định cho nhóm SOAR/AI tích hợp. Hệ thống gồm bốn vùng mạng tách biệt qua một firewall OPNsense, một web
server có WAF trong DMZ, một domain controller AD trong Internal, một SIEM Wazuh trong SOC/Mgmt, và một máy
tấn công Kali ở vùng WAN-sim.

Phạm vi thực thi theo **"chế độ nhanh tối giản"**: **7 kịch bản** S1, S2, S4, S5, S6, S7, S8 (**bỏ S3** — xem
§7); mỗi kịch bản smoke test 3/3 có alert tới nhóm SOAR. Nhiều hạng mục nghiệm thu/đo lường chính thức được
đánh dấu DEFERRED (hoãn) — xem §7.

### 1.2 Vai trò trong đồ án nhóm

Đồ án chia thành hai nhóm với hai ranh giới trách nhiệm tách bạch:

| Nhóm | Trách nhiệm | Ranh giới |
|---|---|---|
| **Hạ tầng (repo này)** | 4 vùng mạng + firewall, WAF/web, AD, Wazuh (rule/alert), máy tấn công, kênh tích hợp (Tailscale trên `wazuh01`), tài liệu interface | Chỉ chịu trách nhiệm phía `wazuh01` của kênh và ACL tailnet |
| **SOAR/AI (nhóm khác)** | Nhận alert (webhook/pull), triage, gọi Active Response API, phê duyệt (human-in-the-loop) | Tự dựng máy + endpoint webhook; chạy trên máy riêng, nối qua tailnet |

Tài liệu HLD này chỉ mô tả **phần hạ tầng** (repo này). Phần SOAR/AI do nhóm khác phụ trách và nằm ngoài
phạm vi tài liệu.

---

## 2. Sơ đồ kiến trúc tổng thể

Bốn vùng là các mạng VMware host-only, cô lập hoàn toàn ở tầng L2: host không có IP trên các vùng này nên mọi
lưu lượng giữa các vùng **bắt buộc đi qua `fw01`**. Riêng vùng SOC/Mgmt giữ một host adapter `10.10.40.1` để
quản trị. `wazuh01` có thêm một NIC NAT riêng **chỉ** dành cho Tailscale ra ngoài.

```mermaid
graph TB
    subgraph WAN["WAN-sim — VMnet2 10.10.10.0/24"]
        KALI["kali01 (Kali 2024.4)<br/>attacker — eth0 10.10.10.66<br/>KHÔNG gửi log (miễn trừ)"]
    end
    subgraph DMZ["DMZ — VMnet3 10.10.20.0/24"]
        WEB["web01 (Ubuntu 22.04)<br/>Nginx :80 → Apache mod_security2+CRS+DVWA<br/>Wazuh agent 001 — ens32 10.10.20.10"]
    end
    subgraph INT["Internal — VMnet4 10.10.30.0/24"]
        DC["dc01 (Win Server 2022)<br/>AD DS corp.internal<br/>Wazuh agent 002 — 10.10.30.10"]
        KALI2["kali01 eth2 10.10.30.66<br/>(chỉ profile ad, S7/S8)"]
    end
    subgraph SOC["SOC/Mgmt — VMnet5 10.10.40.0/24"]
        WAZUH["wazuh01 (Ubuntu 22.04)<br/>Wazuh 4.14.11 all-in-one<br/>+ Tailscale tag:wazuh<br/>ens32 10.10.40.10"]
        HOST["host adapter 10.10.40.1<br/>(quản trị)"]
    end
    FW["fw01 — OPNsense 26.7<br/>em0 .10.254 | em1 .20.254 | em2 .30.254 | em3 .40.254"]

    KALI --- FW
    WEB --- FW
    DC --- FW
    KALI2 --- FW
    WAZUH --- FW
    HOST --- FW
    WAZUH -. "NIC NAT VMnet8 192.168.111.10<br/>(chỉ tiến trình tailscaled)" .-> TS(["Tailnet / Internet host"])
```

**Năm máy ảo và vai trò (mức khái niệm)**:

- **fw01** — firewall/router OPNsense nằm giữa cả bốn vùng; mọi lưu lượng liên vùng đều đi qua máy này.
- **web01** — web server trong DMZ, có WAF đứng trước ứng dụng DVWA; là bề mặt công khai mà kẻ tấn công nhắm vào.
- **dc01** — domain controller Active Directory trong vùng Internal, đại diện cho tài sản nội bộ của doanh nghiệp.
- **wazuh01** — SIEM Wazuh trong vùng SOC/Mgmt, nơi thu thập và phát hiện; cũng là máy duy nhất nối ra ngoài host qua Tailscale.
- **kali01** — máy tấn công trong vùng WAN-sim (đóng vai Internet mô phỏng); có thể chuyển sang vùng Internal ở một số kịch bản.

---

## 3. Bảng địa chỉ mạng

Bảng dưới đây được giữ nguyên văn từ `docs/01-ky-thuat/architecture.md` §2 (MAC tĩnh quy ước
`00:50:56:0A:<VM>:<VMnet>`):

| Vùng | VMnet | Subnet | fw01 (gateway) | Máy trong vùng |
|---|---|---|---|---|
| WAN-sim | VMnet2 | 10.10.10.0/24 | `em0` 10.10.10.254 | kali01 `eth0` 10.10.10.66 |
| DMZ | VMnet3 | 10.10.20.0/24 | `em1` 10.10.20.254 | web01 `ens32` 10.10.20.10 |
| Internal | VMnet4 | 10.10.30.0/24 | `em2` 10.10.30.254 | dc01 10.10.30.10; kali01 `eth2` 10.10.30.66 (chỉ profile `ad`) |
| SOC/Mgmt | VMnet5 | 10.10.40.0/24 | `em3` 10.10.40.254 | wazuh01 `ens32` 10.10.40.10; host 10.10.40.1 |
| NAT egress | VMnet8 | 192.168.111.0/24 | — (NAT của VMware) | wazuh01 `ens33` 192.168.111.10 (chỉ Tailscale) |

---

## 4. Vai trò từng thành phần

> Phần này tóm tắt vai trò ở mức khái niệm; chi tiết cấu hình (phiên bản, rule, port, cấp phát vCPU/RAM…)
> thuộc tài liệu LLD và `docs/01-ky-thuat/architecture.md`.

**fw01** — Firewall và router OPNsense 26.7 phục vụ cả bốn vùng mạng qua bốn NIC (`em0`–`em3`). Vì các vùng
đều cô lập ở tầng L2, fw01 là điểm trung tâm cưỡng chế chính sách phân vùng: mọi lưu lượng giữa các vùng phải
đi qua nó. fw01 cũng gửi nhật ký lọc gói (`filterlog`) qua syslog về `wazuh01` làm nguồn dữ liệu cho SIEM.

**web01** — Máy chủ web trong DMZ (Ubuntu 22.04). Nginx đứng ở cổng vào, chuyển tiếp tới Apache có bật
`mod_security2` + OWASP CRS (WAF) đặt trước ứng dụng DVWA. Đây là bề mặt công khai duy nhất mà vùng WAN-sim
chạm được. web01 là Wazuh agent (id 001), cung cấp log truy cập và log của WAF về SIEM.

**dc01** — Domain controller Active Directory (Windows Server 2022) cho miền `corp.internal` trong vùng
Internal, đại diện cho tài sản nội bộ của doanh nghiệp (người dùng, nhóm đặc quyền). dc01 là Wazuh agent (id
002), gửi các sự kiện bảo mật của Windows về SIEM để phát hiện các hành vi bất thường trên AD.

**wazuh01** — SIEM Wazuh 4.14.11 (all-in-one) trong vùng SOC/Mgmt, là trung tâm thu thập log, tương quan sự
kiện và sinh cảnh báo. Đây cũng là **máy duy nhất được phép nối ra ngoài host**, thông qua một NIC NAT riêng
chỉ dành cho tiến trình Tailscale — là điểm kết nối tới nhóm SOAR/AI.

**kali01** — Máy tấn công (Kali Linux) ở vùng WAN-sim, đóng vai "Internet" mô phỏng. Máy có hai NIC: một ở
WAN-sim, một ở Internal chỉ bật trong profile `ad` (các kịch bản nhắm vào AD), và không định tuyến giữa hai
vùng. kali01 **được miễn trừ** gửi log về Wazuh; bằng chứng phía tấn công được lưu thủ công.

---

## 5. Luồng dữ liệu bậc cao

Chuỗi "tấn công → phòng thủ → phát hiện → phản ứng" của lab, mô tả ở **mức khái niệm** (các ngưỡng, rule_id và
cơ chế chi tiết thuộc tài liệu LLD):

1. **Tấn công** — `kali01` khởi phát hành vi tấn công từ vùng WAN-sim (hoặc từ Internal trong các kịch bản
   nhắm vào AD) nhắm vào web01/dc01.
2. **Phòng thủ / bị chặn** — Firewall `fw01` cưỡng chế phân vùng giữa các vùng, còn WAF trên `web01` kiểm soát
   các request độc hại ở tầng ứng dụng. Nhiều hành vi bị chặn ngay tại lớp phòng thủ này.
3. **Phát hiện tại SIEM** — Các nguồn dữ liệu hội tụ về `wazuh01`: `fw01` gửi nhật ký lọc gói qua syslog;
   `web01` (agent 001) và `dc01` (agent 002) gửi log ứng dụng/hệ thống qua Wazuh agent. Wazuh tương quan và
   sinh cảnh báo cho từng kịch bản.
4. **Chuyển tới SOAR (nếu đủ điều kiện)** — Khi cảnh báo đạt điều kiện ngưỡng đã định, hệ thống chuyển cảnh báo
   sang nhóm SOAR/AI qua kênh tích hợp Tailscale (cơ chế push webhook là luồng chính, kèm pull để đối soát).
   Điều kiện ngưỡng cụ thể thuộc tài liệu LLD.
5. **Phản ứng** — Nhóm SOAR/AI (ngoài phạm vi repo này) nhận cảnh báo, triage, và — sau khi phê duyệt
   (human-in-the-loop) — có thể gọi Active Response API của hạ tầng để chặn IP. Hạ tầng chỉ cung cấp API;
   quyết định và luồng phê duyệt nằm ở phía SOAR.

---

## 6. Run profile (web / ad / integration)

Do host chỉ có khoảng 13,7 GB RAM khả dụng nên **không chạy đồng thời cả 5 VM**. Lab được tổ chức thành ba
run profile, mỗi profile chỉ bật tập VM cần thiết:

- **`web`** = fw01 + wazuh01 + web01 + kali01 — dùng cho các kịch bản S1–S6.
- **`ad`** = fw01 + wazuh01 + dc01 + kali01 — dùng cho các kịch bản S7/S8.
- **`integration`** = như profile `web` nhưng có thêm thiết bị của nhóm SOAR/AI tham gia.

`fw01` và `wazuh01` có mặt ở **mọi profile** (vì luôn cần firewall và SIEM).

---

## 7. Ranh giới & giả định đã cắt khỏi phạm vi

Để ưu tiên một hệ thống chạy được trong thời hạn đồ án, lab chuyển sang "chế độ nhanh tối giản" và chủ động cắt
giảm một số hạng mục. Tóm tắt các ranh giới chính (chi tiết và lý do từng mục nằm trong tài liệu nguồn):

- **Kịch bản**: bỏ kịch bản S3 (command injection); danh mục còn 7 kịch bản. Hệ quả: WAF không có rule phát
  hiện riêng cho command injection / path traversal.
- **WAF**: dùng OWASP CRS ở cấu hình mặc định, không tinh chỉnh, không chuyển chế độ detect-only và không thiết
  kế/kiểm thử cơ chế fail-closed riêng.
- **Active Directory**: cấu hình gọn (một miền, vài user mẫu, chỉ bật một tập sự kiện audit cần cho kịch bản);
  không dùng Sysmon và không cảnh báo khoá tài khoản.
- **Kênh tích hợp (interface)**: dùng một tài khoản chung cho pull chỉ-đọc qua Indexer; không cấp tài khoản
  Wazuh API cho pull và không triển khai RBAC cho pull.
- **Bằng chứng/nghiệm thu**: chỉ chạy smoke test 3/3 với log gốc lưu lại; nhiều tiêu chí đo lường định lượng và
  kiểm thử ACL tự động / phát hiện drift được hoãn (DEFERRED).
- **Đồng bộ thời gian**: chưa có giải pháp NTP/chrony đồng bộ hoàn chỉnh cho mọi VM; sự cố lệch giờ của fw01
  sau khi host ngủ được xử lý thủ công theo runbook.

> Danh sách hạng mục DEFERRED đầy đủ và lý do chi tiết nằm trong `specs/001-soc-infra-lab/spec.md`,
> `.../tasks.md` và `docs/01-ky-thuat/CHANGES-vs-design.md`.
