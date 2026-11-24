---
description: "Danh sách task — Hạ tầng SOC mô phỏng doanh nghiệp trên VMware (constitution v4.1.0)"
---

# Tasks: Hạ tầng SOC mô phỏng doanh nghiệp trên VMware

**Input**: `specs/001-soc-infra-lab/` — plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md
**Constitution**: v4.1.0. Thiết kế kênh tích hợp (Tailscale trong `wazuh01`, NIC NAT kết nối mọi profile)
đã **đóng băng**: không sửa constitution/spec/plan, trừ khi một spike ở Phase 0 thất bại — khi đó chỉ sửa
đúng mục được nêu trong "Nếu FAIL" của spike đó, qua `/speckit-constitution` nếu đụng nguyên tắc.

**Kiểm chứng**: constitution IV bắt buộc bằng chứng cho mỗi yêu cầu, nên mọi task có dòng **Nghiệm thu**
(bằng chứng cụ thể, lưu dưới `evidence/<id>/<YYYYMMDD-HHMM>/` hoặc `docs/spikes/`) và **Profile** (VM cần bật,
tổng RAM ≤ 12288 MB — data-model §3).

## Format: `[ID] [P?] [Story] Mô tả — Profile — Nghiệm thu`

- **[P]**: làm song song được (file khác nhau, không phụ thuộc task chưa xong)
- **[USn]**: user story trong spec.md
- Mã spike **SP1–SP5** = S1–S5 trong yêu cầu (đổi tên để không trùng mã kịch bản tấn công S1–S8)
- Tất cả script PowerShell lưu **UTF-8 có BOM** (PowerShell 5.1); script bash LF, `set -euo pipefail`
- Bí mật chỉ nằm trong `.env` (gitignored) — mọi task dùng `${BIẾN}` từ `.env.example`

## Ký hiệu profile

| Ký hiệu | VM bật | RAM |
|---|---|---|
| `host` | không VM nào | 0 |
| `w` | wazuh01 | 4 GB |
| `fw+w` | fw01, wazuh01 | 6 GB |
| `web` | fw01, wazuh01, web01, kali01@WAN | 10 GB |
| `ad` | fw01, wazuh01, dc01, kali01@Internal | 11 GB |
| `integration` | fw01, wazuh01, web01, kali01@WAN + thiết bị `tag:soar` ngoài lab | 10 GB |
| `prov:<vm>` | VM đang provisioning (+ wazuh01/fw01 nếu cần) | ≤ 10 GB |

---

## Phase 0: Spike (làm TRƯỚC mọi thứ khác)

**Mục đích**: xác minh 5 giả định mà thiết kế kênh tích hợp phụ thuộc (SP1–SP5) và một phương án dự phòng cho FR-018 (SP6). Mỗi spike có tiêu chí đạt/không đạt,
phương án dự phòng, và file kết luận `docs/spikes/SPx-*.md` (tiếng Việt: môi trường, lệnh đã chạy, kết quả,
kết luận PASS/FAIL, việc phải sửa).

**Thứ tự thực hiện** (cập nhật 2026-11-24): SP3 → chuẩn bị (T002–T003) → SP4 (T004–T005) → SP1 (T007–T008) → SP4 (T006) → SP2 → SP5 → SP6 (SP6 cần `fw01` đã cài OS — làm T022 sớm). T006 dời ra sau T008: T006 cần `wazuh01` online 15–30 phút; sau T008 thì lúc đó đã có bộ lọc egress (trước T008 là cửa sổ không lọc kéo dài). Lý do: SP1/SP2 cần `tailscale up`
bằng auth key có tag từ SP4; SP1, SP2, SP5 cần VM `wazuh01` có hai NIC.

### SP3 — VMware chỉ có một mạng NAT

- [X] T001 SP3: Trên host, ghi phiên bản VMware Workstation và thử bật NAT cho một VMnet thứ hai (VMnet6) trong Virtual Network Editor; ghi kết quả + ảnh vào `docs/spikes/SP3-vmware-nat.md` — Profile: `host` — **Đạt** (giả định đúng): chỉ VMnet8 được NAT → giữ thiết kế R-19 (VMnet8 dùng chung có kiểm soát). **Không đạt** (cho phép nhiều NAT): tạo VMnet NAT riêng cho `wazuh01`, sửa research R-19, data-model §1 (`NAT egress`), hàm `Get-VmxNics` trong `scripts/host/LabCommon.psm1` (nhận diện NAT theo VMnet mới) — Nghiệm thu: `docs/spikes/SP3-vmware-nat.md` + ảnh Virtual Network Editor

### Chuẩn bị cho SP1/SP2/SP4/SP5

- [X] T002 Tạo VMnet2 (WAN-sim), VMnet3 (DMZ), VMnet4 (Internal), VMnet5 (SOC/Mgmt) theo data-model §1: subnet `10.10.10.0/24`, `10.10.20.0/24`, `10.10.30.0/24`, `10.10.40.0/24`; DHCP tắt cả 4; chỉ VMnet5 có host adapter `10.10.40.1`; ghi cấu hình vào `docs/network/vmnet-config.md` (kèm export của Virtual Network Editor nếu có) — Profile: `host` — Nghiệm thu: `ipconfig` trên host chỉ có adapter VMnet5 = `10.10.40.1` (ảnh/log trong `docs/network/vmnet-config.md`)
- [X] T003 Tạo VM `wazuh01` (Ubuntu Server 22.04 LTS, 2 vCPU, 4096 MB, 60 GB, `ethernet0` → VMnet5 tĩnh `10.10.40.10/24` **không gateway** (lúc cài chỉ đặt địa chỉ); netplan: NIC1 không default route, chỉ route tĩnh `10.10.10.0/24`, `10.10.20.0/24`, `10.10.30.0/24` qua `10.10.40.254`; NIC2 (NAT) giữ **default route duy nhất** qua `${NAT_VMNET_GW}`, `ethernet1` → VMnet8 NAT, **IP tĩnh** `${WAZUH_NAT_IP}` nằm ngoài dải DHCP của VMnet8 (đọc dải `range` trong `vmnetdhcp.conf` của host), `dhcp4: false`, gw `${NAT_VMNET_GW}`), cài OpenSSH, tạo user quản trị với khoá SSH từ host; ghi subnet/IP/gateway của VMnet8 vào `.env` (`NAT_VMNET_CIDR`, `NAT_VMNET_GW`, `WAZUH_NAT_IP` — giá trị đọc được ở SP3: `192.168.111.0/24`, `192.168.111.2`, đề xuất `192.168.111.10/24`) và thêm 3 biến này vào `.env.example`; netplan của `${WAZUH_NAT_IFACE}` **sinh từ template** `configs/wazuh01-os/netplan/50-lab.yaml.tmpl` (biến `${WAZUH_NAT_IP}`, `${NAT_VMNET_GW}`, `dhcp4: false`) bằng `scripts/wazuh01/render-netplan.sh` (đọc `/opt/soc-lab/.env.wazuh01`); tên NIC lấy từ `.env` (`WAZUH_MGMT_IFACE`, `WAZUH_NAT_IFACE`); cây `/opt/soc-lab` (root:root) và `/etc/sudoers.d/soc-lab` (NOPASSWD chỉ cho `egress-check.sh` và `render-netplan.sh --check|--apply`, dùng cho `lab-up.ps1` ở chế độ BatchMode) cài một lần bằng `scripts/wazuh01/bootstrap-opt.sh`; file đã render không commit; snapshot `00-os-installed`; ghi `docs/snapshots/wazuh01.md` và template netplan vào `configs/wazuh01-os/netplan/50-lab.yaml.tmpl` — Profile: `w` — Nghiệm thu: `ssh ${WAZUH_SSH_TARGET} ip -br addr` hiện `${WAZUH_MGMT_IFACE} 10.10.40.10/24` và `${WAZUH_NAT_IFACE}` = `${WAZUH_NAT_IP}`; `networkctl status ${WAZUH_NAT_IFACE}` không có DHCP client; `ip route` khi NIC2 kết nối có **đúng một** dòng `default` (`via ${NAT_VMNET_GW} dev ${WAZUH_NAT_IFACE}`) và 3 route lab qua `10.10.40.254 dev ${WAZUH_MGMT_IFACE}`; sau `vmrun disconnectNamedDevice … ethernet1` thì `ip route` **không có** `default` (3 route lab vẫn còn); kết nối lại → default route quay lại; khoá SSH đưa lên bằng lệnh có `tr -d '\r'` (tránh CRLF); `/etc/netplan/50-lab.yaml` trên VM khớp bản render từ template với `.env` hiện tại; snapshot note tồn tại

### SP4 — Tailnet, tag, auth key, ACL deny-all

- [X] T004 SP4: Tạo tailnet riêng cho đồ án; đặt policy ban đầu từ `configs/tailscale/policy.hujson` (viết file này theo contracts/integration-channel.md: `tagOwners` cho `tag:wazuh`, `tag:soar`; 2 rule accept; `ssh: []`; khối `tests`); tạo API access token và hai auth key có tag (một lần, pre-approved, hết hạn ≤ 7 ngày) cho `tag:wazuh` và `tag:soar`; lưu vào `.env` (`TS_TAILNET`, `TS_API_TOKEN`, `TS_WAZUH_AUTHKEY`, `TS_SOAR_AUTHKEY`) — KHÔNG commit; ghi mọi thiết lập tailnet làm trên GUI vào `configs/tailscale/tailnet-settings.md` (MagicDNS bật/tắt, hạn khoá thiết bị — key expiry, duyệt thiết bị mới — device approval, thời hạn auth key, mọi thiết lập khác đã đổi so với mặc định), kèm một khối JSON máy đọc được cho các giá trị đọc được qua API; không chứa bí mật — Profile: `host` — Nghiệm thu: policy lưu thành công (server chạy `tests` PASS), ảnh trang Access controls; `configs/tailscale/tailnet-settings.md` có đủ 4 mục; `git status` không thấy `.env` — **Xong 2026-11-24** (`docs/spikes/SP4-tailnet.md`, `configs/tailscale/tailnet-settings.md`, `evidence/T004/20261124-0943/`). Tồn đọng: auth key `tag:soar` chưa tạo (đợi nhóm SOAR); `SOAR_WEBHOOK_PORT=8443` tạm, chờ nhóm SOAR xác nhận; auth key `tag:wazuh` hạn 90 ngày (lệch ≤ 7 ngày); rủi ro R-T004-1 (API token lộ → revoke + tạo lại trước khi chia sẻ repo/nộp báo cáo), R-T004-2 (auth key `tag:wazuh` lộ → khuyến nghị tạo lại key 7 ngày ngay trước T005)
- [X] T005 SP4: Trên `wazuh01` mở cửa sổ provisioning (`apt` qua VMnet8, chưa có ufw), cài Tailscale (gói apt chính thức, ghi phiên bản vào `docs/versions.md`), `tailscale up --authkey=${TS_WAZUH_AUTHKEY} --advertise-tags=tag:wazuh --accept-routes=false --advertise-exit-node=false --ssh=false --accept-dns=true`; nối một thiết bị thử `tag:soar` (máy của thành viên nhóm SOAR/AI hoặc laptop riêng) — Profile: `w` — Nghiệm thu: `tailscale status` trên cả hai đầu hiện đúng tag; `tailscale debug prefs` có `AdvertiseRoutes: []`, `RouteAll: false`, `RunSSH: false` — **Xong 2026-11-24** (`docs/spikes/SP4-tailnet.md` §T005, `evidence/T005/20261124-1008/`, `docs/versions.md`, snapshot `03-tailscale-joined`): tailscale 1.104.7 (hold), tag:wazuh, prefs đạt, ip_forward=0, MagicDNS; cửa sổ 10:08:47Z→10:09:42Z (55 s, chưa có egress filter). Tồn đọng: nối thiết bị thử `tag:soar` (chờ nhóm SOAR + auth key `tag:soar`) — nghiệm thu "cả hai đầu" làm cùng T006
- [ ] T006 SP4: Kiểm ACL thực tế: trên `wazuh01` mở tạm listener TCP 55000, 9200, 22 (vd. `python3 -m http.server`), từ thiết bị `tag:soar` thử kết nối 55000/9200 (phải được) và 22/443/1514 (phải bị từ chối); từ `wazuh01` thử tới cổng webhook và cổng 22 của thiết bị `tag:soar`; tắt listener sau đó. Ghi giới hạn gói miễn phí lúc kiểm (số user, số thiết bị, thiết bị gắn tag có tính vào giới hạn không, node sharing) từ trang giá chính thức của Tailscale vào `docs/spikes/SP4-tailnet.md` — Profile: `w` — **Đạt**: tag + ACL deny-all + `tests` hoạt động trên gói miễn phí và đủ chỗ cho thiết bị của cả hai nhóm. **Không đạt**: (a) thiếu chỗ cho user/thiết bị → mời nhóm SOAR bằng node sharing chỉ chia sẻ `wazuh01` (ACL vẫn ở tailnet hạ tầng), ghi vào research R-14 + contracts/integration-channel.md; (b) tag/ACL `tests` không dùng được → dừng, báo nhóm (thiết kế không giữ được constitution I) — Nghiệm thu: `docs/spikes/SP4-tailnet.md` + `evidence/SPIKE-SP4/<ts>/acl-probe.txt` — **Chặn (2026-11-24)**: cần auth key + thiết bị `tag:soar` (B1, B2); khuyến nghị chạy SAU T008 để `wazuh01` có bộ lọc egress khi online lâu (B3). Danh sách đầy đủ: `docs/spikes/SP4-tailnet.md` mục "T006 — việc còn lại" — **Thêm (T010)**: đo độ trễ/đường đi `tag:soar` ↔ `wazuh01` (`tailscale ping` ≥ 10 lần: direct hay DERP; `tailscale status` relay/direct; thời gian phản hồi API 55000). STUN hoạt động qua VMware NAT (SP1 §8.6) nên kỳ vọng có đường trực tiếp; DERP là dự phòng

