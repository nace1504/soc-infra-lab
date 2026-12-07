# Snapshot notes: wazuh01

## 00-os-installed — 2026-11-24 09:14–09:22 UTC (T003)

Chụp lúc VM đang chạy (kèm RAM), bằng `vmrun -T ws snapshot <vmx> 00-os-installed`.

| Mục | Trạng thái |
|---|---|
| OS | Ubuntu Server 22.04 LTS, hostname `wazuh01`, TZ `Etc/UTC` |
| Phần cứng | 2 vCPU, 4096 MB, 60 GB; NIC e1000 |
| `.vmx` | `ethernet0` → VMnet5 (custom); `ethernet1` → NAT (VMnet8), `startConnected = "FALSE"`; `rtc.diffFromUTC = "0"` (docs/01-ky-thuat/vm-build-notes.md §1) |
| Tài khoản | `nguyen` (sudo cần mật khẩu), đăng nhập SSH bằng khoá `soc-lab_ed25519` |
| NIC | `ens32` = NIC1 VMnet5 `10.10.40.10/24`; `ens33` = NIC2 NAT `192.168.111.10/24` tĩnh, `dhcp4: false` |
| Netplan | chỉ `/etc/netplan/50-lab.yaml` (render từ `configs/wazuh01-os/netplan/50-lab.yaml.tmpl`, `--check` PASS); `50-cloud-init.yaml` cũ ở `/var/backups/soc-lab/netplan/`; cloud-init tắt cấu hình mạng (`99-soc-lab-disable-network-config.cfg`) |
| Route | NIC1: 3 route lab `10.10.{10,20,30}.0/24 via 10.10.40.254`, không default. NIC2 kết nối → đúng 1 `default via 192.168.111.2 dev ens33`; ngắt → không default |
| `/opt/soc-lab` | cài bằng `bootstrap-opt.sh`, `root:root`, không file nào ghi được bởi nhóm/người khác; `.env.wazuh01` 600 |
| sudoers | `/etc/sudoers.d/soc-lab` (440): NOPASSWD cho `nguyen` chỉ với `egress-check.sh` (chưa có — T014) và `render-netplan.sh --check|--apply` |
| Đồng hồ | khớp UTC host (lệch 0 s); chưa có NTP (`fw01` chưa dựng) |
| Trạng thái lúc chụp | NIC2 **ngắt**; chưa có ufw/Tailscale/Wazuh; chưa có egress hardening |
| Bằng chứng | `evidence/T003/20261124-0907/` (`ip-route-nic2-toggle.txt`, `netplan-check.txt`, `no-dhcp-ens33.txt`, `opt-perms.txt`, `after-rtc-reboot.txt`) |

Lưu ý khi khôi phục: snapshot này **chưa có biện pháp bù egress** — không chạy `lab-up.ps1` (không kết nối
`ethernet1`) từ snapshot này cho tới khi qua Phase 1 (snapshot `05-egress-hardened`, T018).

## 05-egress-hardened — 2026-11-25 19:27:30 UTC (T018)

Chụp lúc VM **tắt** (`vmrun stop soft` → snapshot), `wazuh01-Snapshot3.vmsn` 29 KB, không `.vmem`. Sau đó **xoá
`03-tailscale-joined`** (19:27:31–:34Z, chỉ chạy sau khi `listSnapshots` đã có 05). Còn lại: `00-os-installed` (có RAM,
`wazuh01-Snapshot1.vmem` 4 GB, từ T003) và `05-egress-hardened`. Rollback trạng thái giữa T005 và T013 không còn.

