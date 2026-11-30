# Nhật ký quyết định

Mỗi dòng một quyết định đã chốt. Giải thích so với thiết kế: [CHANGES-vs-design.md](CHANGES-vs-design.md).

| Ngày | Quyết định |
|---|---|
| 2026-11-25 | wazuh01: Tailscale 1.104.7 (hold), egress chỉ `tailscaled` theo cgroup (R1 + R3), `ip_forward=0`, netfilter-mode off — snapshot `05-egress-hardened`, xoá `03-tailscale-joined` |
| 2026-11-26 | Phạm vi chế độ nhanh tối giản: 7 kịch bản S1, S2, S4, S5, S6, S7, S8; bỏ S3; chỉ smoke test, log gốc `evidence/raw/`; task không làm ghi DEFERRED |
| 2026-11-26 | WAF = Nginx :80 → Apache 127.0.0.1:8080 + mod_security2 + OWASP CRS 3.3.2 + DVWA (Ubuntu 22.04 không có ModSecurity cho Nginx); CRS mặc định, không tinh chỉnh, không fail-closed |
| 2026-11-26 | Rule web: 100101/100110 SQLi, 100103 XSS, 100120 brute force |
| 2026-11-26 | AD gọn: `corp.internal`, 3 user mẫu + `it_admin`, audit 4625/4720/4728/4732, chỉ agent Wazuh (bỏ Sysmon) |
| 2026-11-26 | S7 chỉ brute force SMB (bỏ Kerberos) → 100301; S8 `net rpc` thêm user vào Domain Admins → 100305, 100304 |
| 2026-11-26 | 100201 (quét cổng) chỉ tính nguồn WAN-sim; S6 dùng 100202–100206 |
| 2026-11-26 | Push webhook là luồng chính, pull Indexer (9200, `wazuh-alerts-*`) để đối soát |
| 2026-11-26 | Một tài khoản dùng chung `soar`, role `soar_read`; không tài khoản Wazuh API `soar_ro`, không RBAC (T081) |
| 2026-11-26 | Header webhook `X-SOC-Signature` (sha256=hex, HMAC-SHA256 raw body), `X-SOC-Timestamp`, `X-SOC-Alert-Id`, `X-SOC-Rule-Id` thay `X-Lab-*`; level ≥ 10; thử lại 3 lần khi lỗi mạng/5xx (code: 2/4/8 s); bên nhận dedupe theo Alert-Id |
| 2026-11-26 | URL webhook = `SOAR_WEBHOOK_URL` trong `.env` (đề xuất `/wazuh`), HTTP qua tailnet; tạm trỏ mock trên wazuh01 — **Thay đổi (2026-11-28)**: HTTPS cổng 443, path `/api/webhook/wazuh` (xem dòng 2026-11-28) |
| 2026-11-26 | T078 `tailscale-policy-apply` DEFERRED: ACL quản lý tay trong admin console; thiết bị SOAR vào tailnet bằng auth key `tag:soar` |
| 2026-11-26 | Wazuh 4.14.11 all-in-one, heap Indexer 1g, mật khẩu trong `.env`, ISM 30 ngày, `apt-mark hold` |
| 2026-11-26 | Sudo trên VM dùng `sudo -S` đọc mật khẩu từ `.env`; wazuh01 chỉ NOPASSWD cho `egress-check.sh` và `harden-egress.sh --status` |
| 2026-11-26 | Snapshot `20-demo-ready` cho cả 5 VM (tắt, không RAM); không có `20-baseline` |
| 2026-11-26 | Host RAM khả dụng 13,7 GB: profile `web` hoặc `ad`, không chạy 5 VM cùng lúc; nhóm SOAR chạy máy riêng |
| 2026-11-27 | wazuh01 NIC NAT `ethernet1.startConnected = TRUE` — ngoại lệ có chủ đích cho chế độ ổn định; ufw/egress không đổi, `egress-check.sh` PASS |
| 2026-11-28 | Webhook SOAR qua HTTPS cổng 443: `SOAR_WEBHOOK_PORT=443` (thay 8443 tạm). Egress [T2] `tailscale0` ra chỉ tcp 443 tới dải tailnet (`100.64.0.0/10`, v6 `fd7a:115c:a1e0::/48`); `harden-egress.sh --apply` (dead-man 240 s, xác nhận bằng SSH mới), `egress-check.sh` PASS; từ wazuh01 `POST https://<IP tailnet SOAR>/api/webhook/wazuh` → HTTP 400 (tới được SOAR, bị từ chối vì body thử `{}`) |
| 2026-11-28 | Path webhook phía SOAR = `/api/webhook/wazuh` (thay đề xuất `/wazuh`); `SOAR_WEBHOOK_URL=https://<IP/FQDN tailnet SOAR>/api/webhook/wazuh` — ~~chưa áp, vẫn mock~~ **đã áp 2026-11-28** (dòng "Webhook thật đã chuyển sang SOAR") |
| 2026-11-28 | TLS webhook: `custom-socwebhook.py` chỉ tin CA riêng `SOAR_WEBHOOK_CA` (→ `/var/ossec/etc/soar-webhook-ca.pem`), kiểm SAN, không tắt verify, lỗi chứng chỉ không thử lại; kiểm thử `tests/host/test_socwebhook_tls.py` — ~~chưa đồng bộ wazuh01~~ **đã cài 2026-11-28** |
| 2026-11-28 | `policy.hujson` khớp bản trên admin console: tests deny cổng cũ `8443` (`tag:soar:8443`, `tag:wazuh:8443`), bỏ deny `tag:soar:443`; `tailscale-policy-render.ps1` nhận cổng 1–65535 (từ chối 22, 8443, 9200, 55000 vì trùng deny trong tests) |
| 2026-11-28 | **Webhook thật đã chuyển sang SOAR**: `SOAR_WEBHOOK_URL=https://<SOAR_TAILNET_IP>/api/webhook/wazuh`, `SOAR_WEBHOOK_MOCK=0`, CA `SOC-AIsoar-Lab-CA` (`configs/wazuh/soar-ca.pem`, SHA-256 `1C:DC:BF:83:…:57:63:DE`) → `/var/ossec/etc/soar-webhook-ca.pem`. curl `--cacert` → 400, verify OK, SAN khớp IP. S1/S2/S5 mỗi cái 1 lần: mọi alert tới SOAR HTTP 200 nhưng **lần đầu luôn 500**, retry 2 s mới 200 (lỗi phía SOAR); hàng đợi integratord dồn (100201 của S5 gửi trễ ~5 phút) |
| 2026-11-28 | Trước khi đẩy repo lên GitHub **bắt buộc chạy gitleaks (T103)** trên cả lịch sử git: IP/tên tailnet thật đã thay bằng `<WAZUH_TAILNET_IP>`, `<SOAR_TAILNET_IP>`, `<WAZUH_TAILNET_FQDN>`, `<TS_TAILNET>` ở bản hiện tại nhưng **vẫn còn trong các commit cũ** |
| 2026-11-28 | `sync-to-wazuh01.ps1` trả NIC NAT wazuh01 về trạng thái trước khi chạy (trước: để ngắt) → không còn nối NAT thủ công |
| 2026-11-27 | Việc còn mở: T006 (kiểm ACL) chưa chạy; T107 gia hạn eval dc01 trước 2027-05-24; T108 (đồng hồ VM) DEFERRED |
| 2026-11-30 | **kali01 dual-homed, `ip_forward=0`**: `ethernet0` VMnet2 (`10.10.10.66`, NM `lab-vmnet2`) + `ethernet2` VMnet4 (`10.10.30.66`, NM `lab-vmnet4`, metric 200; `ethernet1` vẫn là NIC NAT provisioning) ở mọi profile, bỏ việc đổi `ethernet0.vnet` + IP theo profile. **Lý do**: đổi tay hai nơi (IP trong guest + `.vmx`) dễ lệch — 2026-11-29/30 kali mang IP AD trên VMnet2 → lab-netcheck FAIL → kênh SOAR bị ngắt. **Bảo đảm phân vùng giữ bằng** `net.ipv4.ip_forward=0`, `net.ipv6.conf.{all,default}.forwarding=0` (`/etc/sysctl.d/99-soc-no-forward.conf`): kali không định tuyến giữa WAN-sim và Internal (đảo phương án "Kali hai NIC" bị loại ở research R-10). **eth2 chỉ bật ở profile `ad`**: `lab-vmnet4` autoconnect=no (down sau boot); `lab-up.ps1` bước 8 `nmcli connection up` khi `-ProfileName ad`, `down` ở profile khác (idempotent; `/etc/sudoers.d/soc-lab-nmcli` chỉ cho 2 lệnh này). Lý do: khi eth2 luôn bật, gói kali → `10.10.30.0/24` đi thẳng L2, S6 mất 100202 (đo 2026-11-30); sau khi sửa, S6 ở profile `web` lại sinh 100202 (dc01 445/3389/88) + 100203, 24 alert → SOAR HTTP 202 |
| 2026-11-30 | `lab-netcheck`: `vmx-startConnected-false:wazuh01/ethernet1` = TRUE là **ngoại lệ có chủ đích** (PASS có ghi chú); trước đó mục này FAIL nên mỗi lần `lab-up` đều ngắt kênh tailnet (rớt webhook 651/652 ngày 2026-11-30). `lab-up` chờ SSH wazuh01 (≤ 300 s) trước egress-check (trước đó timeout lúc VM đang boot → cũng ngắt kênh) |
| 2026-11-30 | Đổi `DC01_USER_PASSWORD` (alice, bob, carol) sau khi 18 ký tự cuối bị in ra lúc debug `.env`; xác minh trên dc01: mật khẩu mới đăng nhập được, mật khẩu cũ bị từ chối |