### SP1 — Egress theo cgroup: chỉ `tailscaled` ra ngoài

- [X] T007 SP1: Viết bản nháp `configs/wazuh01-os/ufw/before.rules` (thêm vào chain `ufw-before-output`: `-A ufw-before-output -o ${WAZUH_NAT_IFACE} -m cgroup --path system.slice/tailscaled.service -j ACCEPT`, rồi LOG prefix `"[UFW EGRESS BLOCK] "` và DROP cho `-o ${WAZUH_NAT_IFACE}`) và `configs/wazuh01-os/ufw/ufw.conf` (`DEFAULT_OUTPUT_POLICY=DROP`, `LOGLEVEL=medium`); xác nhận đường dẫn cgroup bằng `systemctl show -p ControlGroup tailscaled` — Profile: `w` — Nghiệm thu: file trong repo + output `systemctl show` lưu `evidence/SPIKE-SP1/<ts>/cgroup.txt` — **Xong 2026-11-24 (bản nháp, chưa áp)**: `configs/wazuh01-os/ufw/{before.rules.tmpl,before6.rules.tmpl,ufw.conf}`, `configs/wazuh01-os/default/ufw` (DEFAULT_*_POLICY nằm ở đây, không ở ufw.conf), drop-in `configs/wazuh01-os/systemd/tailscaled.service.d/10-soc-egress.conf`, `scripts/wazuh01/tailscaled-egress-refresh.sh`; `docs/spikes/SP1-cgroup-egress.md`; `evidence/SPIKE-SP1/20261124-1024/cgroup.txt`. Khác bản gốc: luật cgroup nạp động ở ExecStartPre của tailscaled (xt_cgroup gắn cgroup lúc nạp → để trong before.rules sẽ fail-open lúc boot và stale sau restart); giới hạn thêm theo cổng (UDP 41641/3478, TCP 443, DNS tới gateway); IPv6 DROP trên NIC NAT; NIC mgmt giữ accept; LOGLEVEL=low
- [X] T008 SP1: Áp rule trên `wazuh01` và kiểm: (a) `tailscale status` online sau `systemctl restart tailscaled`; (b) `curl -m5 https://example.com`, `apt-get update`, `wget`, `ping -c2 1.1.1.1` đều thất bại; (c) `/var/log/ufw.log` có `[UFW EGRESS BLOCK]` với `OUT=${WAZUH_NAT_IFACE}`; (d) sau reboot (a)–(c) vẫn đúng; (e) **NIC giữ IP qua 2 lần hết hạn lease**: `${WAZUH_NAT_IFACE}` giữ nguyên `${WAZUH_NAT_IP}` và `tailscaled` online liên tục trong khoảng ≥ 2 × `default-lease-time` của VMnet8 (đọc trong `vmnetdhcp.conf`; mặc định 1800 s → ≥ 60 phút), ghi `ip -br addr show ${WAZUH_NAT_IFACE}` + `tailscale status` mỗi 5 phút. Lưu ý: `tailscale netcheck` chạy trong tiến trình CLI nên SẼ bị chặn — đó là đúng thiết kế, không dùng làm tiêu chí — Profile: `w` — **Đạt**: cả 5 điều kiện (a)–(e). **Không đạt**: chuyển sang nftables thuần `configs/wazuh01-os/nftables/egress.nft` (`socket cgroupv2 level 2 "system.slice/tailscaled.service" accept`), kiểm lại (a)–(e), cập nhật research R-18 + plan (cây `configs/wazuh01-os/`); nếu cả hai cách đều hỏng → dừng, đưa lại `/speckit-plan` — Nghiệm thu: `docs/spikes/SP1-cgroup-egress.md` + `evidence/SPIKE-SP1/<ts>/` — **Cập nhật sau T007**: áp theo test plan `docs/spikes/SP1-cgroup-egress.md` §6 (thêm: `tailscaled-egress-refresh.sh --check`, `ufw reload` → fail-closed, kiểm chain `ts-input` của tailscaled (K2), TCP 80 bị chặn mà join vẫn được (K3), SSH trên NIC mgmt không gián đoạn, IPv6 trên NIC NAT bị chặn). Tiêu chí (e) "giữ IP qua 2 lần hết lease": NIC NAT đã dùng IP tĩnh `dhcp4: false` (T003) → chỉ còn xác nhận không có DHCP client — **Chuẩn bị xong 2026-11-24, chưa chạy**: `scripts/host/wazuh01-t008.ps1` (một mật khẩu sudo) → `harden-egress.sh --apply` (dead-man 240 s, netfilter-mode=off, sshd `ListenAddress 10.10.40.10` với `sshd -t` trước reload) → `tests/wazuh01/t008-probe.sh` (13 bước + ts-input + đo TCP 80/UDP 3478/DNS bằng luật DIAG, bắt đầu chỉ `RULES="R1 R3"`) → reboot → `tests/wazuh01/t008-postboot.sh`; rollback = snapshot `03-tailscale-joined` (không tạo snapshot mới trước T018). Chi tiết `docs/spikes/SP1-cgroup-egress.md` §7 — **Đã chạy 2026-11-24** (`evidence/T008/20261124-1042/`, SP1 §8): (a)(b)(c), restart/kill/reboot, ts-input (K2 có thật → netfilter-mode=off), sshd ListenAddress ĐẠT; **chốt luật R1 + R3** (không R2/R4/R5/R6; DIAG 56 gói = TCP 80 ×31, UDP 5351 ×13, UDP 1900 ×12, vẫn online) + QUIET_DROP Q1/Q2 (dò phụ của tailscaled DROP không log, tránh 100410 giả). **Còn mở**: lỗi F1 `ufw reload` crash (ufw.conf non-ASCII), F2 C08, F3 cửa sổ tự đóng một nửa — đã sửa, chờ `.\scripts\host\wazuh01-t008.ps1 -Recheck` cho 17/17 PASS + reload fail-closed rồi mới [X] — **XONG 2026-11-24**: recheck `evidence/T008/20261124-1100-recheck/` egress-check **17/17 PASS**, `ufw reload` OK + fail-closed, cửa sổ tự đóng/đóng tay ghi CLOSE (SP1 §8.4). Sau recheck: timer cửa sổ + dead-man `AccuracySec=1s` (cửa sổ 1 phút từng kéo dài 80 s; đo lại ở T010). Q1/Q2 = 0 gói trong recheck → quiet drop chưa chứng minh bằng gói thật (quan sát ở T010)

### SP2 — `tailscaled` kết nối khi không có DNS ra ngoài

- [X] T009 SP2: Cấu hình `systemd-resolved` của `wazuh01` không có DNS upstream trên `${WAZUH_NAT_IFACE}` (DNS hệ thống chỉ `10.10.40.254`, hiện chưa tồn tại = không phân giải được), giữ rule SP1; `systemctl restart tailscaled`, đo thời gian tới khi online; kiểm `resolvectl query example.com` thất bại; kiểm MagicDNS phân giải được tên thiết bị `tag:soar` qua `100.100.100.100`; lưu `journalctl -u tailscaled` — Profile: `w` — **Đạt**: online ≤ 2 phút sau restart và sau reboot, MagicDNS hoạt động, không tiến trình nào khác phân giải được tên ngoài. **Không đạt**: cho phép UDP/TCP 53 từ cgroup `system.slice/systemd-resolved.service` tới gateway VMnet8 trong `before.rules`, ghi rủi ro "kênh DNS" vào research R-18 và `contracts/integration-channel.md` (Giới hạn đã biết). **Bắt buộc trước khi áp dụng nhánh dự phòng**: nhánh này cho một tiến trình khác `tailscaled` đi ra ngoài, trái constitution I ("chỉ tiến trình `tailscaled`") → phải chạy `/speckit-constitution` sửa nguyên tắc I trước; chưa sửa constitution thì không bật rule DNS của `systemd-resolved` — Nghiệm thu: `docs/spikes/SP2-dns.md` + `evidence/SPIKE-SP2/<ts>/tailscaled.log` — **Script chuẩn bị 2026-11-24, chưa chạy**: `scripts/host/wazuh01-t009.ps1` (sudo một lần) → `tests/wazuh01/t009-probe.sh` + `t009-postboot.sh`; tiêu chí D1–D9 ở `docs/spikes/SP2-dns.md` (thêm D4: online sau khi cắm NIC khi tailscaled ở NoState; D6: 100.100.100.100 không phân giải tên ngoài; D8: logtail tắt). Phân giải tên `tag:soar` để T006 — **XONG 2026-11-24 — ĐẠT** (`docs/spikes/SP2-dns.md`, `evidence/SPIKE-SP2/20261124-1143/`): online restart 15/9/11 s, kill -9 12/14 s, reboot ≤ 21 s từ lúc tailscaled active, cắm NIC khi NoState ≤ 61 s; DNS ngoài bị chặn, 100.100.100.100 → SERVFAIL cho tên ngoài, MagicDNS wazuh01 OK; logtail 6 gói/120 s khi bật → 0 sau `TS_NO_LOGS_NO_SUPPORT`. Không cần nhánh dự phòng (constitution I giữ nguyên). Tên `tag:soar` để T006

### SP5 — `vmrun` đọc trạng thái NIC khi VM đang chạy