| Mục | Trạng thái |
|---|---|
| Egress (T013–T016) | `harden-egress.sh --apply` (Q4-A, không [M1]); `user.rules` = allow-list NIC mgmt (9 in / 2 out); `10-soc-nopass.conf` (SSH chỉ khoá); `/opt/soc-lab` root:root, `.env.wazuh01` 600 |
| **Kết quả T015** (nghiệm thu T018) | `egress-check --require-online 120` **PASS 21/21**, C17 online sau 25 s — `evidence/P1-egress-check/20261125-1902/pass.txt` |
| Kiểm âm T016 | (a) C01 (b) C11 (c) C12 (d) C09 FAIL đúng mục, khôi phục PASS — `negative.txt` |
| Cửa sổ T014 | mở: apt 5 Get/Hit; đóng: 0 Get/Hit, 10 lỗi tải — `apt-window.txt` |
| NIC NAT | **ngắt** (`ethernet1.startConnected = FALSE`); `lab-up.ps1` nối khi chạy profile |
| Wazuh | **chưa cài** (T031–T033 chạy từ snapshot này) |
| Tailscale | 1.104.7 hold, `tag:wazuh`, netfilter off, logtail tắt; khi NIC ngắt sau boot: NoState hoặc Running/offline (C16 chấp nhận cả hai) |

> **Thay đổi (2026-11-27)**: trạng thái hiện hành khác snapshot này — `ethernet1.startConnected = "TRUE"` (NIC NAT tự nối khi bật, xem mục *Ngoại lệ có chủ đích* cuối file). Revert về snapshot sẽ quay lại `FALSE`.

**Phát hiện khi tắt**: `vmrun stop soft` → VMware Tools báo "Initiating halt" (19:07:23Z) nhưng guest **không tự cắt
nguồn** suốt 20 phút (sshd đã dừng); vmrun tự chuyển **hard powerOff** lúc 19:27:29Z (`vmware.log`:
`VMAutomation_InitiatePowerOff. Trying hard powerOff`). Snapshot chụp ngay sau đó. Từ nay tắt wazuh01 bằng
`ssh … sudo systemctl poweroff` (hoặc chờ ≤ 2 phút rồi `vmrun stop hard`), không chờ `stop soft`. Kiểm ở lần boot tới:
`journalctl -b -1 -n 30` (dừng ở đâu) và fsck sạch.

## Nhật ký cửa sổ provisioning (NIC NAT `ethernet1`)

Ghi tự động bởi `scripts/host/wazuh01-tailscale-window.ps1` (Add-SnapshotNote) — giờ UTC, chính xác tới giây
trong `evidence/T005/20261124-1008/window.txt`.

- 2026-11-24 10:08 UTC — MỞ cửa sổ provisioning (ethernet1 kết nối) — T005 cài/join Tailscale
- 2026-11-24 10:09 UTC — ĐÓNG cửa sổ provisioning (ethernet1 ngắt; carrier=0 qua SSH) — T005 join exit=0

- 2026-11-25 ≤18:56:34 UTC — NỐI ethernet1 (chủ dự án, `vmrun connectNamedDevice`) — T015/T014, **bộ lọc egress đã áp** (T013/T014)
- 2026-11-25 ≤19:02:17 UTC — NGẮT ethernet1 (`vmrun disconnectNamedDevice`; carrier=0 lúc 19:02:17Z) — trước kiểm âm T016

| Cửa sổ | Mở (UTC) | Đóng (UTC) | Thời lượng | Việc | Egress filter | Kiểm đóng |
|---|---|---|---|---|---|---|
| W1 | 2026-11-24 10:08:47 | 2026-11-24 10:09:42 | **55 s** | T005: thêm repo apt Tailscale, cài 1.104.7 (hold), `tailscale up` tag:wazuh | **không có** (ufw/`harden-egress.sh` chưa có — T014); DNS tạm qua gateway VMnet8, tự revert | carrier `ens33`=0 qua SSH trên NIC1; không default route |
| W2a | 2026-11-25 ~18:57 | ~18:58 | ~1 phút | T014 nghiệm thu lần 1 (tiêu chí apt sai → chạy lại); giờ chính xác trong `/var/log/soc-lab/egress-window.log` trên wazuh01 | **có** (`harden-egress.sh` + ufw, T013/T014) | egress-check sau đóng PASS (`evidence/P1-egress-check/20261125-1902/online.log`) |
| W2 | 2026-11-25 19:00:42 | 2026-11-25 19:00:47 | **5 s** | T014 nghiệm thu: `apt-get update` (5 Get/Hit) | **có** | apt sau đóng: 0 Get/Hit, 10 lỗi tải; egress-check PASS (`apt-window.txt`) |
| W3 | 2026-11-25 19:02:23 | 2026-11-25 19:02:24 | 1 s | T016 (d) kiểm âm — **NIC NAT đang ngắt** (không có đường ra) | **có** | egress-check PASS sau `--close` (`negative.txt`) |