- [X] T010 SP5: Với `wazuh01` đang chạy, lần lượt `vmrun -T ws disconnectNamedDevice` / `connectNamedDevice` cho `ethernet1`, sau mỗi lần đọc `vmrun -T ws readVariable <vmx> runtimeConfig ethernet1.startConnected` và `ssh ${WAZUH_SSH_TARGET} ip -br link show ${WAZUH_NAT_IFACE}` (carrier `UP`/`NO-CARRIER`); lặp 3 lần — Profile: `w` — **Đạt**: giá trị `readVariable` đổi đúng theo trạng thái carrier cả 3 lần → giữ `Get-NicRuntimeConnected` trong `scripts/host/LabCommon.psm1`. **Không đạt**: thêm vào `LabCommon.psm1` hàm hỏi carrier qua SSH (biến `.env` `SSH_TARGET_<VM>` cho `wazuh01`, `web01`, `kali01`), dùng trong `tests/host/lab-netcheck.ps1` thay cho `readVariable`, cập nhật research R-20 — Nghiệm thu: `docs/spikes/SP5-vmrun-nic.md` + bảng 3 lần đo — **Quan sát sớm (T003)**: `readVariable runtimeConfig ethernet1.startConnected` luôn `FALSE` kể cả khi carrier UP (`docs/spikes/SP5-vmrun-nic.md`) → nhiều khả năng rơi vào nhánh Không đạt; chưa kết luận — Thêm **power cycle** (`vmrun stop soft` → `start`, đọc carrier qua SSH, kỳ vọng 0) so với `reset soft` (giữ carrier — T008, không phải lỗi `startConnected`); xem `docs/spikes/SP5-vmrun-nic.md` — **Thêm (T008)**: (1) power cycle `stop soft`→`start` với `ethernet1.startConnected` FALSE rồi TRUE, đọc carrier qua SSH, so `readVariable`; (2) giữ NIC NAT bật **≥ 5 phút** (bộ lọc đã áp) rồi đọc bộ đếm Q1/Q2 + phân loại `[UFW EGRESS BLOCK]` (`sudo -n harden-egress.sh --status`, chỉ đọc; KHÔNG mở luật); (3) đo thời lượng cửa sổ 1 phút sau `AccuracySec=1s`. Script: `scripts/host/wazuh01-t010.ps1` — **XONG 2026-11-24 — KHÔNG ĐẠT → đã áp dự phòng** (`docs/spikes/SP5-vmrun-nic.md`, `evidence/SPIKE-SP5/20261124-1110/`): readVariable = giá trị .vmx tĩnh (connect → carrier 1 nhưng FALSE; `connected` luôn rỗng); power cycle tuân theo `.vmx`, reset/reboot giữ trạng thái, suspend chưa thử. `lab-netcheck.ps1` dùng carrier qua SSH (`Get-LabNicCarrier`) + mục riêng `vmx-startConnected-false`; `lab-up`/`lab-provision` xác nhận carrier 0 sau khi ngắt; self-test `tests/host/lab-netcheck-selftest.ps1` 6/6 ĐẠT (`evidence/T010/20261124-1129/`). Phụ: Q1/Q2 = 13/13 gói (quiet drop chứng minh), cửa sổ 1 phút = 61 s

### SP6 — Agent Wazuh trên OPNsense (dự phòng cho FR-018)

- [ ] T011 SP6: (cần `fw01` ở `00-os-installed` — làm T022 sớm, ngay sau T002) Kiểm plugin `os-wazuh-agent` trên OPNsense bản đã pin làm dự phòng cho FR-018: ghi cách cài khi `fw01` không có NIC NAT (gói tải trên host rồi chép vào; nếu buộc phải dùng NIC provisioning tạm thì đi qua `scripts/host/lab-provision.ps1`, bổ sung `fw01` vào `ValidateSet` và ghi snapshot note); agent enroll tới `10.10.40.10:1514/1515` (luồng local `fw01` → `wazuh01`, cùng hướng P14); đọc filterlog cục bộ; dừng `wazuh-manager` 10 phút, tạo ≥ 100 lần block từ `kali01`, bật lại manager, đếm sự kiện — Profile: `fw+w` + kali01 (8 GB) — **Đạt**: plugin chạy ổn và 100% sự kiện block trong 10 phút xuất hiện sau khi manager bật lại → phương án dự phòng sẵn sàng cho T102. **Không đạt**: giữ syslog TCP 514; quyết định FR-018 cho firewall ở T102 — Nghiệm thu: `docs/spikes/SP6-opnsense-agent.md` + `evidence/SPIKE-SP6/<ts>/count.txt` (số block gửi đi so với số sự kiện nhận)

**Checkpoint Phase 0**: 6 file `docs/spikes/SP*.md` có kết luận; mọi "Không đạt" đã sửa đúng mục được nêu.

---

## Phase 1: Egress của `wazuh01` (chặn `lab-up.ps1` — làm ngay sau Phase 0)

**Mục đích**: `lab-up.ps1` (bước 6) chỉ giữ NIC NAT kết nối khi `egress-check.sh` PASS; hai script này phải có
trước mọi profile.

- [ ] T012 Viết `configs/wazuh01-os/sysctl.d/90-no-forward.conf` (`net.ipv4.ip_forward=0`, `net.ipv6.conf.all.forwarding=0`) và `configs/wazuh01-os/tailscale-up.args` (đúng cờ ở research R-14) — Profile: `host` — Nghiệm thu: file trong repo, khớp R-14 — **Một phần làm sớm ở T008**: `configs/wazuh01-os/sysctl.d/90-no-forward.conf`, `configs/wazuh01-os/tailscale-up.args` (thêm `--netfilter-mode=off`, xem SP1 K2) — **Chốt (2026-11-24)**: tắt logtail bằng drop-in `configs/wazuh01-os/systemd/tailscaled.service.d/20-soc-nologs.conf` (`Environment=TS_NO_LOGS_NO_SUPPORT=true`, tương đương cờ **tailscaled** `--no-logs-no-support` — KHÔNG phải cờ `tailscale up` nên không vào `tailscale-up.args`); cài bằng `harden-egress.sh --apply`/`--install-tailscaled-dropins`; xác nhận ở T009 (D8) + egress-check C18
- [ ] T013 Hoàn thiện ufw theo data-model §4.3 E01–E06 + R-18: `configs/wazuh01-os/ufw/before.rules` (từ kết quả SP1/SP2) và `configs/wazuh01-os/ufw/user.rules` (in `${WAZUH_MGMT_IFACE}`: 1514/1515 từ `10.10.20.10`, `10.10.30.10`; 514/tcp từ `10.10.40.254`; 22, 443, 55000, 9200 từ `10.10.40.1`. In `tailscale0`: chỉ TCP 55000, 9200 từ `100.64.0.0/10`. Out `tailscale0`: chỉ TCP `${SOAR_WEBHOOK_PORT}` tới `100.64.0.0/10`. Out `${WAZUH_MGMT_IFACE}`: UDP 53/123 tới `10.10.40.254`. Mọi chặn trên `tailscale0` LOG prefix `"[UFW BLOCK] "`) — Profile: `host` — Nghiệm thu: diff với data-model §4.3 không thiếu dòng nào — **Đề xuất từ T008 (SP1 §8.4)**: `--log-uid` cho LOG [E1]; Q3 (DROP không log ICMP echo của cgroup tailscaled — netcheck mỗi lần NIC NAT cắm) nếu T010 xác nhận; `harden-egress.sh` ghi syslog tag `soc-lab-harden` lúc APPLY/reload để 100410 hạ mức trong ±30 s — **Thêm (T010, SP1 §8.6)**: Q4 = DROP không log gói TCP 443 không-SYN không thuộc socket userspace (RST/ACK TIME_WAIT do kernel gửi cho kết nối đã đóng của tailscaled; 36 dòng nhiễu trong 6 phút) — kiểm cú pháp qua `iptables-restore` + `iptables -S` + egress-check trước khi áp; Q3 chỉ bật theo tiêu chí ở SP1 §8.6 — **Q4: chọn giữa A (DROP gói không thuộc socket) và B (ACCEPT ESTABLISHED,RELATED ra NIC NAT)** theo bảng so sánh SP1 §8.6; khuyến nghị A (B làm mất fail-closed sau `ufw reload` và để luồng mở trong cửa sổ egress sống tiếp sau khi đóng)
- [ ] T014 Viết `scripts/wazuh01/harden-egress.sh` với các chế độ `--apply` (cài file từ `configs/wazuh01-os/` vào `/etc`, render `${SOAR_WEBHOOK_PORT}` từ `/opt/soc-lab/.env.wazuh01`, `sysctl --system`, `ufw enable`), `--open-apt` (thêm tạm rule cho phép out TCP 80/443 trên `${WAZUH_NAT_IFACE}`, ghi thời điểm vào `/var/log/soc-lab/egress-window.log`), `--close` (gỡ rule tạm, `--apply` lại), `--status`; idempotent; `harden-egress.sh`, `tests/wazuh01/egress-check.sh` và mọi script/config khác chạy trên `wazuh01` chỉ cài vào `/opt/soc-lab` qua `bootstrap-opt.sh` (hoặc `sync-to-wazuh01.ps1` dùng lại nó): chủ `root:root`, không file/thư mục nào ghi được bởi nhóm/người khác — Profile: `w` — Nghiệm thu: chạy `--apply` hai lần liên tiếp cho cùng `iptables-save`; `find /opt/soc-lab \( -perm -g+w -o -perm -o+w -o ! -user root -o ! -group root \) -print` không in gì; `--open-apt` → `apt-get update` thành công; `--close` → `apt-get update` thất bại; log cửa sổ có 2 dòng — **Lõi làm sớm ở T008**: `scripts/wazuh01/harden-egress.sh` (`--apply` có dead-man + nạp thử netns, `--open-apt --minutes N` tự đóng bằng timer systemd + log `/var/log/soc-lab/egress-window.log`, `--close`, `--status`, `--render`); còn lại theo nghiệm thu T014
- [ ] T015 Viết `tests/wazuh01/egress-check.sh` (exit 0 = PASS, 1 = FAIL; in từng mục): `sysctl` forwarding = 0 (v4 + v6); `tailscale debug prefs` có `AdvertiseRoutes` rỗng, `RouteAll=false`, `RunSSH=false`, `AdvertiseTags` chỉ `tag:wazuh`, không exit node; `ufw status verbose` có `deny (outgoing)`; `iptables-save` (hoặc `nft list ruleset` nếu SP1 chuyển nftables) chứa rule cgroup và khớp checksum của `configs/wazuh01-os/ufw/*` đã render; không có cửa sổ `--open-apt` đang mở; thử `curl -m5 https://example.com` thất bại; `tailscale status` online — Profile: `w` — Nghiệm thu: `evidence/P1-egress-check/<ts>/pass.txt` (PASS ở trạng thái chuẩn) — **Lõi làm sớm ở T008**: `tests/wazuh01/egress-check.sh` C01–C17 (thêm: cửa sổ đóng, chain cgroup không stale, netfilter-mode off/không ts-input, chống giả mạo 100.64/10, sshd chỉ nghe NIC mgmt) — Sửa sau T008: C08 (khớp `--path` có dấu nháy, bỏ stdout của `iptables -C`), C09 (đọc chain + state, chờ timer quá hạn ≤ 20 s, báo trạng thái lệch); `lab-up.ps1` gọi `egress-check.sh --require-online 120` — **Sửa (T009 chuẩn bị)**: C16/C17 chờ online TRƯỚC khi đánh giá khi có `--require-online` (tailscaled boot lúc NIC ngắt ở NoState); thêm C18 (drop-in nologs == repo + tiến trình có `TS_NO_LOGS_NO_SUPPORT=true`) → 18 mục — **Thêm C19 (T009)**: `tailscale0` phải `-DefaultRoute`, không có domain `~.` (phát hiện "Override local DNS" → kênh DNS qua tailscaled); đã thử nhánh sai → 19 mục
- [ ] T016 Kiểm âm `egress-check.sh`: lần lượt (a) `ufw disable`, (b) `sysctl -w net.ipv4.ip_forward=1`, (c) `tailscale set --advertise-routes=10.10.40.0/24`, (d) `harden-egress.sh --open-apt` → mỗi trường hợp script phải FAIL đúng mục; khôi phục sau mỗi lần bằng `harden-egress.sh --apply` / `tailscale set --advertise-routes=` — Profile: `w` — Nghiệm thu: `evidence/P1-egress-check/<ts>/negative.txt` có 4 FAIL đúng mục và 1 PASS cuối
- [ ] T017 [P] Viết `scripts/wazuh01/tailscale-join.sh` (đọc `TS_WAZUH_AUTHKEY` từ biến môi trường, không ghi ra đĩa; dùng `configs/wazuh01-os/tailscale-up.args`) và `scripts/host/sync-to-wazuh01.ps1` (copy `configs/wazuh01-os/`, `configs/wazuh/`, `scripts/wazuh01/`, `tests/wazuh01/` vào `/opt/soc-lab/` qua `scp`, sinh `/opt/soc-lab/.env.wazuh01` chỉ với biến `wazuh01` cần, quyền 600) — Profile: `w` — Nghiệm thu: `ssh ... ls -l /opt/soc-lab/.env.wazuh01` quyền `-rw-------`; `egress-check.sh` chạy được từ `/opt/soc-lab/tests/wazuh01/` — `tailscale-join.sh` đã có từ T005 (khoá qua stdin); còn dùng `tailscale-up.args` + `sync-to-wazuh01.ps1`
- [ ] T018 Snapshot `wazuh01` `05-egress-hardened`, ghi `docs/snapshots/wazuh01.md` — Profile: `w` — Nghiệm thu: snapshot note có kết quả T015

**Checkpoint Phase 1**: `ssh ${WAZUH_SSH_TARGET} sudo /opt/soc-lab/tests/wazuh01/egress-check.sh` → PASS.

---

## Phase 2: Setup (khung repo và VM còn lại)

- [ ] T019 `git init` repo; xác nhận `.gitignore` có `.env`, `.lab-state/`, `*.key`, `*.pem`, `evidence/**/raw-secrets/`; tạo khung thư mục theo plan.md (Project Structure): `configs/{opnsense,tailscale,wazuh,wazuh01-os,web01,dc01,kali01}`, `scripts/{host,wazuh01,web01,dc01,scenarios}`, `tests/{host,wazuh01,logtest,integration}`, `docs/{network,interface,runbooks,scenarios,snapshots,spikes}`, `evidence/` — Profile: `host` — Nghiệm thu: `git status` sạch sau commit đầu; `git check-ignore .env` trả `.env`
- [ ] T020 [P] Mở rộng `.env.example` với mọi biến dùng trong contracts/ và data-model §10: `TS_TAILNET`, `TS_API_TOKEN`, `TS_WAZUH_AUTHKEY`, `TS_SOAR_AUTHKEY`, `INFRA_ADMIN_LOGIN`, `WAZUH_TAILNET_FQDN`, `WAZUH_TAILNET_IP`, `SOAR_TAILNET_FQDN`, `SOAR_WEBHOOK_PORT`, `SOAR_WEBHOOK_URL`, `SOAR_WEBHOOK_MIN_LEVEL=8`, `SOAR_WEBHOOK_SECRET`, `WAZUH_API_SOAR_PASSWORD`, `INDEXER_SOAR_PASSWORD`, `INDEXER_ADMIN_USER`, `INDEXER_ADMIN_PASSWORD`, `WAZUH_ADMIN_PASSWORD`, `DVWA_ADMIN_PASSWORD`, `MARIADB_ROOT_PASSWORD`, `AD_*`, `NAT_VMNET_GW`, `WAZUH_NAT_IP`, `OPNSENSE_ROOT_PASSWORD`, `KALI_USER_PASSWORD`, `WIN_ADMIN_PASSWORD`, `WAZUH_AGENT_ENROLL_PASSWORD` — tất cả giá trị placeholder — Profile: `host` — Nghiệm thu: `grep` mọi `${...}` trong `specs/001-soc-infra-lab/contracts/*.md` đều có trong `.env.example`
- [ ] T021 [P] Tạo `docs/versions.md` (bảng thành phần ở plan.md Technical Context, cột "phiên bản đã pin", "ngày", "nguồn tải") và điền phiên bản đã dùng ở Phase 0–1 — Profile: `host` — Nghiệm thu: không còn ô "latest"
- [ ] T022 [P] Tạo VM `fw01` (OPNsense pin bản, 1 vCPU, 2048 MB, 20 GB, 4 NIC: VMnet2/3/4/5 theo data-model §2, không NIC NAT/bridged); cài OS; **đổi mật khẩu `root` mặc định** sang `${OPNSENSE_ROOT_PASSWORD}` (secret chỉ trong `.env`/trình quản lý mật khẩu, ngoài repo); snapshot `00-os-installed`; `docs/snapshots/fw01.md` — Profile: `fw+w` — Nghiệm thu: GUI OPNsense mở được từ host tại `https://10.10.40.254`; đăng nhập `root/opnsense` thất bại — Ngay sau khi tạo VM (trước khi cài OS): `scripts/host/vmx-set-rtc-utc.ps1 -Vm <vm>` theo `docs/vm-build-notes.md` §1 (fw01: kiểm `date -u` rồi quyết định); nghiệm thu thêm: lệch giờ guest↔host ≤ 2 s — **Chuẩn bị (2026-11-24)**: runbook `docs/runbooks/T022-fw01.md`; OPNsense 26.7 = FreeBSD 15.1 → guest **FreeBSD 15 64-bit**, card **e1000** (em0..em3), thứ tự ethernet0..3 = VMnet2/3/4/5 + MAC tĩnh `00:50:56:0A:01:<VMnet>` bằng `scripts/host/vmx-nic-map.ps1` để gán interface theo MAC (WAN=:02, LAN=:05, OPT1=:03, OPT2=:04); RTC áp trước khi cài; WAN bỏ "Block private/bogon networks"
- [ ] T023 [P] Tạo VM `web01` (Ubuntu 22.04, 1 vCPU, 2048 MB, 20 GB; `ethernet0` VMnet3 `10.10.20.10/24` gw `.254`; `ethernet1` VMnet8 `startConnected = FALSE` cho provisioning); snapshot `00-os-installed`; `docs/snapshots/web01.md` — Profile: `prov:web01` — Nghiệm thu: `.vmx` có `ethernet1.startConnected = "FALSE"` — Ngay sau khi tạo VM (trước khi cài OS): `scripts/host/vmx-set-rtc-utc.ps1 -Vm <vm>` theo `docs/vm-build-notes.md` §1 (fw01: kiểm `date -u` rồi quyết định); nghiệm thu thêm: lệch giờ guest↔host ≤ 2 s — **Từ T010**: thêm vào `.env` `SSH_TARGET_WEB01` + `NAT_IFACE_WEB01` (tên NIC NAT trong guest) để `lab-netcheck` đọc carrier qua SSH; thiếu → FAIL `nat-state-readable` khi VM chạy
- [ ] T024 [P] Tạo VM `dc01` (Windows Server 2022 Evaluation Desktop Experience, 2 vCPU, 3072 MB, 50 GB; `ethernet0` VMnet4 `10.10.30.10/24` gw `.254`; KHÔNG có NIC NAT); đặt mật khẩu Administrator `${WIN_ADMIN_PASSWORD}` (không dùng mật khẩu mẫu/mặc định, secret ngoài repo); cài VMware Tools; snapshot `00-os-installed`; `docs/snapshots/dc01.md` — Profile: `fw+w` + dc01 (9 GB) — Nghiệm thu: `vmrun ... CopyFileFromHostToGuest` thử một file thành công; snapshot note ghi đã đặt mật khẩu Administrator (không ghi giá trị)
- [ ] T025 [P] Tạo VM `kali01` (Kali installer pin, 2 vCPU, 2048 MB, 40 GB; `ethernet0` VMnet2; `ethernet1` VMnet8 `startConnected = FALSE`); **đổi mật khẩu user mặc định `kali/kali`** sang `${KALI_USER_PASSWORD}` (secret ngoài repo); snapshot `00-os-installed`; `docs/snapshots/kali01.md` — Profile: `prov:kali01` — Nghiệm thu: `.vmx` đúng như mô tả; đăng nhập `kali/kali` thất bại — Ngay sau khi tạo VM (trước khi cài OS): `scripts/host/vmx-set-rtc-utc.ps1 -Vm <vm>` theo `docs/vm-build-notes.md` §1 (fw01: kiểm `date -u` rồi quyết định); nghiệm thu thêm: lệch giờ guest↔host ≤ 2 s — **Từ T010**: thêm vào `.env` `SSH_TARGET_KALI01` + `NAT_IFACE_KALI01` (tên NIC NAT trong guest) để `lab-netcheck` đọc carrier qua SSH; thiếu → FAIL `nat-state-readable` khi VM chạy
- [ ] T026 Điền `.env` (local) với đường dẫn `.vmx` thật (`VM_DIR` hoặc `VMX_*`), `ISO_DIR`, `VMRUN`, `WAZUH_SSH_TARGET`; chạy `scripts/host/lab-up.ps1 -ProfileName <p> -DryRun` cho cả 3 profile — Profile: `host` — Nghiệm thu: in RAM web 10240, ad 11264, integration 10240 MB (≤ 12288); lưu output `evidence/P2-ram/<ts>/dryrun.txt`

---

## Phase 3: Foundational (chặn mọi user story)

**⚠️**: Vì NIC NAT của `wazuh01` kết nối ở MỌI profile (constitution v4.0.0), các biện pháp bù và alert
100410–100412 phải xong ở phase này, trước khi chạy bất kỳ kịch bản nào.

### Firewall `fw01`

- [ ] T027 Cấu hình interface + IP `fw01` theo data-model §1/§2; alias trong `configs/opnsense/aliases.md` (`LAB_WAN`, `LAB_DMZ`, `LAB_INT`, `LAB_SOC`, `HOST_MGMT=10.10.40.1`, `WAZUH=10.10.40.10`, `WEB01`, `DC01`, `TAILNET=100.64.0.0/10`, `NAT_VMNET=${NAT_VMNET_CIDR}`); trên WAN-sim tắt "Block private networks" và "Block bogon networks"; GUI/SSH chỉ nghe SOC — Profile: `fw+w` — Nghiệm thu: ảnh Interfaces + Aliases trong `evidence/P3-fw01/<ts>/`
- [ ] T028 Tạo rule P15 (trên cùng) và P01–P14 đúng data-model §4.1 (cột Log); bật remote syslog **TCP 514, định dạng BSD/RFC3164** tới `10.10.40.10`; NTP server (local clock) cho mọi vùng; Unbound host override không forward ra ngoài — Profile: `fw+w` — Nghiệm thu: ảnh Rules từng interface; bảng đối chiếu P01–P15 ↔ rule thật trong `docs/network/policy-matrix.md`
- [ ] T029 Viết `scripts/host/sanitize-opnsense.ps1` (che `password`, `privatekey`, `apikey`, `secret` trong `config.xml` export) và lưu `configs/opnsense/config.sanitized.xml` — Profile: `fw+w` — Nghiệm thu: `Select-String -Pattern 'password|privatekey|apikey|secret'` trên file đã che chỉ ra giá trị `REDACTED`
- [ ] T030 [P] Viết `docs/network/ip-plan.md` (bảng data-model §1–§2, sơ đồ vùng) — Profile: `host` — Nghiệm thu: khớp data-model, không có IP lạ

### Wazuh all-in-one `wazuh01`