## 03-tailscale-joined — 2026-11-24 10:13–10:14 UTC (T005)

Chụp lúc VM **tắt** (`vmrun stop soft` → `snapshot` → `start`), không kèm RAM; `ethernet1.startConnected = "FALSE"`.

| Mục | Trạng thái (thay đổi so với `00-os-installed`) |
|---|---|
| Tailscale | 1.104.7 từ `pkgs.tailscale.com` (jammy), `apt-mark hold`; `tailscaled` enabled |
| Tailnet | `<WAZUH_TAILNET_FQDN>`, `tag:wazuh`, key expiry disabled (thiết bị tag); prefs: `AdvertiseRoutes: null`, `RouteAll: false`, `RunSSH: false`, `ExitNodeID: ""`, `CorpDNS: true`, `OperatorUser: null` |
| Kernel | `net.ipv4.ip_forward = 0`, `net.ipv6.conf.all.forwarding = 0` |
| Auth key | single-use `kaQ1RNnmCD11CNTRL` đã tiêu thụ lúc join (API: `invalid: true`, `revoked: 2026-11-24T10:09:28Z`); không còn trong history/ps/env/`/etc`/journal/`/var/log` |
| `/opt/soc-lab` | cài lại bằng `bootstrap-opt.sh` (thêm `scripts/wazuh01/tailscale-join.sh`), `root:root` |
| Trạng thái lúc chụp | NIC2 **ngắt** → `tailscaled` offline (không có đường ra); **chưa có ufw / egress hardening** |
| Bằng chứng | `evidence/T005/20261124-1008/` (`window.txt`, `t005-verify.txt`, `machines-wazuh01.png`) |

**Cảnh báo khi khôi phục**: `tailscaled` sẽ tự kết nối lại ngay khi `ethernet1` được kết nối, mà máy chưa có
egress filter → **không** kết nối `ethernet1` từ snapshot này ngoài một cửa sổ provisioning có ghi log, cho tới
`05-egress-hardened` (T018). Giữ ít snapshot: sau khi có `05-egress-hardened` và kiểm xong thì xoá
`03-tailscale-joined` (giữ `00-os-installed` làm gốc).
- 2026-11-24 10:46 UTC — T008: NIC NAT kết nối SAU khi áp bộ lọc egress (không phải cửa sổ provisioning)
- 2026-11-24 10:48 UTC — T008: NIC NAT ngắt sau test (carrier=0 qua SSH)
- 2026-11-24 11:02 UTC — T008 recheck: NIC NAT kết nối SAU khi áp bộ lọc egress (không phải cửa sổ provisioning)
- 2026-11-24 11:02 UTC — T008: NIC NAT ngắt sau test (carrier=0 qua SSH)
- 2026-11-24 11:11 UTC — T010: NIC NAT cắm/ngắt 3 vòng (bộ lọc egress đã áp)
- 2026-11-24 11:14 UTC — T010: bật VM với ethernet1.startConnected=TRUE (NIC NAT cắm lúc boot, bộ lọc đã áp) — quan sát Q1/Q2
- 2026-11-24 11:20 UTC — T010: kết thúc — NIC NAT ngắt, ethernet1.startConnected=FALSE
- 2026-11-24 11:43 UTC — T009: NIC NAT cắm (bộ lọc egress đã áp) — đo SP2
- 2026-11-24 11:52 UTC — T009: NIC NAT ngắt sau đo (carrier ens33=0 (SSH nguyen@10.10.40.10))
- 2026-11-25 19:47 UTC — t031-t033-run.sh: NỐI ethernet1 (bộ lọc egress đã áp)
- 2026-11-25 19:47 UTC — t031-t033-run.sh: NGẮT ethernet1 (carrier=0)
- 2026-11-25 19:48 UTC — t031-t033-run.sh: NỐI ethernet1 (bộ lọc egress đã áp)
- 2026-11-25 19:49 UTC — t031-t033-run.sh: NGẮT ethernet1 (carrier=0)
- 2026-11-25 19:50 UTC — t031-t033-run.sh: NỐI ethernet1 (bộ lọc egress đã áp)
- 2026-11-25 19:50 UTC — t031-t033-run.sh: NGẮT ethernet1 (carrier=0)
- 2026-11-25 19:51 UTC — t031-t033-run.sh: NỐI ethernet1 (bộ lọc egress đã áp)
- 2026-11-25 20:04 UTC — t031-t033-run.sh: NGẮT ethernet1 (carrier=0)