- [ ] T031 Viết `configs/wazuh/certs/config.yml.tmpl` (SAN: `10.10.40.10`, `${WAZUH_TAILNET_IP}`, `${WAZUH_TAILNET_FQDN}`) và `scripts/wazuh01/gen-certs.sh` (wazuh-certs-tool, cùng root CA cho Indexer, Dashboard, API) — Profile: `w` — Nghiệm thu: `openssl x509 -noout -ext subjectAltName` trên cert Indexer + API liệt kê đủ 3 SAN
- [ ] T032 Viết `scripts/wazuh01/install.sh` (cài Wazuh all-in-one, bản pin trong `docs/versions.md`, dùng cert T031; heap Indexer `-Xms1g -Xmx1g`; Indexer `network.host: 0.0.0.0`; API `host: 0.0.0.0`) và chạy trong cửa sổ `harden-egress.sh --open-apt` … `--close` — Profile: `w` — Nghiệm thu: dashboard mở được từ host `https://10.10.40.10`; `egress-check.sh` PASS sau `--close`; dòng cửa sổ trong `docs/snapshots/wazuh01.md` — **Cửa sổ egress & DNS (T009, SP2)**: `--open-apt` đặt DNS riêng cho link NIC NAT (gateway VMnet8, domain `~.`), `--close` `resolvectl revert`; tailscale0 chỉ giữ tên tailnet (`-DefaultRoute`) nên apt phân giải được (T008: `Fetched 29.1 MB`). Nếu giữa chừng NIC NAT bị ngắt/cắm lại → DNS tạm có thể mất (`Temporary failure resolving`) → `--close` rồi `--open-apt` lại; chọn `--minutes` đủ cho cài Wazuh (≈ 30–45) và ghi `evidence/T032/<ts>/egress-window.log`
- [ ] T033 Đổi mọi mật khẩu mặc định (Indexer `admin`, `kibanaserver`, API `wazuh`/`wazuh-wui`) sang giá trị trong `.env`; áp ISM policy `configs/wazuh/indexer/ism-retention-30d.json` (xoá `wazuh-alerts-*` sau 30 ngày); tắt `logall_json` — Profile: `w` — Nghiệm thu: đăng nhập bằng mật khẩu mặc định thất bại (401); `GET _plugins/_ism/policies` có policy
- [ ] T034 Viết `configs/wazuh/manager/ossec.conf.tmpl` + `scripts/wazuh01/configure.sh` (render từ `/opt/soc-lab/.env.wazuh01`): `<remote>` syslog TCP 514 `allowed-ips 10.10.40.254`; localfile `/var/ossec/logs/api.log`, audit Indexer (file, json), `/var/ossec/logs/integrations.log`, log `tailscaled` (journald nếu bản Wazuh hỗ trợ, nếu không rsyslog → `/var/log/tailscaled.log`), `/var/log/ufw.log`; `<syscheck>` realtime trên `/etc/ufw`, `/etc/sysctl.d`, `/etc/default/tailscaled`, unit override `tailscaled` (KHÔNG `/var/lib/tailscale`) — Profile: `w` — Nghiệm thu: `wazuh-control status` OK; `ossec.log` không có lỗi localfile
- [ ] T035 Viết decoder `configs/wazuh/decoders/0140-tailscaled.xml` và kiểm decoder `iptables` có sẵn với dòng `ufw.log` thật; viết `configs/wazuh/rules/100400-channel.xml` phần **100410** (`[UFW EGRESS BLOCK]`, `OUT=${WAZUH_NAT_IFACE}`, level 10), **100411** (syscheck trên các đường dẫn T034, level 12), **100412** (`[UFW BLOCK]` + `IN=tailscale0`, level 10) đúng data-model §6; mẫu log vào `tests/logtest/100410.log`, `100411.log`, `100412.log` — Profile: `w` — Nghiệm thu: `wazuh-logtest` với từng file mẫu ra đúng rule ID + level — Lưu ý T008: dò phụ của tailscaled (TCP 80, UDP 1900/5351) đã DROP không log (QUIET_DROP) nên `[UFW EGRESS BLOCK]` chỉ còn lưu lượng bất thường; kiểm lại tần suất 100410 khi lab chạy
- [ ] T036 Kiểm alert bù trên `wazuh01`: `curl -m5 https://example.com` → 100410 (chạy thật); `sudo touch /etc/ufw/user.rules` → 100411 (chạy thật); **100412 kiểm bằng `wazuh-logtest` với `tests/logtest/100412.log`** (dòng `[UFW BLOCK] IN=tailscale0` mẫu) — KHÔNG sửa ACL của tailnet thật (constitution I; khối `tests` của policy cũng chặn việc này). Nếu muốn chạy thật 100412, chỉ làm trên một tailnet thử riêng (policy riêng cho phép cổng 22 tới thiết bị thử) và ghi rõ "tailnet thử" trong evidence. Đồng thời chạy `tests/verify-logsource.sh L10 L11 L12` (log `tailscaled`, `ufw.log`, FIM về Wazuh) — Profile: `w` — Nghiệm thu: `evidence/P3-compensating/<ts>/alerts.json` có 100410, 100411; `logtest-100412.txt` ra đúng rule 100412 level 10; `verify-logsource.txt` PASS L10–L12; ACL thật không bị đổi (kiểm bằng `tailscale-policy-drift.ps1` khi có)
- [ ] T037 [P] Cấu hình `chrony` (`configs/wazuh01-os/chrony.conf`, server `10.10.40.254`) trên `wazuh01` — Profile: `fw+w` — Nghiệm thu: `chronyc tracking` lệch < 1 s so với `fw01` — **Từ T008**: systemd-timesyncd đang dùng `FallbackNTPServers=ntp.ubuntu.com` → mỗi lần mở cửa sổ egress sinh 8 dòng `[UFW EGRESS BLOCK] DPT=123` (nhiễu 100410). Tắt timesyncd khi bật chrony (hoặc `NTP=10.10.40.254`, `FallbackNTPServers=` rỗng); sau đó UDP 123 ra NIC NAT là tín hiệu

### Thu log nền & công cụ kiểm chứng

- [ ] T038 Kiểm L1 (`fw01` syslog): bằng `wazuh-logtest` với dòng filterlog thật, xác nhận decoder có sẵn khớp (research R-06); nếu không, viết `configs/wazuh/decoders/0100-opnsense-filterlog.xml` (interface, action, srcip, dstip, dstport) — Profile: `fw+w` — Nghiệm thu: một lần block thật từ `fw01` xuất hiện trong dashboard với `data.srcip`/`data.dstip` đúng
- [ ] T039 Viết `configs/wazuh/rules/100200-firewall.xml` phần **100200** (OPNsense block gốc, level 3) và **100402** (100200 + dstip ∈ {`100.64.0.0/10`, `${NAT_VMNET_CIDR}`}, level 12) + mẫu `tests/logtest/100200.log`, `100402.log` — Profile: `fw+w` — Nghiệm thu: `wazuh-logtest` PASS
- [ ] T040 [P] Viết `tests/verify-logsource.sh <L-id...> [phút]` (truy vấn Indexer theo `location`/`agent.name`, in PASS/FAIL từng nguồn) và `tests/verify-scenario.sh <rule-id> <phút>` (in alert JSON đã redact mật khẩu/token, exit 1 nếu không có) — dùng `INDEXER_ADMIN_*`, `--cacert` — Profile: `fw+w` — Nghiệm thu: `verify-logsource.sh L1` PASS; `verify-scenario.sh 100200 10` trả alert
- [ ] T041 [P] Viết `docs/evidence-template.md` (trường data-model §9: `scenario_id`, `requirement_ids`, `timestamp_utc`, `profile`, `waf_mode`, `integ_channel`, `commands.txt`, `alerts.json`, `screenshots/`, `pcap/` — pcap phía attacker vì `kali01` được miễn gửi log theo constitution III v4.1.0, `result`) và `scripts/host/new-evidence.ps1` tạo thư mục `evidence/<id>/<YYYYMMDD-HHMM>/` với `meta.md` điền sẵn — Profile: `host` — Nghiệm thu: chạy script tạo đúng cấu trúc

### Kiểm chứng và sửa script host đã có (KHÔNG viết lại từ đầu)

- [ ] T042 Kiểm chứng và sửa `scripts/host/LabCommon.psm1` với VM thật: `Read-LabEnv`, `Get-LabVmxPath`, `Read-VmxFile`/`Get-VmxNics` trên 5 `.vmx` thật (đối chiếu bảng NIC data-model §2), `Get-RunningVmxPaths` (đường dẫn có dấu cách/Unicode), `Get-NicRuntimeConnected` (theo kết quả SP5), `Set-VmxSetting` (giữ nguyên encoding `.vmx`) — Profile: `fw+w` — Nghiệm thu: `evidence/P3-scripts/<ts>/labcommon.txt` với output từng hàm; ghi lỗi đã sửa vào đầu file module (changelog ngắn)
- [ ] T043 Kiểm chứng và sửa `tests/host/lab-netcheck.ps1` với các ca: (1) `-Mode Run` chuẩn → PASS; (2) `web01/ethernet1` kết nối tay → FAIL `only-wazuh01-on-nat:web01`; (3) `wazuh01/ethernet1` ngắt → FAIL; (4) một `.vmx` có `connectionType = "bridged"` (bản sao tạm) → FAIL; (5) `-Mode Provision -Vm web01` khi `wazuh01/ethernet1` còn kết nối → FAIL; (6) `kali01` chạy trong cửa sổ `web01` → FAIL; **bổ sung kiểm tra (C2)**: đọc subnet VMnet8 thực tế trên host (registry `HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMnetLib\VMnetConfig\vmnet8` → `IPSubnetAddress`; gateway NAT từ `C:\ProgramData\VMware\vmnetnat.conf` → `ip =`; dải DHCP từ `vmnetdhcp.conf` → `range`) và so với `NAT_VMNET_CIDR`/`NAT_VMNET_GW` trong `.env`; FAIL nếu subnet hoặc gateway không khớp, hoặc `WAZUH_NAT_IP` không thuộc subnet hay nằm trong dải DHCP; ca thử (7): sửa tạm `NAT_VMNET_CIDR` trong `.env` → FAIL `vmnet8-subnet-matches-env` — Profile: `web` — Nghiệm thu: `evidence/P3-scripts/<ts>/netcheck-cases.txt` có 1 PASS + 5 FAIL đúng mục
- [ ] T044 Kiểm chứng và sửa `scripts/host/lab-up.ps1`: `-DryRun`; bật `web` từ trạng thái tắt; từ chối khi VM ngoài profile đang chạy; từ chối khi `.lab-state/provision.json` tồn tại; ngắt NIC khi `egress-check.sh` FAIL (tạm `ufw disable`); ngắt NIC khi `lab-netcheck` FAIL; chuyển `kali01` VMnet2↔VMnet4; `-Stop` — Profile: `web` rồi `ad` — Nghiệm thu: `evidence/P3-scripts/<ts>/lab-up-cases.txt`; sau mỗi ca lỗi, `vmrun readVariable`/carrier xác nhận NIC đã ngắt
- [ ] T045 Kiểm chứng và sửa `scripts/host/lab-provision.ps1`: `-Vm web01 -Open` (ngắt kênh, kết nối `web01/ethernet1`, state + snapshot note, netcheck Provision PASS); `-Close` (ngắt, `startConnected = FALSE`, xoá state); `-Vm wazuh01 -Open/-Close` (không đụng NIC, nhắc `harden-egress.sh`); `-Open` khi `kali01` chạy → từ chối; `-Open` khi đã có cửa sổ → từ chối — Profile: `prov:web01` — Nghiệm thu: `evidence/P3-scripts/<ts>/lab-provision-cases.txt` + dòng tương ứng trong `docs/snapshots/web01.md`

**Checkpoint Phase 3**: `lab-up.ps1 -ProfileName web` chạy hết 7 bước, kênh `on`; 100410/100411/100412 đã có
bằng chứng; L1 về Wazuh.

---

## Phase 4: User Story 1 — Phát hiện tấn công web vào DMZ (P1) 🎯 MVP

**Goal**: chuỗi tấn công web từ WAN → WAF chặn/cho qua → alert trong Wazuh.
**Independent Test**: profile `web`; S1 SQLi ở `mode-block` (403 + 100101) và `mode-detect` (200 + 100102) ≤ 60 s.

- [ ] T046 [US1] Provisioning `web01` qua `scripts/host/lab-provision.ps1 -Vm web01 -Open`: cài Nginx, `libmodsecurity3`, `libnginx-mod-http-modsecurity`, Apache, PHP, MariaDB, tải CRS (pin 4.x) và DVWA (pin commit) — ghi bản vào `docs/versions.md`; cấu hình chrony `configs/web01/chrony.conf` (server `10.10.20.254`); viết các bước vào `scripts/web01/install.sh`; `-Close` — Profile: `prov:web01` — Nghiệm thu: snapshot note có cửa sổ mở/đóng; `lab-netcheck -Mode Run` PASS sau khi `lab-up.ps1 -ProfileName web`
- [ ] T047 [P] [US1] Viết `configs/web01/apache/ports.conf` (`Listen 127.0.0.1:8080`) và `configs/web01/dvwa/config.inc.php.tmpl` (DB cục bộ, mật khẩu từ `.env`), đổi mật khẩu `admin` của DVWA và MariaDB root — Profile: `web` — Nghiệm thu: `ss -ltnp` trên `web01` chỉ Nginx nghe `0.0.0.0:80`; Apache/MariaDB chỉ `127.0.0.1`; đăng nhập DVWA `admin/password` thất bại
- [ ] T048 [P] [US1] Viết `configs/web01/nginx/dvwa.conf` (reverse proxy → `127.0.0.1:8080`, `access_log` định dạng combined, bật `modsecurity on`) — Profile: `web` — Nghiệm thu: `nginx -t` OK; DVWA truy cập được từ `kali01` qua `http://10.10.20.10/`
- [ ] T049 [US1] Viết `configs/web01/modsecurity/modsecurity.conf` (`SecAuditEngine RelevantOnly`, `SecAuditLogFormat JSON`, `SecAuditLogType Serial`, `SecAuditLog /var/log/modsec_audit.json`), `crs-setup.conf` (PL1, anomaly scoring), `mode-block.conf` (`SecRuleEngine On`), `mode-detect.conf` (`SecRuleEngine DetectionOnly`) và `scripts/web01/waf-mode.sh block|detect` (đổi include + `nginx -s reload`, in chế độ hiện tại) — Profile: `web` — Nghiệm thu: `waf-mode.sh block` → payload `?id=1' OR 1=1-- -` trả 403; `detect` → 200; nếu CRS 4.x không tương thích (research R-05) chuyển CRS 3.3.x, ghi `docs/versions.md`
- [ ] T050 [US1] Cài và enroll Wazuh agent trên `web01` (bản trùng manager), localfile: `/var/log/nginx/access.log` (`apache`), `/var/log/nginx/error.log` (`syslog`), `/var/log/modsec_audit.json` (`json`), `/var/log/auth.log`; bật xác thực enroll bằng mật khẩu trên manager (`/var/ossec/etc/authd.pass` = `${WAZUH_AGENT_ENROLL_PASSWORD}`, quyền 640, không commit; `<auth><use_password>yes</use_password>` trong `configs/wazuh/manager/ossec.conf.tmpl`) và enroll `web01` bằng mật khẩu đó; lưu `configs/web01/ossec-agent.conf` — Profile: `web` — Nghiệm thu: `tests/verify-logsource.sh L2 L3 L4` PASS; agent `Active` (V-11); thử enroll không mật khẩu bị từ chối
- [ ] T051 [US1] Viết `configs/wazuh/decoders/0110-modsecurity.xml` (dòng `ModSecurity: Access denied with code 403 ... [id "9xxxxx"] ... [msg "..."]` và `ModSecurity: Warning. ...` → `data.modsec.rule_id`, `data.modsec.action` ∈ {`denied`, `warning`}, `data.modsec.status`, `data.modsec.msg`, `data.srcip`, `data.url`) + mẫu `tests/logtest/modsec-*.log` — Profile: `web` — Nghiệm thu: `wazuh-logtest` trích đủ trường với cả dòng denied và warning
- [ ] T052 [US1] Viết `configs/wazuh/rules/100100-web.xml`: 100100 (3), 100101/100102 (942xxx, 8/10), 100103/100104 (941xxx, 8/10), 100105/100106 (932xxx, 8/10), 100107/100108 (930xxx, 8/10), 100110 (≥ 5 rule 10010x/60 s `same_srcip`, 12), 100120 (≥ 10 request `/vulnerabilities/brute/` hoặc POST `/login.php`/60 s `same_srcip`, 10) — level và MITRE đúng data-model §6; mẫu `tests/logtest/1001xx.log` — Profile: `web` — Nghiệm thu: `wazuh-logtest` PASS cho mọi ID
- [ ] T053 [P] [US1] Provisioning `kali01` (`lab-provision.ps1 -Vm kali01 -Open`): cài `sqlmap`, `hydra`, `nmap`, `netexec`, `impacket`, `kerbrute`; viết `configs/kali01/nm-profiles/wan-sim.nmconnection` (`10.10.10.66/24`, gw `.254`) và `internal.nmconnection` (`10.10.30.66/24`, gw `.254`, DNS `10.10.30.10`); cấu hình chrony `configs/kali01/chrony.conf` (server gateway của vùng đang dùng: `10.10.10.254` hoặc `10.10.30.254`) **chỉ để dấu thời gian bằng chứng**; cài `tcpdump` để lưu pcap phía attacker (`kali01` không gửi log về Wazuh — miễn trừ constitution III v4.1.0, không mở luồng 1514 từ WAN/Internal); `-Close` — Profile: `prov:kali01` — Nghiệm thu: phiên bản công cụ ghi `docs/versions.md`; snapshot note
- [ ] T054 [P] [US1] Viết `scripts/scenarios/s1-sqli.sh`, `s2-xss.sh`, `s3-cmdi.sh` (gồm path traversal), `s4-bruteforce.sh`: tham số `--target`, `--payload-set basic|full`; in lệnh + mốc UTC + mã HTTP mỗi request vào stdout (để làm `commands.txt`); tuỳ chọn `--pcap <file>` chạy `tcpdump` trên `kali01` trong suốt kịch bản; bộ payload trong `scripts/scenarios/payloads/{sqli,xss,cmdi,lfi}.txt` — Profile: `web` — Nghiệm thu: chạy `--payload-set basic` không lỗi script
- [ ] T055 [US1] Viết `scripts/scenarios/repeat-latency.sh --scenario s1|s7 --runs N --interval S [--webhook-log <jsonl>]`: mỗi lần ghi `t0` (UTC, ms) trước request đầu tiên; dùng `tests/verify-scenario.sh` lấy `timestamp` alert đầu tiên khớp rule (100101 cho s1, 100302 cho s7) có thời điểm ≥ `t0`; nếu có `--webhook-log` thì lấy thời điểm mock nhận alert cùng `id` từ JSONL; xuất `latency.csv` (run, t0, alert_ts, alert_latency_s, webhook_ts, webhook_latency_s) và `summary.md` (p50, p95, max, tỉ lệ ≤ 60 s) — Profile: `web` — Nghiệm thu: chạy `--scenario s1 --runs 2` ra CSV đủ cột, `summary.md` có p50/p95
- [ ] T056 [US1] Chạy V-03 (S1 block) và V-04 (S1 detect) theo quickstart; lưu bằng chứng — Profile: `web` — Nghiệm thu: `evidence/S1/<ts>/` có `commands.txt`, `alerts.json` (100101, 100110 ở block; 100102 ở detect) xuất hiện ≤ 60 s, ảnh phản hồi 403/200, `meta.md` (`waf_mode`, `integ_channel=on`)
- [ ] T057 [US1] Chạy V-05 (S2, S3, S4) — Profile: `web` — Nghiệm thu: `evidence/S2/`, `evidence/S3/`, `evidence/S4/` có 100103, 100105/100107, 100120
- [ ] T058 [US1] Chạy V-06 (`--payload-set full` ở `block`), tính tỉ lệ 403 mỗi lớp vào `evidence/V-06/<ts>/ratio.md` — Profile: `web` — Nghiệm thu: ≥ 90% mỗi lớp (SC-004); nếu thấp hơn, ghi payload lọt và quyết định (tăng PL hoặc chấp nhận) vào file đó
- [ ] T059 [US1] Chạy V-08 (fail-closed: `systemctl stop nginx`, `curl` cổng 80 và 8080 từ `kali01`) — Profile: `web` — Nghiệm thu: `evidence/V-08/<ts>/` cả hai đều không kết nối (FR-011)
- [ ] T060 [US1] Tạo dashboard `SOC Lab` (lọc theo nguồn/agent, rule group, `data.srcip`, thời gian) và export `configs/wazuh/dashboard/soc-lab.ndjson`; chạy V-13 — Profile: `web` — Nghiệm thu: import lại `.ndjson` vào dashboard sạch thành công; ảnh 4 bộ lọc trong `evidence/V-13/<ts>/`
- [ ] T061 [US1] Viết `docs/runbooks/demo.md` (demo S1 cho người đánh giá: `lab-up.ps1 -ProfileName web`, `waf-mode.sh block`, `s1-sqli.sh`, thấy 403, mở dashboard `SOC Lab`, tìm alert 100101) và đo với một người chưa từng làm lab (giảng viên hoặc thành viên nhóm khác), tính từ lúc profile đã sẵn sàng — Profile: `web` — Nghiệm thu: `evidence/SC-006/<ts>/timing.md` < 10 phút (SC-006), ghi chỗ người thử bị vướng
- [ ] T062 [P] [US1] Viết `docs/scenarios/S1.md`–`S4.md` (mục tiêu, bước, kết quả mong đợi, rule ID, link evidence — FR-020) — Profile: `host` — Nghiệm thu: mỗi file link tới thư mục evidence có thật

**Checkpoint US1**: MVP — S1–S4 có bằng chứng; có thể demo độc lập ở profile `web`.

---

## Phase 5: User Story 2 — Phân vùng mạng và giám sát firewall (P1)

**Goal**: ma trận P01–P15 đúng, mọi lần chặn có log/alert, không đường ra ngoài trừ kênh.
**Independent Test**: profile `web`; S5/S6 + V-12/V-14 PASS.

- [ ] T063 [US2] Bổ sung `configs/wazuh/rules/100200-firewall.xml`: **100201** (≥ 20 lần 100200/30 s `same_srcip`, 10), **100202** (srcip ∈ WAN-sim, dstip ∈ `10.10.30.0/24`∪`10.10.40.0/24`, 7), **100203** (srcip ∈ DMZ, dstip ∈ Internal, 12) + mẫu logtest — Profile: `fw+w` — Nghiệm thu: `wazuh-logtest` PASS
- [ ] T064 [P] [US2] Viết `scripts/scenarios/s5-portscan.sh` (`nmap` tới `10.10.20.0/24` và `10.10.10.254`) và `s6-forbidden.sh` (từ `kali01`: `10.10.30.10`, `10.10.40.10`; hướng dẫn chạy `nc -zvw2 10.10.30.10 445` trên `web01`) — Profile: `web` — Nghiệm thu: script chạy, in mốc UTC
- [ ] T065 [US2] Chạy V-09 (S5) và V-10 (S6) — Profile: `web` — Nghiệm thu: `evidence/S5/<ts>/` (chỉ 80[/443] mở, 100201); `evidence/S6/<ts>/` (100202, 100203)
- [ ] T066 [US2] Chạy V-12 và V-14 (kênh `on`): từ `kali01`/`web01` ra Internet/LAN/gateway VMnet8 thất bại; `lab-netcheck -Mode Run` PASS; trên `wazuh01` curl ra ngoài → 100410, `ip_forward = 0` — Profile: `web` — Nghiệm thu: `evidence/V-12/<ts>/`, `evidence/V-14/<ts>/`
- [ ] T067 [US2] Chạy C3 (V-35): từ `web01` và `kali01` tới `${WAZUH_TAILNET_IP}:55000`, gateway VMnet8, LAN host — Profile: `web` — Nghiệm thu: `evidence/C3/<ts>/` có block P15/P02/P06 + 100402
- [ ] T068 [US2] Chạy V-38 (C4 không định tuyến): trên `web01` thêm tạm route `100.64.0.0/10 via 10.10.40.10`, thử tới IP tailnet thiết bị SOAR, gỡ route — Profile: `web` — Nghiệm thu: `evidence/C4/<ts>/routing.txt` thất bại + 100402
- [ ] T069 [P] [US2] Cập nhật `docs/network/policy-matrix.md` với cột "bằng chứng" cho từng P01–P15; viết `docs/scenarios/S5.md`, `S6.md`, `C3.md` — Profile: `host` — Nghiệm thu: mọi rule có link evidence (SC-003)