## 20-demo-ready — 2026-11-26 00:58 UTC — sẵn sàng demo (sau chế độ nhanh qua đêm)

Chụp lúc VM **tắt**, không kèm RAM. Tắt sạch bằng `ssh … systemd-run --no-block systemctl poweroff` (không dùng
`vmrun stop soft` vì VM này halt-không-cắt-nguồn — xem mục `05-egress-hardened`). **NIC NAT `ethernet1` đã NGẮT**
(`disconnectNamedDevice`) trước khi tắt.

| Mục | Trạng thái |
|---|---|
| Wazuh | 4.14.11 all-in-one đã cài + cấu hình (T031–T034); chứng chỉ SAN gồm IP mgmt + IP/FQDN tailnet; heap 1g; `apt-mark hold`, repo Wazuh tắt |
| Rule/decoder | S1 (100101/100110), S2 (100103), S4 (100120), S5 (100201 chỉ nguồn WAN), S6 (100202–100206), S7 (100301), S8 (100304/100305) |
| Tích hợp SOAR | `custom-socwebhook` (HMAC-SHA256 + retry); **đang trỏ mock** `soc-webhook-mock` 127.0.0.1:8443 (`SOAR_WEBHOOK_MOCK=1`); user Indexer `soar` (đọc 200, ghi 403); ISM `soc-lab-alerts-30d`; syslog fw01 TCP 514 |
| Tailscale | 1.104.7 hold, tag:wazuh; offline khi NIC NAT ngắt |

Lưu ý khi revert: webhook vẫn trỏ mock — đặt `SOAR_WEBHOOK_URL` thật + `SOAR_WEBHOOK_MOCK=0` rồi chạy lại
`t034-run.sh`, và nối lại `ethernet1` nếu cần tailnet (xem `docs/01-ky-thuat/runbooks/morning.md`).

## Ngoại lệ có chủ đích — NIC NAT tự nối khi bật (chế độ ổn định, 2026-11-27)

**Trước đây** mặc định `ethernet1.startConnected = "FALSE"` (NIC NAT ngắt, chỉ nối trong cửa sổ có ghi log hoặc do
`lab-up.ps1`). **Từ 2026-11-27 14:30 UTC** đổi thành `ethernet1.startConnected = "TRUE"` — đây là **ngoại lệ có chủ
đích cho chế độ ổn định**: nhóm SOAR cần wazuh01 online liên tục trên tailnet (webhook/pull API) mà không phải
`connectNamedDevice` tay sau mỗi lần bật. Chỉ áp cho wazuh01; các VM khác giữ mặc định ngắt.

Điều kiện chấp nhận: bộ lọc egress (T013–T016) **không đổi** — ufw/`user.rules`/chain tailscaled giữ nguyên, chỉ
`tailscaled` (R1/R3) ra được qua `ens33`, cửa sổ provisioning đóng.