**Checkpoint US2**: SC-003, SC-009 (phần vùng lab) có bằng chứng.

---

## Phase 6: User Story 3 — Giám sát xác thực Active Directory (P2)

**Goal**: sự kiện xác thực/tài khoản trên `dc01` thành alert.
**Independent Test**: profile `ad`; S7 (100302 → 100303), S8 (100305, 100304).

- [ ] T070 [US3] Viết và chạy `scripts/dc01/01-promote-dc.ps1` (forest `corp.internal`, NetBIOS `CORP`, DNS; NTP `w32tm /config /manualpeerlist:10.10.30.254 /syncfromflags:manual /reliable:yes`) — Profile: `fw+w` + dc01 (9 GB) — Nghiệm thu: `Get-ADDomain` OK; `w32tm /query /status` nguồn `10.10.30.254`
- [ ] T071 [US3] Viết `scripts/dc01/02-audit-policy.ps1` áp Advanced Audit Policy (R-09: Credential Validation, Kerberos Authentication Service, Kerberos Service Ticket Operations, Logon, Account Lockout, User Account Management, Security Group Management, Audit Policy Change — Success+Failure) và lockout (ngưỡng 8, 15 phút); export `configs/dc01/audit-policy.csv` (`auditpol /backup`) — Profile: `fw+w` + dc01 — Nghiệm thu: `auditpol /get /category:*` khớp CSV
- [ ] T072 [US3] Viết `scripts/dc01/03-sysmon-agent.ps1`: chép Sysmon + `configs/dc01/sysmon/sysmonconfig.xml` (pin commit) + MSI Wazuh agent bằng `vmrun CopyFileFromHostToGuest` (không mạng), cài, enroll tới `10.10.40.10` bằng `${WAZUH_AGENT_ENROLL_PASSWORD}` (truyền tham số lúc chạy, không ghi vào file trong repo), localfile eventchannel `Security`, `System`, `Microsoft-Windows-Sysmon/Operational`, `Directory Service` — Profile: `fw+w` + dc01 — Nghiệm thu: `verify-logsource.sh L5 L6` PASS
- [ ] T073 [US3] Viết `configs/dc01/ad-seed.json` (OU, `user01`…`user05`, nhóm; không chứa mật khẩu) và `scripts/dc01/04-seed-ad.ps1` (mật khẩu từ `.env` qua tham số) — Profile: `fw+w` + dc01 — Nghiệm thu: `Get-ADUser -Filter *` có đủ user
- [ ] T074 [US3] Viết `configs/wazuh/rules/100300-ad.xml`: 100301 (4625/4771, 5), 100302 (≥ 5 lần 100301/120 s cùng `targetUserName`, 10), 100303 (4740, 10), 100304 (4728/4732/4756 + nhóm ∈ {Domain Admins, Enterprise Admins, Administrators, Schema Admins}, 12), 100305 (4720, 8), 100306 (1102, 12) dùng `<if_group>windows</if_group>` + `<field name="win.system.eventID">` + mẫu logtest — Profile: `fw+w` + dc01 — Nghiệm thu: `wazuh-logtest` PASS
- [ ] T075 [P] [US3] Viết `scripts/scenarios/s7-ad-bruteforce.sh` (SMB/Kerberos sai mật khẩu ≥ 5 lần/2 phút rồi tới 8) và `s8-priv-group.sh` (tạo user + thêm vào Domain Admins bằng thông tin đăng nhập giả định đã lộ) — Profile: `ad` — Nghiệm thu: script in lệnh + mốc UTC
- [ ] T076 [US3] Chạy V-20, V-21, V-22, V-23, V-24 theo quickstart (`lab-up.ps1 -ProfileName ad`, chọn NM profile `internal` trên `kali01`) — Profile: `ad` — Nghiệm thu: `evidence/S7/<ts>/` (100302 ≤ 60 s, 100303), `evidence/S8/<ts>/` (100305, 100304), `evidence/V-21/<ts>/` (4624, không alert ≥ 8), `evidence/V-24/<ts>/`
- [ ] T077 [P] [US3] Viết `docs/scenarios/S7.md`, `S8.md`; snapshot `dc01` `20-baseline` + note — Profile: `ad` — Nghiệm thu: link evidence có thật

**Checkpoint US3**: AD độc lập với US1/US2 ngoài phần nền (fw01, wazuh01).

---

## Phase 7: User Story 4 — Interface cho nhóm SOAR/AI (P2)

**Goal**: nhóm SOAR/AI pull/push alert qua tailnet, chỉ đúng 3 luồng, mọi truy cập có log/alert.
**Independent Test**: profile `integration` + thiết bị `tag:soar`; C1, C2 PASS; V-29 100% assertion.

### ACL và kiểm tra lệch

- [ ] T078 [US4] Viết `scripts/host/tailscale-policy-apply.ps1`: render `configs/tailscale/policy.hujson` (thay `${INFRA_ADMIN_LOGIN}`, `${SOAR_WEBHOOK_PORT}` từ `.env`), POST tới Tailscale API bằng `${TS_API_TOKEN}` (server chạy `tests`), in kết quả; không ghi bản đã render ra đĩa — Profile: `host` — Nghiệm thu: V-29 — `evidence/V-29/<ts>/apply.txt` báo tests PASS; thử một bản sai (thêm accept 22) → server từ chối, lưu output
- [ ] T079 [US4] Viết `tests/host/tailscale-policy-drift.ps1`: GET policy đang chạy, so (sau chuẩn hoá HuJSON → JSON) với bản render từ repo; exit 1 nếu khác, in diff; đồng thời đọc thiết lập tailnet qua API (`GET /api/v2/tailnet/{tailnet}/settings` — duyệt thiết bị, hạn khoá thiết bị; `GET /api/v2/tailnet/{tailnet}/dns/preferences` — MagicDNS) và so với khối JSON trong `configs/tailscale/tailnet-settings.md`; khác → exit 1, in diff — Profile: `host` — Nghiệm thu: PASS ở trạng thái chuẩn; sửa tay 1 rule trên admin console → FAIL có diff; tắt tạm MagicDNS → FAIL ở phần thiết lập; khôi phục → PASS
- [ ] T080 [US4] Viết `tests/integration/channel-accept-deny.sh` (chạy trên thiết bị `tag:soar`): accept 55000, 9200 tới `${WAZUH_TAILNET_FQDN}`; deny 22, 443, 1514, 1515, 514 của `wazuh01`; không route tới `10.10.20.10`, `10.10.40.254`; in bảng PASS/FAIL — Profile: `integration` — Nghiệm thu: `evidence/C2/<ts>/accept-deny.txt` 100% đúng kỳ vọng

### Tài khoản, log truy cập, rule

- [ ] T081 [US4] Viết `configs/wazuh/api/rbac-soar-ro.json` + `scripts/wazuh01/create-integration-accounts.sh`: user API `soar_ro` (role chỉ `agent:read`, `rules:read`, `decoders:read`, `manager:read`, `cluster:read`); Indexer `soar_reader` + role `soar_alerts_read` (`read`, `search` trên `wazuh-alerts-4.x-*`; `cluster_composite_ops_ro`) trong `configs/wazuh/indexer/roles.yml`, `roles_mapping.yml`; mật khẩu từ `.env` — Profile: `w` — Nghiệm thu: V-33 — `evidence/V-33/<ts>/` 3 lần 403
- [ ] T082 [US4] Bật audit log Indexer (`configs/wazuh/indexer/audit.yml`: `AUTHENTICATED`, `FAILED_LOGIN`, ghi file JSON, có `audit_request_remote_address`, `audit_request_effective_user`) và localfile tương ứng; viết decoder `configs/wazuh/decoders/0120-wazuh-api.xml` (user, srcip, method, path, status từ `api.log`) — Profile: `w` — Nghiệm thu: `wazuh-logtest` trích đủ trường từ dòng `api.log` và audit thật
- [ ] T083 [US4] Bổ sung `configs/wazuh/rules/100400-channel.xml`: 100403 (API 401, 8), 100404 (Indexer `FAILED_LOGIN`, 8), 100406 (user ∈ {`soar_ro`,`soar_reader`} + srcip ∈ `100.64.0.0/10`, 3), 100407 (user SOAR + srcip ∉ `100.64.0.0/10`, 10), 100408 (`Drop:` của `tailscaled` từ `100.64.0.0/10`, 8, best-effort), 100409 (user ∉ SOAR + xác thực thành công + srcip ∈ `100.64.0.0/10`, 12) + mẫu logtest — Profile: `w` — Nghiệm thu: `wazuh-logtest` PASS mọi ID

### Webhook và mock receiver

- [ ] T084 [US4] Viết `configs/wazuh/integrations/custom-soar-webhook.py` theo contracts/webhook.md: POST nguyên alert JSON; header `X-Lab-Alert-Id`, `X-Lab-Signature: sha256=<HMAC-SHA256(SOAR_WEBHOOK_SECRET, raw body)>`, `User-Agent: soc-lab-webhook/1`; timeout 5 s; thử lại 3 lần (1, 5, 15 s) chỉ khi lỗi mạng/5xx; ghi `/var/ossec/logs/integrations.log` (thành công + thất bại); thêm block `<integration>` (`name=custom-soar-webhook`, `hook_url=${SOAR_WEBHOOK_URL}`, `level=${SOAR_WEBHOOK_MIN_LEVEL}`, `alert_format=json`, `api_key=${SOAR_WEBHOOK_SECRET}`) vào `ossec.conf.tmpl` — Profile: `w` — Nghiệm thu: chạy script tay với alert mẫu tới mock (T085) → 2xx
- [ ] T085 [P] [US4] Viết mock receiver `tools/mock-soar-receiver/receiver.py` (chạy trên thiết bị `tag:soar`; nghe `${SOAR_WEBHOOK_PORT}` trên IP tailnet; kiểm `X-Lab-Signature` bằng `hmac.compare_digest`, sai → 401; khử trùng lặp theo `X-Lab-Alert-Id`; trả 2xx ≤ 5 s; ghi mỗi alert một dòng JSONL kèm thời điểm nhận) + `tools/mock-soar-receiver/README.md` — Profile: `host` (chạy ngoài lab) — Nghiệm thu: gửi body có chữ ký sai → 401; đúng → 200 và có dòng JSONL
- [ ] T086 [US4] Viết decoder `configs/wazuh/decoders/0130-soar-webhook.xml` + rule 100401 (2xx, 3) và 100405 (lỗi sau 3 lần, 7) + mẫu logtest — Profile: `w` — Nghiệm thu: `wazuh-logtest` PASS; xác nhận 100405 level 7 < ngưỡng 8 (không vòng lặp)

### Kiểm chứng đầu-cuối