- 2026-11-27 14:30 UTC — tắt mềm (`ssh … sudo systemd-run --no-block systemctl poweroff`, tắt ~10 s), sửa `.vmx`, `vmrun start`
- Sau boot (~45 s tới SSH): `ens33` carrier=1, `192.168.111.10/24`, đúng 1 `default via 192.168.111.2 dev ens33`
- `tailscale status`: wazuh01 `<WAZUH_TAILNET_IP>` + `soar-virtual-machine` `<SOAR_TAILNET_IP>`; `tailscale ping <SOAR_TAILNET_IP>`:
  3/3 pong qua DERP(hkg) 93–390 ms (chưa có kết nối trực tiếp — bình thường dưới bộ lọc egress)
- `harden-egress.sh --status`: ufw active, `ufw-soc-tailscaled-out` 4 luật, `ufw-soc-egress-window` 0 luật, cửa sổ đóng
- `egress-check.sh`: **PASS** (C01–C21; C16 `BackendState=Running Online=True`)

Quay về mặc định cũ: tắt VM, đặt lại `ethernet1.startConnected = "FALSE"` (hoặc `vmrun disconnectNamedDevice … ethernet1`
khi đang chạy). Snapshot `20-demo-ready` vẫn chụp với NIC NAT ngắt — revert về nó **không** mang theo ngoại lệ này.

## 30-soar-connected — 2026-11-27 19:16 UTC — webhook HTTPS thật tới SOAR

Chụp lúc **cả lab tắt**, không kèm RAM (`.vmsn` ~29 KB, không `.vmem` mới). Tắt mềm theo thứ tự kali01 → web01 →
wazuh01 → fw01 (dc01 đã tắt sẵn), không hard stop. Không xoá snapshot nào.

Tắt bằng `ssh … sudo -S systemd-run --no-block systemctl poweroff` (tắt sau 12 s).

| Mục | Trạng thái |
|---|---|
| Webhook | **HTTPS thật tới SOAR**: `SOAR_WEBHOOK_URL=https://<SOAR_TAILNET_IP>/api/webhook/wazuh`, `SOAR_WEBHOOK_MOCK=0`; `custom-socwebhook.py` kiểm chứng chỉ chỉ bằng CA riêng, kiểm SAN, không tắt verify (bản ghi ms mỗi lần gửi **chưa** cài) |
| CA nhóm SOAR | `SOC-AIsoar-Lab-CA` (SHA-256 `1C:DC:BF:83:…:57:63:DE`, hạn 2036-11-24) đã cài `/var/ossec/etc/soar-webhook-ca.pem` (640 root:wazuh); nguồn `configs/wazuh/soar-ca.pem` |
| Kiểm | `curl --cacert … -X POST -d '{}'` → **400**, `SSL certificate verify ok`, SAN khớp IP; S1/S2/S5 → mọi alert tới SOAR **200** |
| Egress | ufw [T2] `tailscale0` ra chỉ tcp **443** tới `100.64.0.0/10` / `fd7a:115c:a1e0::/48` (`SOAR_WEBHOOK_PORT=443`); `egress-check.sh` PASS |
| NIC NAT | `ethernet1.startConnected = "TRUE"` — **tự nối khi bật** (ngoại lệ chế độ ổn định); revert snapshot này mang theo cấu hình đó |
| Mock | service `soc-webhook-mock` 127.0.0.1:8443 vẫn bật nhưng không còn được dùng |

**Chưa sửa (phía SOAR)**: lần gửi đầu của mọi alert bị SOAR trả **HTTP 500**, retry sau 2 s → 200 (128/128 alert,
2026-11-27 17:45–17:52Z) → hàng đợi integratord dồn (S1 89 alert: trễ tới 288 s). Bằng chứng gửi nhóm SOAR:
`evidence/raw/soar-500-first-attempt.txt`; đo lại sau khi sửa bằng `tests/host/soar-latency.sh`.

Lưu ý khi revert: tailnet online ngay sau boot (NIC tự nối) → webhook gửi thật tới SOAR ngay khi có alert level ≥ 10.