- [ ] T087 [US4] Chạy V-30 (C1 pull bằng lệnh trong contracts/pull-api.md, `--cacert`, không `-k`); chạy `tests/verify-logsource.sh L7 L8 L9` (api.log, audit Indexer, integrations.log về Wazuh) — Profile: `integration` — Nghiệm thu: `evidence/C1/<ts>/pull.txt`; alert 100406 có srcip = IP tailnet thật của thiết bị SOAR (SC-013)
- [ ] T088 [US4] Chạy V-31 + V-32 (S1 → webhook ≤ 60 s; so `id`, `timestamp`, `rule.id`, `rule.level`, `agent.name` giữa JSONL của mock và Indexer) — Profile: `integration` — Nghiệm thu: `evidence/C1/<ts>/push-compare.md` trùng khớp; 100401; độ trễ đo được (SC-011)
- [ ] T089 [US4] Chạy `scripts/scenarios/repeat-latency.sh --scenario s1 --runs 20 --interval 90 --webhook-log <JSONL của mock>` (WAF `mode-block`, mock online; giãn cách ≥ 90 s để mỗi lần là một sự kiện riêng) — đo alert và webhook trên **cùng** các lần chạy — Profile: `integration` — Nghiệm thu: `evidence/SC-002-SC-011/s1/<ts>/latency.csv` + `summary.md`: ≥ 95% lần có alert ≤ 60 s (SC-002) và ≥ 95% lần webhook ≤ 60 s sau alert (SC-011)
- [ ] T090 [US4] Chạy `scripts/scenarios/repeat-latency.sh --scenario s7 --runs 20 --interval 150 --webhook-log <JSONL của mock>` (xoay vòng tài khoản đích `user01`…`user05` và `Unlock-ADAccount` sau mỗi lần để tránh khoá dồn; giãn cách ≥ 150 s để vượt timeframe 120 s của 100302) — Profile: `ad` (mock online ngoài lab) — Nghiệm thu: `evidence/SC-002-SC-011/s7/<ts>/latency.csv` + `summary.md` với cùng ngưỡng SC-002/SC-011
- [ ] T091 [US4] Chạy V-34 (C2) + V-39 + V-36: ngoài allowlist, sai mật khẩu, `admin` qua tailnet, `soar_ro` từ `127.0.0.1`, tắt mock rồi chạy S1 — Profile: `integration` — Nghiệm thu: `evidence/C2/<ts>/` có 100403, 100404, 100409, 100407, 100405; ghi rõ 100408 có/không (best-effort)
- [ ] T092 [US4] Chạy V-25 (S7 ở profile `ad` với mock online) — Profile: `ad` — Nghiệm thu: `evidence/S7/<ts>/webhook.jsonl` có 100302 ≤ 60 s (kênh `on` ở profile `ad`)
- [ ] T093 [US4] Xuất bản `docs/interface/` từ contracts/ (integration-channel, pull-api, webhook, alert.schema.json) + bảng IP/port + `docs/interface/CHANGELOG.md` (mục 0.4.0) + "Giới hạn đã biết" (100408 best-effort, kết quả SP2, giới hạn gói miễn phí SP4); viết `docs/scenarios/C1.md`, `C2.md`, `C4.md` (FR-020) — Profile: `host` — Nghiệm thu: mọi `${…}` có trong `.env.example`; mọi rule ID nhắc tới tồn tại trong `configs/wazuh/rules/`
- [ ] T094 [US4] Chạy V-52 (SC-007): một thành viên nhóm SOAR chỉ dùng `docs/interface/` + gói bí mật (gửi ngoài repo) lấy alert đầu tiên — Profile: `integration` — Nghiệm thu: `evidence/V-52/<ts>/timing.md` ≤ 30 phút

**Checkpoint US4**: C1, C2, C4 (alert phần SOAR) có bằng chứng; drift check PASS.

---

## Phase 8: User Story 5 — Tái lập và khôi phục lab (P3)

**Goal**: dựng lại / khôi phục baseline chỉ từ repo; cửa sổ provisioning và trạng thái NIC đúng quy tắc.
**Independent Test**: khôi phục `20-baseline` profile `web` rồi V-03 PASS ≤ 30 phút.

- [ ] T095 [US5] Viết `scripts/host/lab-snapshot.ps1 -Create <name> | -Restore <name> -ProfileName <p>` (dùng `LabCommon.psm1`; khôi phục xong gọi `lab-up.ps1`; ghi snapshot note) — Profile: `web` — Nghiệm thu: tạo + khôi phục snapshot thử trên `web01`
- [ ] T096 [US5] Tạo snapshot `20-baseline` cho `fw01`, `wazuh01`, `web01`, `kali01` (WAF `mode-block`, agent enrolled, kênh cấu hình xong) + note từng VM — Profile: `web` — Nghiệm thu: `docs/snapshots/*.md` có mục `20-baseline`
- [ ] T097 [P] [US5] Viết runbook `docs/runbooks/fw01.md`, `wazuh01.md`, `web01.md`, `dc01.md`, `kali01.md`, `restore-baseline.md`, `provisioning-window.md` (lệnh copy-paste, tham chiếu script, không chứa bí mật) — Profile: `host` — Nghiệm thu: mỗi runbook tham chiếu đúng script đang có trong repo
- [ ] T098 [US5] Chạy V-40 (khôi phục + V-03) và V-41 (đo thời gian `lab-up` tới V-01 PASS) — Profile: `web` — Nghiệm thu: `evidence/V-40/<ts>/timing.md` ≤ 30 phút (SC-008); `evidence/V-41/<ts>/` ≤ 10 phút (SC-012)
- [ ] T099 [US5] Chạy V-51, V-53, V-54, V-55 (cửa sổ provisioning ngắt kênh; `lab-up` từ chối khi cửa sổ mở; đóng + bật lại; bắt lỗi `web01/ethernet1` và `ufw` tắt) — Profile: `prov:web01` rồi `web` — Nghiệm thu: `evidence/V-51/` … `evidence/V-55/`; Tailscale hiển thị `wazuh01` offline trong V-51
- [ ] T100 [US5] Chạy V-43: một thành viên khác dựng `web01` từ `docs/runbooks/web01.md` — Profile: `prov:web01` — Nghiệm thu: `evidence/V-43/<ts>/notes.md` (V-03 PASS, câu hỏi phát sinh → sửa runbook)

---

## Phase 9: Polish & Cross-Cutting

- [ ] T101 [P] Viết `docs/architecture.md` (sơ đồ 4 vùng + VMnet8 + tailnet, luồng log, 3 profile, kênh tích hợp và biện pháp bù) — Profile: `host` — Nghiệm thu: khớp data-model §1–§4
- [ ] T102 [P] Chạy V-02 (đồng bộ thời gian mọi VM, lệch ≤ 2 s) và V-07 (Wazuh tạm dừng 5 phút; ghi kết quả thật cho log firewall theo research R-08). **Quyết định nguồn log firewall dựa trên SP6**: nếu syslog TCP mất log và SP6 Đạt → chuyển `fw01` sang `os-wazuh-agent`, chạy lại V-07; nếu syslog TCP mất log và SP6 Không đạt → mở `/speckit-specify` nới FR-018 riêng cho firewall; nếu không mất log → giữ syslog TCP. Ghi quyết định vào `docs/spikes/SP6-opnsense-agent.md` và evidence — Profile: `web` — Nghiệm thu: `evidence/V-02/`, `evidence/V-07/`
- [ ] T103 Chạy V-42: `gitleaks detect` trên toàn lịch sử repo — Profile: `host` — Nghiệm thu: 0 phát hiện (SC-010), output trong `evidence/V-42/<ts>/`
- [ ] T104 Rà Definition of Done (constitution, 8 mục) cho từng FR/SC: viết `docs/compliance-matrix.md` (FR/SC → task → evidence) — Profile: `host` — Nghiệm thu: không FR/SC nào thiếu evidence; mục thiếu ghi lý do
- [ ] T105 Xoá các Sync Impact Report (HTML comment đầu file) khỏi `.specify/memory/constitution.md` trước commit chốt, chuyển nội dung lịch sử vào `docs/constitution-history.md` — Profile: `host` — Nghiệm thu: file constitution bắt đầu bằng tiêu đề; lịch sử 1.0.0 → 4.0.0 còn trong docs
- [ ] T106 Chạy toàn bộ quickstart.md một lượt (3 profile) và cập nhật `docs/versions.md` lần cuối — Profile: `web` → `ad` → `integration` — Nghiệm thu: `evidence/quickstart-full/<ts>/summary.md` liệt kê mọi V-xx với PASS/FAIL

---

## Dependencies & Execution Order

### Phase

- **Phase 0 (Spike)**: không phụ thuộc; thứ tự nội bộ SP3 → T002–T003 → T004–T005 → T007–T008 → T006 → SP2 → SP5 → SP6 (SP6 cần T022).
  Một spike FAIL → sửa đúng mục ghi trong spike trước khi qua phase sau.
- **Phase 1 (Egress wazuh01)**: sau Phase 0 (cần kết quả SP1, SP2, SP4). **Chặn** mọi lần chạy `lab-up.ps1`.
- **Phase 2 (Setup)**: T019–T021 có thể làm song song Phase 0; T022–T026 sau T002.
- **Phase 3 (Foundational)**: sau Phase 1 + 2. **Chặn** mọi user story (vì kênh `on` ở mọi profile, alert bù
  100410–100412 phải có trước khi chạy kịch bản).
- **US1 (Phase 4)** → **US2 (Phase 5)** → **US3 (Phase 6)** → **US4 (Phase 7)** → **US5 (Phase 8)** theo thứ tự
  yêu cầu; về kỹ thuật:
  - US2 dùng `web01` của US1 cho V-10 (DMZ → Internal) và mục tiêu quét S5.
  - US3 chỉ cần Phase 3 (độc lập US1/US2).
  - US4 cần alert thật để đẩy (S1 của US1; S7 của US3 cho T092).
  - US5 cần snapshot baseline của các VM đã cấu hình ở US1–US4.
- **Polish**: sau các story cần thiết.

### Trong mỗi story

Cấu hình VM → decoder/rule + `wazuh-logtest` → script kịch bản → chạy V-xx → bằng chứng → tài liệu kịch bản.

## Parallel Examples

```text
# Phase 2 (sau T002):
T022 fw01 | T023 web01 | T024 dc01 | T025 kali01   (khác VM, khác file; mỗi lần chỉ cài 1–2 VM để giữ RAM ≤ 12 GB)

# US1:
T047 apache/dvwa config | T048 nginx config | T053 kali01 provisioning | T054 scenario scripts

# US4:
T085 mock receiver (máy SOAR) song song T081–T083 (wazuh01)
```

## Implementation Strategy

### MVP

1. Phase 0 (6 spike) → Phase 1 (egress) → Phase 2 → Phase 3.
   **Rủi ro tiến độ (M7)**: MVP bị chặn bởi việc tạo tailnet (SP4) và lớp egress của `wazuh01` (Phase 1),
   vì constitution v4.x yêu cầu NIC NAT của `wazuh01` kết nối và các biện pháp bù hiệu lực ở MỌI profile —
   kể cả profile `web` của MVP. Không demo được US1 trước khi `egress-check.sh` PASS; làm SP4 và Phase 1
   sớm nhất có thể, trễ ở đây là trễ toàn bộ lịch.
2. US1 (T046–T062) → **dừng, demo S1 ở profile `web`** (403/200 + alert ≤ 60 s, kênh `on`).

### Tăng dần

US2 (segmentation) → US3 (AD) → US4 (SOAR/AI) → US5 (tái lập) → Polish. Sau mỗi story: chạy lại
`lab-netcheck -Mode Run` + `egress-check.sh` và lưu evidence.

## Notes

- Mọi lần cần Internet cho VM khác `wazuh01`: chỉ qua `lab-provision.ps1` (constitution I).
- Không kết nối lại NIC `wazuh01/ethernet1` bằng tay — luôn qua `lab-up.ps1` để kiểm tra chạy lại.
- Commit sau mỗi task hoặc nhóm task; không commit `.env`, khoá, cert, bản policy đã render.
