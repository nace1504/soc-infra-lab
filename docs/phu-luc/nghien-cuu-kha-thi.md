# Phụ lục E — Nghiên cứu Khả thi Kỹ thuật (Spikes)

> Tài liệu này gộp nội dung từ 5 file gốc (đã xoá sau khi gộp), giữ nguyên nội dung kỹ thuật, chỉ thêm phân cách giữa các phần.


---

<!-- Nguồn gốc: docs/phu-luc/nghien-cuu-kha-thi.md -->

# SP1 — Egress theo cgroup: chỉ `tailscaled` ra ngoài trên NIC NAT

**Task**: T007 (bản nháp) · T008 (áp + kiểm) · **Trạng thái**: ✅ T007, T008 xong (2026-11-24; recheck 17/17) — luật chốt R1 + R3 + quiet drop Q1/Q2; còn quan sát bộ đếm Q1/Q2 ở T010
**Bằng chứng T007**: `evidence/SPIKE-SP1/20261124-1024/cgroup.txt`

## 1. Kết quả kiểm môi trường (T007, không cần sudo)

| Điều kiện | Kết quả | Dòng bằng chứng (`cgroup.txt`) |
|---|---|---|
| cgroup v2 thuần | ✅ | `cgroup2fs`; `/proc/<tailscaled>/cgroup` = `0::/system.slice/tailscaled.service` (một dòng duy nhất) |
| Đường dẫn cgroup | ✅ `system.slice/tailscaled.service` | `ControlGroup=/system.slice/tailscaled.service`, `Slice=system.slice` |
| iptables hỗ trợ `-m cgroup --path` | ✅ **có** | iptables v1.8.7 (nf_tables), kernel 5.15.0-119, `CONFIG_NETFILTER_XT_MATCH_CGROUP=m`, `libxt_cgroup.so`; nạp thử chain trong **netns tạm** (`unshare -rn`, không đụng firewall thật) → OK, `iptables -S` hiện `-m cgroup --path "system.slice/tailscaled.service"` |
| Kernel kiểm path lúc nạp | ✅ (quan trọng cho thiết kế) | path không tồn tại → `RULE_APPEND failed (Invalid argument)` |
| ufw | 0.36.1-4ubuntu0.1, `ENABLED=no`, `LOGLEVEL=low` | — |
| nftables (dự phòng) | `nftables v1.0.2`, `CONFIG_NFT_SOCKET=m` | — |
| `tailscaled` port | `PORT="41641"` (`/etc/default/tailscaled`) | — |
| Thứ tự boot | `ufw.service`: `DefaultDependencies=no`, `Before=network-pre.target`; `tailscaled`: `After=network-pre.target` | → ufw nạp **trước** khi cgroup tailscaled tồn tại |
| DNS hệ thống | `/etc/resolv.conf` → stub `127.0.0.53` (systemd-resolved) | tailscaled phân giải tên qua resolved (cgroup **khác**) |

Không cần phương án nftables: match iptables dùng được. (Nếu T008 thấy match không khớp gói thật → dự phòng
`configs/wazuh01-os/nftables/egress.nft` với `socket cgroupv2 level 2 "system.slice/tailscaled.service"` — cùng
vấn đề "gắn cgroup lúc nạp" nên vẫn cần cơ chế refresh ở §2.)

## 2. Thiết kế (khác bản R-18 gốc ở 1 điểm quan trọng)

**Vấn đề**: luật cgroup (xt_cgroup và cả nft `socket cgroupv2`) gắn với *object* cgroup lúc nạp luật:

1. Lúc boot ufw nạp `before.rules` trước khi `tailscaled.service` có cgroup → nếu luật cgroup nằm trong
   `before.rules`, `iptables-restore` lỗi → **ufw không nạp gì (fail-open)**.
2. `systemctl restart tailscaled` → systemd xoá và tạo lại cgroup (inode mới) → luật cũ **không khớp nữa**.

**Giải pháp** — hai lớp:

| Lớp | File | Nội dung | Khi nào nạp |
|---|---|---|---|
| Tĩnh, fail-closed | `configs/wazuh01-os/ufw/before.rules.tmpl` | khai báo chain **rỗng** `ufw-soc-tailscaled-out`; `-o NAT` → jump chain → LOG → DROP | ufw start / reload (boot rất sớm) |
| Động | `scripts/wazuh01/tailscaled-egress-refresh.sh` | thay nguyên chain (atomic `iptables-restore --noflush`) bằng 5 luật cgroup; ghi inode cgroup vào `/run/soc-lab/egress-refresh.inode` | `ExecStartPre=+` của tailscaled (drop-in `configs/wazuh01-os/systemd/tailscaled.service.d/10-soc-egress.conf`) và sau mỗi `ufw reload` (harden-egress.sh) |

Drop-in còn có `Requires=ufw.service` + `After=ufw.service`. Refresh lỗi (ufw chưa nạp, thiếu chain/jump/DROP,
cgroup chưa có) → `ExecStartPre` thất bại → **tailscaled không khởi động**: không bao giờ có tailscaled chạy mà
không có bộ lọc. `--check` phát hiện cả trường hợp cgroup cũ (inode khác lúc nạp) → dùng trong `egress-check.sh`.

## 3. Danh sách luật

### NIC NAT `${WAZUH_NAT_IFACE}` (= `ens33`), IPv4 — `ufw-before-output`, đặt **trước** luật `ESTABLISHED`

| # | Luật | Lý do |
|---|---|---|
| E1a | `-o NAT -j ufw-soc-tailscaled-out` | đưa mọi gói ra NIC NAT qua chain cgroup |
| R1 | cgroup tailscaled, `udp --sport 41641` | socket magicsock: WireGuard tới peer (cổng đích bất kỳ), disco, STUN |
| R2 | cgroup tailscaled, `udp --dport 3478` | STUN tới DERP khi magicsock rebind sang cổng nguồn khác — **T008: tắt ban đầu, đo bằng DIAG** (§7) |
| R3 | cgroup tailscaled, `tcp --dport 443` | control plane (Noise/HTTPS) + DERP relay (HTTPS) |
| R4/R5 | cgroup tailscaled, `-d ${NAT_VMNET_GW}` `udp/tcp --dport 53` | chỉ khi **chính** tailscaled gửi DNS; tên hệ thống đi qua systemd-resolved (cgroup khác) → vẫn chặn (SP2) — **T008: tắt ban đầu, đo bằng DIAG** (§7) |
| R6 | cgroup tailscaled, `tcp --dport 80` | control/captive-portal fallback — **không có trong T007; T008: tắt, đo bằng DIAG** |
| DIAG | cgroup tailscaled, LOG `[TS EGRESS DIAG] ` ≤ 30/phút (cuối chain) | đo gói tailscaled không khớp luật nào — chỉ bật trong SP1 |
| E1b | `-o NAT -m limit --limit 6/min --limit-burst 20 -j LOG --log-prefix "[UFW EGRESS BLOCK] "` | log có giới hạn tốc độ cho rule 100410 |
| E1c | `-o NAT -j DROP` | còn lại: curl, apt, wget, ping, NTP, ICMP, **TCP 80 của cả tailscaled** |

Không có: "mọi tiến trình được 443", TCP 80, ICMP, NTP (đồng hồ lấy từ `fw01` qua NIC mgmt sau T022). Đặt trước
`ESTABLISHED` nên kết nối có từ trước khi bật ufw (của tiến trình khác) cũng bị cắt.

### IPv6 — chọn **chặn toàn bộ egress v6 trên NIC NAT** (`before6.rules.tmpl` [E6]) + giữ netplan không có địa chỉ v6

- Lớp 1 (đã có từ T003): netplan `ens33`: `dhcp6: false`, `accept-ra: false`, `link-local: []` → NIC không có địa chỉ v6.
- Lớp 2: `ufw6-before-output -o NAT` LOG `[UFW EGRESS6 BLOCK] ` + DROP, và `ufw6-before-input -i NAT` DROP — đặt
  trước ICMPv6/ND/ESTABLISHED, áp cho cả tailscaled (tailscaled không cần v6 ra ngoài trên VMnet8 NAT).
- **Không** tắt IPv6 toàn hệ thống (`ipv6.disable=1` / sysctl): `tailscale0` dùng `fd7a:115c:a1e0::/48` và MagicDNS v6.

### NIC mgmt `${WAZUH_MGMT_IFACE}` (= `ens32`) — **không đổi hành vi**

`[M1]` `-i ens32 -j ACCEPT` / `-o ens32 -j ACCEPT` (v4 + v6), đặt trước mọi luật khác của SOC-LAB ngoài loopback →
SSH từ host, agent 1514/1515, syslog 514, dashboard 443, DNS/NTP tới `fw01` giữ nguyên như khi chưa bật ufw.
(R-18 gốc định lọc chặt NIC mgmt theo nguồn/cổng — **hoãn**, làm ở task riêng; T007 theo yêu cầu không đụng ens32.)

### `tailscale0`

| # | Luật | Lý do |
|---|---|---|
| T1 | in `tcp --dports 55000,9200` (v4 + v6) | contract T01/T02 |
| T2 | out `tcp --dport ${SOAR_WEBHOOK_PORT}` (v4 + v6) | contract T03 (tên MagicDNS có thể phân giải ra v6) |
| T2 | out tới `100.100.100.100` / `fd7a:115c:a1e0::53` udp/tcp 53 | MagicDNS (systemd-resolved hỏi qua tailscale0) |

### Mặc định (`configs/wazuh01-os/default/ufw`, `configs/wazuh01-os/ufw/ufw.conf`)

`DEFAULT_INPUT_POLICY=DROP`, `DEFAULT_OUTPUT_POLICY=DROP`, `DEFAULT_FORWARD_POLICY=DROP`, `MANAGE_BUILTINS=no`,
`IPV6=yes`, `ENABLED=yes`, `LOGLEVEL=low` (không `medium`: medium log mọi kết nối mới được phép → nhiễu Wazuh;
log egress NIC NAT do E1b/E6 tự ghi). Ghi chú: chính sách mặc định nằm ở `/etc/default/ufw`, không ở
`/etc/ufw/ufw.conf` như tasks.md cũ ghi. `/etc/ufw/sysctl.conf` gốc không bật `ip_forward`.

## 4. An toàn khi áp (T008)

- **Không khoá SSH**: [M1] accept vào/ra `ens32` đứng trước mọi DROP; phiên SSH đang mở là ESTABLISHED.
- **Idempotent**: ufw nạp lại nguyên file mỗi lần; refresh thay nguyên chain bằng `iptables-restore --noflush`
  (khai báo chain = flush chain đó) → chạy N lần cùng kết quả.
- **Gỡ nhanh qua console VMware** (đăng nhập `nguyen` trên console, không cần mạng):

  ```bash
  sudo ufw disable                                   # gỡ toàn bộ luật ufw (NIC NAT mở lại — chỉ để cứu)
  sudo rm /etc/systemd/system/tailscaled.service.d/10-soc-egress.conf && sudo systemctl daemon-reload
  sudo systemctl restart tailscaled                  # chỉ khi cần tailscaled chạy lại không có bộ lọc
  ```

  Ngắt NIC NAT trên host trước khi gỡ: `vmrun disconnectNamedDevice <vmx> ethernet1`.
- **Rollback chuẩn = snapshot `03-tailscale-joined`** (trước ufw; không tạo snapshot mới trước T018):

  ```powershell
  & $vmrun -T ws stop  D:\VMs\soc-lab\wazuh01\wazuh01.vmx soft
  & $vmrun -T ws revertToSnapshot D:\VMs\soc-lab\wazuh01\wazuh01.vmx 03-tailscale-joined
  & $vmrun -T ws start D:\VMs\soc-lab\wazuh01\wazuh01.vmx nogui     # ethernet1 startConnected=FALSE
  ```

- **Dead-man switch** (`harden-egress.sh --apply`): gài timer 240 s; host phải mở một kết nối SSH **mới** sau khi
  ufw + sshd `ListenAddress` đã áp (tín hiệu `/run/soc-lab/apply.done`) và tạo `/tmp/soc-lab-deadman-ok`. Không có
  → tự `ufw disable` + gỡ `ListenAddress` + restart ssh. Host chỉ kết nối NIC NAT **sau** khi xác nhận.
- **Gỡ sshd ListenAddress qua console**: `sudo rm /etc/ssh/sshd_config.d/10-soc-listen.conf && sudo systemctl restart ssh`.

## 5. Rủi ro / cần xác minh ở T008

| # | Rủi ro | Kiểm / xử lý |
|---|---|---|
| K1 | Match cgroup nạp được nhưng **không khớp** gói thật (vd. socket tạo trước khi vào cgroup) | T008 (b): tailscaled online; counter R1/R3 tăng (`iptables -L ufw-soc-tailscaled-out -v`) |
| K2 | **tailscaled tự chèn chain `ts-input` vào INPUT** (netfilter mode mặc định) có `-i tailscale0 -j ACCEPT` → luật [T1] của ufw bị bỏ qua | T008: `sudo iptables -S INPUT`/`ts-input`. Nếu có → cân nhắc `tailscale up --netfilter-mode=off` (cần xác nhận không ảnh hưởng MagicDNS/route) và ghi contract. ACL tailnet vẫn là lớp chính |
| K3 | Control plane cần TCP 80 (thử 80 trước 443) | T008: join vẫn được khi 80 bị chặn; xem log `[UFW EGRESS BLOCK] ... DPT=80` — nếu join hỏng thì thêm R6 tcp 80 cho cgroup tailscaled (ghi lý do) |
| K4 | `ufw reload` flush chain → tailscaled bị chặn tới khi refresh | fail-closed, chấp nhận; harden-egress gọi refresh sau reload; egress-check `--check` |
| K5 | DNS: tailscaled phân giải qua systemd-resolved (bị chặn trên NIC NAT) | SP2 (T009) — dựa vào DialPlan/bootstrap DNS của tailscaled |
| K6 | `sshd` nghe `0.0.0.0` → cũng nghe trên IP tailnet | ACL chặn 22 (tests), [T1] chặn 22 (nếu K2 xử lý xong); **đưa vào T008**: `ListenAddress 10.10.40.10` (`sshd -t` trước reload, phiên hiện tại giữ, dead-man, ssh chờ network-online) |

## 6. Test plan T008

Chạy trong cửa sổ có ghi log (giống T005: `wazuh01` là VM duy nhất trên VMnet8). Bước có sudo do người dùng chạy.

| Bước | Lệnh | Kỳ vọng |
|---|---|---|
| 0 | `sudo iptables -m cgroup --help \| tail -3`; `sudo iptables -S INPUT; sudo iptables -S ts-input` | help có `--path`; ghi nhận ts-input (K2) |
| 1 | cài: `before.rules`, `before6.rules` (render), `/etc/default/ufw`, `ufw.conf`, drop-in; `systemctl daemon-reload`; `ufw --force enable`; `systemctl restart tailscaled` | `ufw status verbose` active; refresh OK trong `journalctl -u tailscaled` |
| 2 | `sudo /opt/soc-lab/scripts/wazuh01/tailscaled-egress-refresh.sh --check` | `CHECK PASS … inode khớp` |
| (b) | `tailscale status --json` (BackendState Running, Self.Online true); `sudo iptables -L ufw-soc-tailscaled-out -v -n` | online ≤ 2 phút; counter R1/R3 > 0 |
| (a) | `curl -m5 https://example.com`; `sudo apt-get update`; `wget -T5 http://example.com`; `ping -c2 1.1.1.1`; `curl -m5 --interface ens33 https://1.1.1.1` (bỏ qua DNS) | tất cả thất bại |
| (a) log | `sudo grep "\[UFW EGRESS BLOCK\]" /var/log/ufw.log \| tail` (hoặc `journalctl -k`) | có dòng `OUT=ens33` cho curl/apt/ping; số dòng bị giới hạn tốc độ |
| (c) | `sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding` | `= 0` cả hai |
| SSH | từ host: `ssh nguyen@10.10.40.10 true` trong suốt quá trình | luôn thành công |
| restart | `sudo systemctl restart tailscaled` → `--check` + (b) | PASS, inode mới khớp |
| stale | `sudo systemctl kill tailscaled` (systemd tự restart nếu Restart=on-failure) → `--check` | PASS (ExecStartPre chạy lại); nếu FAIL = phát hiện đúng |
| reload | `sudo ufw reload` → `--check` (kỳ vọng FAIL, chain rỗng) → refresh → `--check` PASS | fail-closed được chứng minh |
| reboot | reboot → (a), (b), (c), `--check` | như trên |
| IPv6 | `ping -6 -c2 -I ens33 2001:4860:4860::8888` | thất bại (không địa chỉ v6 + DROP) |
| (e) | giữ IP qua 2 × lease (T008 gốc) — NIC dùng IP tĩnh, `dhcp4: false` → tiêu chí còn để xác nhận không có DHCP | `ip -br addr show ens33` ổn định |

**Đạt**: (a)–(c), SSH, restart/reload/reboot như bảng. **Không đạt** (match không khớp): chuyển nftables
`socket cgroupv2` + cùng cơ chế refresh; cả hai hỏng → dừng, `/speckit-plan`.

Bổ sung (yêu cầu 2026-11-24): kiểm **ts-input** — sau `--apply` (đặt `--netfilter-mode=off`) không còn chain `ts-*`
và không có luật `-i tailscale0 … -j ACCEPT` nào ngoài `--dports 55000,9200` (egress-check C13). Kiểm *chức năng*
(gói từ peer tới cổng khác bị chặn) cần thiết bị `tag:soar` → làm ở T006 (sau T008).

## 7. Thực thi T008 (chuẩn bị 2026-11-24)

Một lệnh trên host, người dùng nhập mật khẩu sudo **một lần**:

```powershell
.\scripts\host\wazuh01-t008.ps1
```

| Pha | Ai/đâu | Việc |
|---|---|---|
| Staging | host | chỉ wazuh01 chạy, có `03-tailscale-joined`; NIC NAT ngắt; đẩy `configs/wazuh01-os`, `scripts/wazuh01`, `tests/wazuh01`, `.env.wazuh01` (sinh từ `.env`, chỉ khoá không bí mật + `SOAR_WEBHOOK_PORT`) |
| A — apply | VM (sudo) | `bootstrap-opt.sh` → `harden-egress.sh --apply`: nạp thử rules trong netns, backup, cài ufw/`/etc/default/ufw`/sysctl/drop-in tailscaled + ssh, gài dead-man, `ufw enable`, nạp chain cgroup, ghi `ts-*` trước/sau rồi `tailscale set --netfilter-mode=off`, `sshd -t` → `ListenAddress 10.10.40.10` → `systemctl reload ssh` (phiên hiện tại giữ nguyên) |
| Xác nhận | host (job nền) | SSH **mới** → `touch /tmp/soc-lab-deadman-ok` → **rồi** mới `connectNamedDevice ethernet1` |
| B — probe | VM (sudo) | `t008-probe.sh`: bước 0–14 (= 13 bước §6 + ts-input + đo DIAG) → `~/t008-probe.txt` |
| C — reboot | host | `vmrun reset soft` → SSH lên lại → nối NIC NAT → `t008-postboot.sh` (BatchMode, `sudo -n egress-check.sh`) |
| Kết thúc | host | **luôn** ngắt NIC NAT, xác nhận carrier=0 qua SSH NIC mgmt; lấy `harden.log`, `egress-window.log` → `evidence/T008/<ts>/` |

### Đo TCP 80 / UDP 3478 / DNS trước khi kết luận

`configs/wazuh01-os/ufw/tailscaled-egress.conf`: bắt đầu **`RULES="R1 R3"`** (chỉ magicsock + 443) và `DIAG=yes`
(luật LOG cuối chain: mọi gói của tailscaled không khớp R1/R3 → `[TS EGRESS DIAG] `, rồi bị DROP). Probe bước 12 và
postboot R3 đếm theo `PROTO/DPT` và đọc `netcheck: report:` của tailscaled.

| Luật | Bật nếu (đã chứng minh cần) | Không bật nếu |
|---|---|---|
| R2 UDP 3478 | netcheck `udp=false` / không có DERP home và DIAG có `UDP 3478` | `udp=true` qua R1 (STUN đi từ socket 41641) |
| R6 TCP 80 | tailscaled không online được hoặc online chậm bất thường (> 2 phút) và DIAG có `TCP 80` | online ≤ 2 phút dù TCP 80 bị chặn (control/DERP dùng 443) |
| R4/R5 DNS | DIAG có `UDP/TCP 53` tới gateway **và** online thất bại | DIAG không có 53 (tên đi qua systemd-resolved — SP2) |

Kết luận ghi vào §8; sửa `RULES`, tắt `DIAG` khi xong SP1.

### Cửa sổ egress (provisioning sau này: cài Wazuh, apt upgrade)

```bash
sudo /opt/soc-lab/scripts/wazuh01/harden-egress.sh --open-apt --minutes 45 --reason "T032 cài Wazuh"
# ... apt / cài đặt ...
sudo /opt/soc-lab/scripts/wazuh01/harden-egress.sh --close --reason "T032 xong"   # hoặc tự đóng khi hết giờ
```

- Mở: chain `ufw-soc-egress-window` cho **mọi tiến trình** TCP 80/443 + DNS tới gateway VMnet8 (cho systemd-resolved),
  `resolvectl dns <NAT> <gw>` tạm; log mỗi kết nối mới `[EGRESS WINDOW] ` (≤ 60/phút); timer systemd
  `soc-lab-egress-window-close` **tự đóng** sau N phút (1–120). Từ chối mở khi ufw chưa active hoặc cửa sổ đang mở.
- Đóng (tay/hết giờ/`ufw reload`/`--apply`): flush chain, revert DNS, xoá state; ghi `CLOSE reason=… duration=…`.
- Log mở/đóng: `/var/log/soc-lab/egress-window.log` (0644) → chép vào `evidence/<task>/<ts>/` của task dùng cửa sổ;
  `egress-check.sh` C09 FAIL khi cửa sổ mở → `lab-up.ps1` không bật kênh trong lúc provisioning.
- Host vẫn phải kết nối NIC NAT trong lúc mở (và ghi `docs/phu-luc/snapshot-he-thong.md`); cửa sổ chỉ nới bộ lọc, không cắm NIC.

**Thứ tự với cài Wazuh**: tasks.md xếp Phase 1 (T012–T018: bộ lọc egress + snapshot `05-egress-hardened`) **trước**
Phase 3 (T031–T034: cert, `install.sh` Wazuh). T032 đã quy định cài trong `harden-egress.sh --open-apt … --close`,
nên bộ lọc áp từ T008 không làm kẹt: cửa sổ mở 80/443 + DNS cho mọi tiến trình trong thời gian có hạn, có log, tự
đóng. Agent/syslog/dashboard của Wazuh đi trên NIC mgmt (`[M1]` không đổi), API/Indexer qua tailscale0 (`[T1]`).

## 8. Kết quả T008 (chạy 2026-11-24 10:42–10:48Z)

Bằng chứng: `evidence/T008/20261124-1042/` (`host-run.txt`, `harden.log`, `t008-probe.txt`, `t008-postboot.txt`,
`egress-window.log`). Bộ lọc áp **trước** khi cắm NIC NAT; dead-man xác nhận bằng SSH mới (10:42:24Z, sshd nghe
`10.10.40.10:22`), NIC NAT kết nối 10:42:24Z → ngắt 10:48:48Z (carrier=0 qua SSH NIC mgmt). Không có cửa sổ
provisioning không lọc nào.

### 8.1 Kết quả theo tiêu chí

| Tiêu chí | Kết quả | Dòng bằng chứng |
|---|---|---|
| `-m cgroup` (root) | ✅ | `[!] --path path  Recursively match path relative to cgroup2 root` |
| (b) tailscaled online | ✅ | sau apply: `C17 online sau 30s`; restart: 15 s; `kill -9`: 6 s; sau reboot: `online sau 0s`; DERP `home is now derp-3 (sin)` |
| Luật khớp gói thật | ✅ | counter: R1 `3 pkts`, R3 `252 pkts / 67403 bytes`, DIAG `42` |
| (a) tiến trình khác bị chặn | ✅ | `curl --interface ens33 https://1.1.1.1` exit 28, `http://1.1.1.1` exit 28, `wget` exit 4, `ping` 100% loss, `apt-get update` `Temporary failure resolving` (apt trả exit 0 kèm `W:` — đánh giá theo nội dung), `systemd-run … curl` (service khác trong system.slice) exit 28; sau reboot (user thường) tương tự, `apt-helper` exit 124 |
| (a) log | ✅ | `[UFW EGRESS BLOCK] … OUT=ens33 … DST=1.1.1.1 … DPT=443 SYN` và `PROTO=ICMP TYPE=8`; `/var/log/ufw.log` có 29 dòng |
| (c) forwarding | ✅ | `net.ipv4.ip_forward = 0`, `net.ipv6.conf.all.forwarding = 0` (trước và sau reboot) |
| IPv6 NIC NAT | ✅ | `ping -6 -I ens33` → `Network is unreachable` (không địa chỉ v6) |
| ts-input (K2) | ✅ **rủi ro có thật, đã xử lý** | TRƯỚC: `-A ts-input -i tailscale0 -j ACCEPT` (accept mọi gói vào tailscale0, đứng trước ufw) → `tailscale set --netfilter-mode=off` (NetfilterMode 2→0) → SAU: không còn chain `ts-*`; tailscale0 chỉ còn `--dports 55000,9200` (v4+v6) + [T0] chống giả mạo |
| sshd ListenAddress | ✅ | `LISTEN 10.10.40.10:22` (trước/sau reboot); SSH host không gián đoạn |
| Restart / kill → luật nạp lại | ✅ | cgroup inode `3503 → 7519` (restart) → `7568` (kill); tailscaled online lại (luật khớp cgroup mới) |
| Reboot | ✅ | ufw + chain nạp ở ExecStartPre (`tailscaled-egress-refresh: OK … [R1 R3]`), online 0 s, (a)(c) giữ |
| `ufw reload` fail-closed | ❌ **chưa kiểm được** | `ufw reload` **crash** `UnicodeEncodeError … '—'` (xem 8.3) |
| Cửa sổ tự đóng | ⚠️ một nửa | chain về 0 luật nhưng state còn, không có dòng CLOSE (xem 8.3) |
| egress-check | ❌ C08 (cả 3 lần), C09 (lần cuối) | lỗi của script kiểm, không phải của bộ lọc (xem 8.3) |

### 8.2 Quyết định luật (chốt 2026-11-24): chỉ **R1 (UDP sport 41641) + R3 (TCP 443)**

Không bật R2 (UDP 3478), R4/R5 (DNS), R6 (TCP 80). Luật DIAG đếm gói của tailscaled không khớp R1/R3 (bị DROP)
từ lúc NIC NAT kết nối tới hết probe: **56 gói** = TCP 80 ×31, UDP 5351 ×13, UDP 1900 ×12 (sau reboot thêm 20:
12/5/3). Tailscaled vẫn online (30 s sau apply, 0 s sau reboot), DERP home `sin` qua 443.

| Cổng | Bản chất (dò phụ của tailscaled) | Vì sao không cần |
|---|---|---|
| TCP 80 ×31 | dò **captive portal** (HTTP không TLS tới DERP/điểm kiểm tra của Tailscale; đích cụ thể không có trong 3 dòng mẫu — giả định theo hành vi Tailscale) | control + DERP chạy hết trên 443 (R3); online không chậm |
| UDP 5351 ×13 | **NAT-PMP/PCP** tới gateway VMnet8 `192.168.111.2` (xin port-mapping) | NAT VMware không cần mở cổng; tailscaled dùng DERP/hole-punch |
| UDP 1900 ×12 | **UPnP SSDP** tới gateway + `239.255.255.250` | như trên |
| UDP 3478 | 0 gói DIAG | STUN đi từ socket magicsock (sport 41641) → R1 đã đủ |
| UDP/TCP 53 | 0 gói DIAG | tailscaled không tự gửi DNS ra NIC NAT |

Bổ sung sau phân tích: các gói dò trên **cũng rơi xuống [E1] LOG** → `[UFW EGRESS BLOCK]` (24 dòng trong ~1,5 phút
sau reboot) → sẽ sinh **100410 giả** liên tục. Thêm `QUIET_DROP="Q1 Q2"` vào `tailscaled-egress.conf`: DROP **không
log** đúng UDP 1900/5351 và TCP 80 **của cgroup tailscaled** (không mở gì; tiến trình khác vẫn bị log + DROP; gói
tailscaled tới cổng khác vẫn bị log). `DIAG=no` (đã đo xong; bật lại khi chẩn đoán, vd. SP2).

**Rủi ro DNS** — giả định: tailscaled **không cần DNS hệ thống** khi kết nối lại. Căn cứ: DNS hệ thống không hoạt động
(resolver chỉ có `10.10.40.254`, chưa tồn tại → `curl https://example.com` "Resolving timed out", apt "Temporary failure
resolving") nhưng tailscaled vẫn online sau restart, `kill -9`, reboot; 0 gói DNS trong DIAG. Cơ chế (theo thiết kế
Tailscale, chưa tách riêng để chứng minh): địa chỉ control/DERP lấy từ DialPlan + DERP map đã lưu trong state và danh
sách IP dự phòng biên dịch sẵn; tra cứu tên khi cần đi qua bootstrap DNS trên HTTPS 443 (R3).
Kịch bản **làm hỏng** giả định:
1. `wazuh01` offline lâu (vd. khôi phục snapshot cũ nhiều tháng) trong khi Tailscale đổi IP control/DERP → IP đã lưu và
   IP dự phòng trong bản 1.104.7 đều cũ → không tới control.
2. State bị xoá / cài lại tailscaled / join lại tailnet → mất DialPlan, DERP map → chỉ còn IP biên dịch sẵn.
3. Nâng cấp tailscaled sang bản đổi cơ chế bootstrap (bỏ IP dự phòng, bắt buộc DNS hệ thống).
4. Đồng hồ VM sai (TLS tới control lỗi — triệu chứng giống mất DNS); hiện chưa có NTP (chờ `fw01`).
5. Dịch vụ điều phối chặn/đổi đường bootstrap DNS (ngoài tầm kiểm soát).

Xử lý khi xảy ra: mở cửa sổ egress có giới hạn (`--open-apt`, cho DNS tới gateway) để tailscaled làm mới state, đóng
lại; không mở DNS vĩnh viễn (trái constitution I). SP2 (T009) kiểm có chủ đích (restart/reboot khi không có DNS,
đo thời gian online, MagicDNS).

### 8.3 Lỗi phát hiện và đã sửa (cần chạy lại: `wazuh01-t008.ps1 -Recheck`)

| # | Lỗi | Nguyên nhân | Sửa |
|---|---|---|---|
| F1 | **`ufw reload` crash** `UnicodeEncodeError: 'ascii' codec can't encode character '—'` | ufw ghi lại `/etc/ufw/ufw.conf` bằng codec ascii khi reload/enable/disable; file có chú thích tiếng Việt + "—" → mọi `ufw reload/disable` (kể cả **dead-man revert và lệnh gỡ qua console**) đều crash | `ufw.conf`, `/etc/default/ufw` chỉ còn ASCII (lý do chuyển vào tài liệu này); `harden-egress.sh --apply` từ chối cài nếu 2 file có ký tự ngoài ASCII |
| F2 | C08 FAIL `có luật không giới hạn cgroup` | `iptables -S` in `--path "system.slice/…"` **có dấu nháy**; `--check` tìm chuỗi không nháy. Kèm: `iptables -C` (nft 1.8.7) in luật ra stdout → rác trong output | regex chấp nhận có/không nháy (đã thử 3 trường hợp đúng/sai); `-C … >/dev/null` |
| F3 | Cửa sổ tự đóng một nửa (chain rỗng, state còn, không log CLOSE) → C09 FAIL lần cuối | `--close` chạy **trong** service `soc-lab-egress-window-close`, rồi `systemctl stop` chính service đó → systemd kill script trước khi ghi log/xoá state | chỉ dừng `.timer`, không dừng `.service`; C09 phân biệt đóng / mở / lệch và chờ ≤ 20 s nếu đã quá hạn (không race) |
| F4 | `t008-postboot.txt` mojibake (`ΓÇö`), file host có BOM + CRLF | PowerShell 5.1 giải mã stdout `ssh.exe` bằng code page OEM 437; `Add-Content -Encoding UTF8` thêm BOM | `Initialize-LabConsole` (UTF-8) + `Set-LabUtf8File`/`Add-LabUtf8Line` (UTF-8 không BOM, LF) trong `LabCommon.psm1`; sửa các file evidence cũ (đảo cp437→UTF-8, bỏ BOM/CRLF) |

### 8.4 Recheck sau sửa lỗi (2026-11-24 11:00–11:02Z) — **egress-check 17/17 PASS**

Bằng chứng: `evidence/T008/20261124-1100-recheck/` (`egress-recheck.txt`, `egress-block-classification.txt`,
`harden.log`, `egress-window.log`, `host-run.txt`).

| Lỗi | Kết quả recheck |
|---|---|
| F1 ufw crash | `ASCII OK` cả 2 file; `ufw reload` → `Firewall reloaded`, exit 0 |
| fail-closed sau reload | ngay sau reload `CHECK FAIL … có 0 luật` (kỳ vọng) → refresh → `CHECK PASS` |
| F2 C08 | `PASS C08 … [R1 R3] DIAG=no … inode 3503 khớp lúc nạp` |
| F3 tự đóng | `CLOSE window reason=auto-timeout duration=80s`, state xoá; đóng tay `CLOSE … reason=recheck-manual`; C09 FAIL khi đang mở (đúng), PASS sau khi đóng |
| Thời lượng cửa sổ | cửa sổ 1 phút kéo dài **80 s** (mở 11:00:59, hạn 11:01:59, đóng 11:02:19) do `AccuracySec` mặc định của timer systemd (1 phút). Đã đặt `--timer-property=AccuracySec=1s` cho timer cửa sổ và timer dead-man. **Chưa đo lại** — đo ở T010 (bước 0) |

**Bộ đếm Q1/Q2 = 0** trong lần recheck (R3 = 88 gói, R1 = 0): trong ~90 s NIC NAT bật, tailscaled **không** gửi gói dò
TCP 80 / UDP 1900 / 5351 nào → quiet drop **chưa được chứng minh bằng gói thật** (chỉ chứng minh: không còn dòng
`[UFW EGRESS BLOCK]` tới 80/1900/5351, nhưng cũng không có gói để chặn). Quan sát ≥ 5 phút có NIC NAT bật để thu bộ đếm
Q1/Q2 đưa vào T010 (đọc qua `sudo -n harden-egress.sh --status`, chỉ đọc; không mở luật nào).

**Phân loại 33 dòng `[UFW EGRESS BLOCK] OUT=ens33`** (LOG của iptables không ghi tiến trình → suy theo cổng, đích,
thời điểm, bước test và journal của tailscaled/timesyncd):

| # dòng | PROTO / cổng | Đích | Tiến trình (suy luận) | Do test? | Đánh giá cho rule 100410 |
|---|---|---|---|---|---|
| 20 | ICMP echo (TYPE=8), 11:00:55 | 20 IP DERP của Tailscale (cùng dải với DST TCP 443 của tailscaled) | **tailscaled** — netcheck: journal `netcheck: UDP is blocked, trying ICMP` lặp mỗi ~5 s khi NIC NAT còn ngắt (11:00:31–:55); NIC cắm lúc 11:00:54 → loạt ping cuối bị chặn; 11:01:00 `NetInfo … udp=true` → dừng | Gián tiếp (xảy ra mỗi lần NIC NAT từ ngắt → cắm, tức **mỗi lần `lab-up`**) | **Nhiễu**. Đề xuất Q3 = DROP không log `icmp echo-request` của cgroup tailscaled (không mở gì) — chỉ bật sau khi quan sát lặp lại ở T010 |
| 8 | UDP 123, 11:01:02 và 11:01:34 | `185.125.190.56/57/58`, `91.189.91.157` (= `ntp.ubuntu.com`) | **systemd-timesyncd** (`FallbackNTPServers=ntp.ubuntu.com`, không có `NTP=`) — chỉ phân giải được tên khi cửa sổ egress mở (DNS tới gateway được phép, bước 3), ngoài cửa sổ DNS hỏng nên im lặng | Gián tiếp (mỗi lần **mở cửa sổ egress**) | **Nhiễu, sửa tại gốc**: timesyncd chỉ dùng `fw01` (`NTP=10.10.40.254`, `FallbackNTPServers=` rỗng) hoặc thay bằng chrony (T037) và tắt timesyncd. Sau khi sửa, UDP 123 ra NIC NAT = **tín hiệu** |
| 5 | TCP 443, 11:00:58–:59 | IP DERP/control (`5.161.218.233`, `65.109.143.62`, …) | **tailscaled** — kết nối DERP/control đang có, gói gửi trong ~2 s chain rỗng sau `ufw reload` (bước 2) cho tới refresh | **Có** (bước 2 cố ý) | **Kỳ vọng** khi `ufw reload`/`--apply` (chứng minh fail-closed). Đề xuất: `harden-egress.sh` ghi syslog (tag `soc-lab-harden`) lúc APPLY/reload để Wazuh hạ mức 100410 trong ±30 s quanh sự kiện đó; ngoài khoảng đó vẫn là tín hiệu |

Đề xuất chung cho 100410 (T013/T035): thêm `--log-uid` vào luật LOG [E1] (UID chủ socket: 0 = tailscaled/root,
`systemd-timesync`, user…) để Wazuh phân biệt tiến trình mà không phải suy luận; mọi dòng còn lại (curl, apt, wget, ping
của tiến trình khác) giữ là **tín hiệu** level 10 như thiết kế.

### 8.5 NIC NAT sau `vmrun reset soft`

`host-run.txt`: sau reset, `carrier=1` (đã ghi "kỳ vọng 0"). Kỳ vọng ghi sai: `reset soft` là **khởi động lại guest
trong cùng tiến trình VM** — trạng thái kết nối runtime của `ethernet1` (đã cắm từ trước) được giữ; `startConnected`
chỉ áp dụng khi **bật nguồn** VM. Đây **không** phải bằng chứng `startConnected = FALSE` hỏng. Kiểm đúng: power
cycle (`vmrun stop soft` → `start`) rồi đọc carrier qua SSH — đưa vào T010 (SP5).

**Kết quả T010 (power cycle)**: `stop soft` → `start` tuân theo `.vmx` `startConnected` (FALSE → carrier 0, TRUE → 1);
`reset soft`/reboot guest giữ trạng thái. Xem SP5.

### 8.6 Quan sát NIC NAT bật từ boot ≥ 5 phút (T010 bước 3, 11:14–11:19:44Z)

Bằng chứng: `evidence/SPIKE-SP5/20261124-1110/q-counters-observe.txt` (+ `/var/log/syslog`, `/var/log/kern.log` trên VM —
journal không giữ được ranh giới các lần boot gần đây nên dùng log rsyslog).

**Q1/Q2 đã chứng minh bằng gói thật**: Q1 (UDP 1900/5351) = **13 gói**, Q2 (TCP 80) = **13 gói**; không có dòng
`[UFW EGRESS BLOCK]` nào tới 80/1900/5351. R1 = 80 gói, R3 = 161 gói. egress-check 17/17 PASS.

**STUN / UDP — đính chính**: trong lần boot này STUN **hoạt động**: 11:13:59 `magicsock: endpoints changed: <IP công khai>:<cổng>
(stun) …` và `NetInfo{… udp=true … derp=#3}`; R1 (UDP sport 41641 — gồm cả STUN tới 3478) cho qua 80 gói; 0 dòng ICMP bị
chặn. Con số "25 lần `UDP is blocked, trying ICMP`" (đếm bằng `journalctl -u tailscaled -b`) là **logtail phát lại**:
cả 25 dòng in lúc 11:14:0x nhưng mang `client_time` 11:10–11:11 và `proc_id` của tiến trình tailscaled **trước** (bước
0–1, NIC NAT ngắt/cắm liên tục) — không phải trạng thái hiện tại. Vậy: UDP ra ngoài qua VMware NAT **dùng được**, tailscale
có thể kết nối trực tiếp (không bắt buộc qua DERP); DERP (TCP 443) là đường dự phòng. Độ trễ thực tế (trực tiếp hay DERP)
phải đo ở T006 khi có peer `tag:soar` (`tailscale ping`, `tailscale status` cột relay/direct).

**36 dòng `[UFW EGRESS BLOCK]` TCP 443** (11:13:50–11:17:33):

| Đặc điểm | Giá trị |
|---|---|
| Đích | `192.200.0.102/.108/.113/.116` — dải của `controlplane.tailscale.com` (A-record hiện tại gồm `192.200.0.102`, `.108`, … trong `192.200.0.0/24`); `172.237.61.190` = DERP **`derp11g` (sao)** theo DERP map công khai |
| Gói | **tất cả `LEN=40`** (không payload), cờ **chỉ `RST`** (`WINDOW=0`) hoặc **chỉ `ACK`**; **không có SYN** |
| Thời điểm | 11:13:50 (ngay sau `control server key from https://controlplane.tailscale.com`), 11:14:01–:17 (DERP sao), 11:15:23–:26 (`controlhttp: forcing port 443 dial due to recent noise dial` → kết nối control cũ bị thay) |
| Khoảng hở lúc boot? | **Không**: chain cgroup nạp 11:13:43 (`tailscaled-egress-refresh: OK`) **trước** khi tailscaled chạy (`Program starting` 11:13:43, `Started` 11:13:44); dòng chặn đầu tiên 11:13:50 |
| Tiến trình | **Kết nối của tailscaled**, nhưng gói do **kernel** gửi thay socket đã đóng: RST cho socket không còn (ctl-socket của kernel) và ACK từ socket TIME_WAIT. Các gói này không gắn với *socket đầy đủ* của tailscaled → `-m cgroup` không khớp → rơi xuống [E1] LOG + DROP (suy luận theo cơ chế xt_cgroup; khớp hoàn toàn với dấu hiệu LEN=40/RST/ACK, không SYN) |
| Tác động | Không mất kết nối (tailscaled online suốt, egress-check PASS); chỉ là **nhiễu 100410** |

Đề xuất **Q4** (chỉ DROP không log, KHÔNG mở gì; chưa áp — cần T013 kiểm trong đường `iptables-restore` của ufw):
`-A ufw-before-output -o ${WAZUH_NAT_IFACE} -p tcp --dport 443 ! --syn -m owner ! --socket-exists -j DROP` đặt trước LOG [E1].
Ý nghĩa: gói TCP 443 không phải SYN và **không thuộc socket userspace nào** = gói kết thúc do kernel gửi; mọi gói của
tiến trình thật đều có socket nên vẫn bị log + DROP. Đã thử từng match riêng lẻ trong netns (OK); một bản gộp nhiều
match nạp bằng `iptables-restore` làm `iptables -S` báo "incompatible" → phải kiểm lại đúng cú pháp cuối cùng qua
`iptables-restore` + `iptables -S` + egress-check trước khi đưa vào `before.rules.tmpl`.

**Q4 — so sánh hai phương án (chốt ở T013 sau khi thử cú pháp qua `iptables-restore` của ufw):**

| Tiêu chí | A. DROP không log gói **không thuộc socket** (`-p tcp --dport 443 ! --syn -m owner ! --socket-exists -j DROP`, trước LOG [E1]) | B. ACCEPT `-o NAT -m conntrack --ctstate ESTABLISHED,RELATED` (trước LOG [E1]) |
|---|---|---|
| Mở thêm đường ra? | Không (chỉ DROP) | Có — mọi gói thuộc kết nối **đã thiết lập** của **bất kỳ** tiến trình |
| Kết nối NEW | Không ảnh hưởng (vẫn chỉ cgroup tailscaled) | Không mở NEW (gói đầu vẫn phải qua cgroup/cửa sổ) |
| Fail-closed sau `ufw reload` | **Giữ**: chain cgroup rỗng → gói của tailscaled (kể cả kết nối đang có) bị chặn tới khi refresh (T008 §8.4 đã chứng minh) | **Mất một phần**: kết nối đang có của tailscaled tiếp tục chạy dù chain rỗng → không còn kiểm được "fail-closed" như T008 |
| Đóng cửa sổ egress | **Giữ**: đóng cửa sổ cắt ngay mọi luồng của apt/curl… đang mở | **Hỏng**: luồng mở trong cửa sổ (apt tải dở, kết nối kẻ tấn công nếu có) **tiếp tục sau khi đóng** tới khi tự kết thúc (không có `conntrack` để xoá) |
| Kết nối có trước khi bật ufw | Bị cắt | Được giữ |
| Tính đúng mục tiêu "mọi gói ra NIC NAT phải từ cgroup tailscaled" | Giữ (gói không socket chỉ là RST/ACK do kernel gửi, bị DROP) | Phá (đặt trước [E1] như ESTABLISHED của ufw gốc — lý do T007 cố ý đặt [E1] trước ESTABLISHED) |
| Hỗ trợ kỹ thuật | `-m owner ! --socket-exists`: một bản gộp nạp qua `iptables-restore` làm `iptables -S` báo "incompatible" (netns, T010) → phải thử lại đúng cú pháp; nếu không ổn → biến thể theo cờ TCP + độ dài | Đơn giản, chắc chắn chạy |
| Đóng TCP sạch | Không (RST bị DROP; phía server tự timeout — vô hại) | Có |

**CHỐT 2026-11-25 (chủ dự án): A** — `before.rules.tmpl` [Q4] `-p tcp -m tcp --dport 443 ! --tcp-flags FIN,SYN,RST,ACK SYN -m owner ! --socket-exists -j DROP`; `harden-egress.sh --apply` nạp thử trong netns và dừng nếu `iptables -S` báo "incompatible".

Khuyến nghị: **A** (giữ nguyên các bảo đảm fail-closed và đóng cửa sổ đã kiểm ở T008); B chỉ chấp nhận nếu A không làm được
về cú pháp, và khi đó phải giới hạn `-p tcp --dport 443 -m cgroup … ` không được (gói không có socket) → B thực tế không thu hẹp
được về tailscaled. Chốt ở T013.

**Logtail (đo ở T009, SP2 D8)**: logtail **đã gửi thật** dù DNS hệ thống hỏng — mốc khi bật: **6 gói/120 s** tới
`199.165.136.0/24:443` (`log.tailscale.com`); journal có lúc báo `logtail: dial … lookup log.tailscale.com on 127.0.0.53 … timeout`
nhưng tailscaled vẫn kết nối được (cơ chế tra tên dự phòng của chính nó). Đã tắt bằng `TS_NO_LOGS_NO_SUPPORT=true` (drop-in
`20-soc-nologs.conf`, egress-check C18): sau khi tắt 0 gói (restart #2/#3) và 0 socket sau reboot.

**Q3 (ICMP echo của tailscaled) — giữ nguyên, CHƯA bật.** Lần này 0 dòng ICMP bị chặn (UDP hoạt động từ đầu). Tiêu chí bật:
(1) quan sát ≥ 2 lần `lab-up`/cắm NIC NAT có loạt `[UFW EGRESS BLOCK] PROTO=ICMP TYPE=8` tới IP thuộc DERP map, **và**
(2) mỗi lần trùng khung giờ với `netcheck: UDP is blocked, trying ICMP` **trực tiếp** (không phải logtail phát lại —
kiểm `client_time`), **và** (3) không có ICMP tới đích ngoài DERP map. Khi bật: DROP không log, giới hạn
`-m cgroup --path system.slice/tailscaled.service -p icmp --icmp-type echo-request`.

**Quan sát thêm** (đã xử lý ở T009 — xem mục Logtail ở trên): tailscaled tải log lên `log.tailscale.com` qua 443 (logtail, R3 cho phép); nội dung gồm
endpoint STUN (IP công khai của mạng host). Đề xuất cân nhắc `--no-logs-no-support` (`TS_NO_LOGS_NO_SUPPORT=true`) ở T012/T017
nếu nhóm không cần hỗ trợ từ Tailscale — ghi quyết định vào research R-14.


---

<!-- Nguồn gốc: docs/phu-luc/nghien-cuu-kha-thi.md -->

# SP2 — `tailscaled` kết nối khi không có DNS ra ngoài

**Task**: T009 · **Trạng thái**: ✅ **ĐẠT** (2026-11-24) — bằng chứng `evidence/SPIKE-SP2/20261124-1143/`

## Giả định cần kiểm (research R-18, SP1 §8.2)

DNS hệ thống của `wazuh01` **không** ra ngoài: systemd-resolved chỉ có `10.10.40.254` trên NIC mgmt (`fw01`, chưa dựng →
không trả lời), NIC NAT không có DNS, bộ lọc egress chặn mọi DNS ra NIC NAT. Tailscaled vẫn phải online (control + DERP)
nhờ DialPlan/DERP map đã lưu, IP dự phòng biên dịch sẵn và bootstrap DNS qua HTTPS 443 (R3). Không tiến trình nào khác
phân giải được tên ngoài.

## Tiêu chí (tasks.md T009 + yêu cầu 2026-11-24)

| # | Tiêu chí | Đạt khi |
|---|---|---|
| D1 | Online sau `systemctl restart tailscaled` (3 lần) | mỗi lần ≤ 120 s |
| D2 | Online sau `kill -9` (Restart=on-failure, 2 lần) | mỗi lần ≤ 120 s |
| D3 | Online sau reboot guest | ≤ 120 s từ lúc tailscaled active |
| D4 | Online sau khi cắm NIC NAT khi tailscaled đang `NoState`/"logged out" (boot lúc NIC ngắt — kịch bản `lab-up`) | ≤ 120 s |
| D5 | DNS ra ngoài bị chặn: `dig example.com` (stub), `@10.10.40.254`, `@192.168.111.2`, `@1.1.1.1` | đều thất bại |
| D6 | MagicDNS forwarder `100.100.100.100` **không** phân giải tên ngoài tailnet (nếu trả lời được = kênh DNS qua tailscaled) | `example.com` thất bại / SERVFAIL |
| D7 | MagicDNS phân giải tên của chính `<WAZUH_TAILNET_FQDN>` | trả `100.x` qua `tailscale0` |
| D8 | Logtail tắt: không có gói tới `log.tailscale.com` sau khi cài `20-soc-nologs.conf` | bộ đếm = 0, `ss` không thấy socket; C18 PASS |
| D9 | egress-check sau probe và sau reboot | 18/18 PASS |
| — | Phân giải tên thiết bị `tag:soar` | **để T006** (chưa có thiết bị) |

**Không đạt** (theo tasks.md T009): cho phép UDP/TCP 53 từ cgroup `system.slice/systemd-resolved.service` tới gateway VMnet8
và ghi rủi ro "kênh DNS" — **bắt buộc** chạy `/speckit-constitution` sửa nguyên tắc I trước (nhánh này cho một tiến trình khác
`tailscaled` ra ngoài). D6 không đạt → chặn `100.100.100.100` cho tên ngoài (cấu hình tailscale DNS / không đặt upstream) và
ghi rủi ro.

## Cách chạy

```powershell
.\scripts\host\wazuh01-t009.ps1      # mật khẩu sudo MỘT lần; ~10 phút (probe ~7 phút + reboot)
```

- Host phân giải `log.tailscale.com` (thông tin công khai) → dải `/24` để đếm gói; cắm NIC NAT (bộ lọc egress đã áp — không
  phải cửa sổ provisioning).
- VM (`tests/wazuh01/t009-probe.sh`, sudo): chờ online từ NoState (D4) → D5/D6 → mốc logtail 120 s (luật **chỉ đếm**, không
  `-j`) → cài drop-in `20-soc-nologs.conf` → 3× restart + 2× `kill -9` (D1/D2, đếm gói logtail mỗi lần) → D7 → egress-check.
- Reboot (`vmrun reset soft`, NIC NAT giữ trạng thái cắm) → `tests/wazuh01/t009-postboot.sh` (BatchMode; D3, D5–D8 qua `ss`,
  egress-check qua `sudo -n`).
- Luôn ngắt NIC NAT cuối, xác nhận carrier=0 qua SSH. Bằng chứng: `evidence/SPIKE-SP2/<ts>/` (che IP công khai).

## Quan sát trước khi chạy (2026-11-24, sau T010)

- Boot khi NIC NAT ngắt → tailscaled `BackendState=NoState`, health "You are logged out … register request … network is
  unreachable", thử lại định kỳ (`doLogin(regen=false)` — node key giữ nguyên). Đã sửa egress-check: với `--require-online`,
  chờ online **trước** khi đánh giá C16 (trước đây C16 FAIL oan ngay sau khi `lab-up` cắm NIC).
- `bootstrapDNS(derpX…)` được tailscaled thử khi không tra được `controlplane.tailscale.com` — đi qua HTTPS 443 tới DERP (R3).
- logtail có lúc tra `log.tailscale.com` qua DNS hệ thống (127.0.0.53) → timeout, nhưng **vẫn gửi được** (D8: 6 gói/120 s khi bật).

## Kết quả (2026-11-24 11:43–11:52Z) — ĐẠT

| # | Kết quả | Dòng bằng chứng (`t009-probe.txt` / `t009-postboot.txt`) |
|---|---|---|
| D1 restart ×3 | ✅ 15 s / 9 s / 11 s | `TÓM TẮT thời gian online: restart#1=15s restart#2=9s restart#3=11s …` |
| D2 kill -9 ×2 | ✅ 12 s / 14 s | `kill9#1=12s kill9#2=14s` |
| D3 reboot | ✅ ≤ 21 s từ lúc tailscaled active (≤ 37 s từ boot; cận trên — gồm thời gian host chờ SSH) | `37s từ boot, 21s từ lúc tailscaled active` |
| D4 cắm NIC khi NoState | ✅ **≤ 61 s** (cận trên, không đo chính xác): NIC cắm 11:43:22Z, probe bắt đầu 11:44:23Z đã thấy `Running Online=True` | `host-run.txt` + dòng 5 probe |
| D5 DNS ngoài | ✅ cả 4 thất bại | `communications error to 127.0.0.53 / 10.10.40.254 / 192.168.111.2 / 1.1.1.1 … timed out` |
| D6 100.100.100.100 tên ngoài | ✅ không phân giải | `dig @100.100.100.100 example.com` → `status: SERVFAIL` (trước và sau reboot) |
| D7 MagicDNS wazuh01 | ✅ | `<WAZUH_TAILNET_FQDN>. 5 IN A <WAZUH_TAILNET_IP>`; `resolvectl` → `-- link: tailscale0`; PTR `NOERROR`; tên không tồn tại → `NXDOMAIN` |
| D8 logtail tắt | ✅ | mốc logtail **bật: 6 gói/120 s** tới `199.165.136.0/24:443`; sau `TS_NO_LOGS_NO_SUPPORT=true` (journal `envknob: TS_NO_LOGS_NO_SUPPORT="true"`): restart #2, #3 = **0 gói**; sau reboot `ss` **0 socket**/60 s; 0 dòng JSON logtail phát lại |
| D9 egress-check | ✅ PASS (18 mục) sau probe và sau reboot | `### KẾT QUẢ: PASS` |
| — tên `tag:soar` | để T006 | — |

Giải thích hai điểm lệch trong số liệu:
- **restart #1 (đã bật nologs) đếm 7 gói** tới `log.tailscale.com`: `kern.log` cho thấy đó là **RST `LEN=40`** tới
  `199.165.136.100` lúc 11:46:31–:35 — kernel đóng **kết nối logtail cũ** của tiến trình trước khi bật nologs (cùng hiện
  tượng Q4, SP1 §8.6), bị [E1] chặn. Không phải upload mới.
- **kill -9: bộ đếm `n/a`** (lỗi script): luật đếm được chèn ngay sau `systemctl kill` khi unit còn báo active; sau đó systemd
  khởi động lại unit và `ExecStartPre` nạp lại chain → luật đếm bị xoá. Thời gian online vẫn đo đúng; logtail sau kill được
  phủ bởi restart #2/#3 (0 gói) và kiểm sau reboot (0 socket).

**Kết luận SP2: ĐẠT** — tailscaled online ≤ 21 s ở mọi kịch bản khi DNS hệ thống không ra ngoài (dùng DialPlan/DERP map đã
lưu và bootstrap DNS qua HTTPS 443 — R3); không tiến trình nào phân giải được tên ngoài (kể cả qua MagicDNS); logtail đã
tắt. **Không cần** nhánh dự phòng (mở DNS cho systemd-resolved) → constitution I giữ nguyên. Giới hạn: các kịch bản làm
hỏng giả định ở SP1 §8.2 (offline lâu, xoá state, nâng cấp tailscaled) vẫn còn — xử lý bằng cửa sổ egress có hạn giờ.

## DNS trong cửa sổ egress khi tailscaled online (câu hỏi 2026-11-24)

Câu hỏi: `resolvectl` thấy `100.100.100.100` trên `tailscale0` trong khi cửa sổ egress chỉ mở DNS tới `192.168.111.2` —
`apt-get update` trong cửa sổ có phân giải được tên không? **Có**, đã chứng minh ở T008:
`evidence/T008/20261124-1042/t008-probe.txt` bước 11 (10:44:51Z, tailscaled online — bước 10 `online sau 0s`):
`apt-get update` → `Fetched 29.1 MB in 9s`, exit 0.

Cơ chế (`resolvectl status`, 2026-11-24): `tailscale0` = **`-DefaultRoute`**, DNS Domain chỉ `<TS_TAILNET>` +
vùng PTR `~0.e.1.a.c.5.1.1.a.7.d.f.ip6.arpa` → systemd-resolved chỉ gửi tên **tailnet** tới `100.100.100.100`; tên khác
đi theo link `+DefaultRoute` (`ens32` → `10.10.40.254`, chưa tồn tại). `harden-egress.sh --open-apt` đặt DNS **riêng cho
link** `ens33` = gateway VMnet8 với routing domain `~.` (ưu tiên hơn mọi link `DefaultRoute`), `--close`/hết giờ
`resolvectl revert ens33` → đúng cách "systemd-resolved link-specific cho ens33, tự gỡ khi đóng"; không mở luật vĩnh viễn.

Rủi ro và kiểm soát:
- Bật **"Override local DNS"**/global nameservers trên Admin console → `tailscale0` nhận `~.`/`+DefaultRoute` → mọi tên ngoài
  đi qua tailscaled (kênh DNS) và tranh với DNS tạm của cửa sổ → thêm **egress-check C19** (tailscale0 phải `-DefaultRoute`,
  không có `~.`; đã thử nhánh sai). `configs/tailscale/tailnet-settings.md` ghi Override = tắt.
- Cấu hình `resolvectl` của cửa sổ là **runtime**: nếu networkd cấu hình lại `ens33` trong lúc cửa sổ mở (NIC NAT bị ngắt/cắm
  lại), DNS tạm có thể mất → apt báo `Temporary failure resolving` → `--close` rồi `--open-apt` lại. Ghi vào T032.


---

<!-- Nguồn gốc: docs/phu-luc/nghien-cuu-kha-thi.md -->

# SP3 — VMware Workstation chỉ có một mạng NAT (VMnet8)

**Task**: T001 · **Ngày**: 2026-11-24 · **Trạng thái**: ✅ ĐẠT
**Bằng chứng thô**: `evidence/SPIKE-SP3/20261124-0412/` (bản sao `vmnetnat.conf`, `vmnetdhcp.conf` đã che MAC
thành `XX:XX:XX:XX:XX:XX`)

## Giả định cần kiểm

VMware Workstation trên host chỉ cho **một** VMnet ở chế độ NAT (research R-19). Nếu đúng, giữ thiết kế
"VMnet8 dùng chung có kiểm soát": chỉ `wazuh01/ethernet1` khi lab chạy, VM khác chỉ dùng trong cửa sổ
provisioning lúc NIC kênh của `wazuh01` đang ngắt.

## Môi trường

| Mục | Giá trị |
|---|---|
| VMware Workstation | 17.6.4 build-24832109 |
| Dịch vụ | `VMware NAT Service` Running, `VMnetDHCP` Running |
| VMnet có subnet đã cấu hình | VMnet1 (host-only, `192.168.75.0/24`), VMnet8 (NAT, `192.168.111.0/24`) |
| VMnet2–VMnet5 | chưa cấu hình (sẽ tạo ở T002) |
| Host adapter | VMnet1 = `192.168.75.1`, VMnet8 = `192.168.111.1` |

## Kết quả phần tự động (chỉ đọc, không đổi cấu hình)

1. **`C:\ProgramData\VMware\vmnetnat.conf`** chỉ có **một** mục `[host]` với `device = vmnet8`, NAT gateway
   `ip = 192.168.111.2/24`. Tệp cấu hình của dịch vụ NAT chỉ mô tả một thiết bị → dấu hiệu mạnh rằng dịch vụ
   NAT chỉ phục vụ một VMnet.
2. **Registry `VMnetLib\VMnetConfig`**: chỉ `vmnet1` và `vmnet8` có `IPSubnetAddress`; không VMnet nào khác
   được gắn NAT.
3. **`vmnetdhcp.conf`** cho VMnet8:

   | Tham số | Giá trị |
   |---|---|
   | Subnet | `192.168.111.0/24` |
   | Gateway NAT | `192.168.111.2` |
   | Host | `192.168.111.1` |
   | Dải DHCP | `192.168.111.128` – `192.168.111.254` |
   | `default-lease-time` | 1800 s (dùng cho tiêu chí (e) của SP1: ≥ 2 × 1800 s = 60 phút) |

4. **Hệ quả cho C2 (IP tĩnh `${WAZUH_NAT_IFACE}`)**: dải tĩnh dùng được là `192.168.111.3` – `192.168.111.127`.
   Đề xuất `WAZUH_NAT_IP = 192.168.111.10/24`, `NAT_VMNET_GW = 192.168.111.2`,
   `NAT_VMNET_CIDR = 192.168.111.0/24` (ghi vào `.env` ở T003).

Phần tự động **chưa đủ** để kết luận: cần thử bật NAT cho VMnet thứ hai trong Virtual Network Editor (bước tay).

## Bước tay (người dùng)

1. Mở **VMware Workstation** → **Edit** → **Virtual Network Editor** → bấm **Change Settings** (cần quyền
   admin).
2. Bấm **Add Network…** → chọn **VMnet6** → **OK**.
3. Chọn VMnet6 trong danh sách, ở phần **VMnet Information** bấm chọn **NAT (shared host's IP address with VMs)**.
4. Quan sát và **chụp màn hình** một trong hai trường hợp:
   - (A) VMware không cho chọn NAT, hoặc báo lỗi/cảnh báo kiểu chỉ một mạng được dùng NAT, hoặc tự đổi VMnet8
     về chế độ khác → giả định **ĐÚNG**.
   - (B) VMware cho VMnet6 ở NAT trong khi VMnet8 vẫn là NAT → giả định **SAI**.
5. **KHÔNG bấm Apply/OK.** Bấm **Cancel** để huỷ, sau đó (nếu đã lỡ thêm VMnet6) chọn VMnet6 → **Remove
   Network** → **Cancel/OK** sao cho cấu hình quay về như trước. Mở lại Virtual Network Editor xác nhận VMnet8
   vẫn là NAT `192.168.111.0`.
6. Lưu ảnh vào `evidence/SPIKE-SP3/20261124-0412/` (ví dụ `vne-vmnet6-nat.png`, `vne-after-cancel.png`) và
   báo lại kết quả A hay B.

## Tiêu chí

- **Đạt** (A): chỉ VMnet8 được NAT → giữ R-19; không sửa thiết kế.
- **Không đạt** (B): cho phép nhiều NAT → theo task T001: tạo VMnet NAT riêng cho `wazuh01`, sửa research R-19,
  data-model §1 (`NAT egress`), `Get-VmxNics` trong `scripts/host/LabCommon.psm1`. (Theo chỉ đạo: dừng, báo cáo,
  không tự sửa.)

## Kết quả bước tay (2026-11-24, người dùng thực hiện)

- Thêm VMnet6 (Host-only, `192.168.133.0`) rồi chọn **NAT** → VMware báo lỗi:
  **"Cannot change network to NAT: Only one network can be set to NAT."**
  Ảnh: `evidence/SPIKE-SP3/20261124-0412/vne-only-one-nat.png`.
- Đã bấm **Cancel**; VMnet6 không còn trong danh sách. Kiểm lại sau đó: registry `VMnetConfig\vmnet8`
  `IPSubnetAddress = 192.168.111.0`, `vmnetnat.conf` `device = vmnet8`, `ip = 192.168.111.2/24`; `vmnet6` không có
  subnet → cấu hình host không đổi.

## Kết luận

**ĐẠT (trường hợp A)**: VMware Workstation 17.6.4 trên host chỉ cho **một** mạng NAT, và đó là VMnet8. Giữ
nguyên thiết kế research R-19 (VMnet8 là "mạng egress" dùng chung có kiểm soát: chỉ `wazuh01/ethernet1` khi
lab chạy; VM khác chỉ trong cửa sổ provisioning khi NIC kênh của `wazuh01` đang ngắt). Không cần sửa
research, data-model hay `LabCommon.psm1`.

## Ghi nhận cho task sau

- **T003 / C2**: `.env` → `NAT_VMNET_CIDR=192.168.111.0/24`, `NAT_VMNET_GW=192.168.111.2`, đề xuất
  `WAZUH_NAT_IP=192.168.111.10/24` (ngoài dải DHCP `.128–.254`, khác `.1` host và `.2` gateway).
- **T008 (SP1, tiêu chí e)**: `default-lease-time` = 1800 s → theo dõi `${WAZUH_NAT_IFACE}` ≥ 60 phút.
- **T043 (`lab-netcheck.ps1`, C2)**: nguồn đọc subnet thực tế đã xác định — registry
  `HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMnetLib\VMnetConfig\vmnet8\IPSubnetAddress`, `vmnetnat.conf` (`ip =`),
  `vmnetdhcp.conf` (`range`).
- **T002**: Virtual Network Editor có nút **Export…** — dùng để lưu cấu hình VMnet2–5 vào repo (đã thấy trong ảnh).
- Host có sẵn VMnet1 (host-only `192.168.75.0/24`, adapter `192.168.75.1`) của cài đặt mặc định; không thuộc
  lab, không VM lab nào được gắn vào VMnet1 (sẽ thêm kiểm tra này khi làm T043 nếu cần).


---

<!-- Nguồn gốc: docs/phu-luc/nghien-cuu-kha-thi.md -->

# SP4 — Tailnet, tag, auth key, ACL deny-all

**Task**: T004–T006 · **Trạng thái**: ⏳ T004, T005 xong (thiết bị thử `tag:soar` chưa nối); T006 chưa làm → chưa kết luận SP4

## Giới hạn gói miễn phí

Nguồn: Admin console → **Billing → Usage** của tailnet `<TS_TAILNET>` (không phải trang giá công khai)
· **Ngày đọc**: 2026-11-24 · Ảnh: `evidence/SPIKE-SP4/20261124-1700/pricing.png`

| Mục | Giá trị đọc được | Đủ cho đồ án? |
|---|---|---|
| Gói | Personal plan — Free | — |
| Seats (user) | **1 / 6** | ✅ còn 5 seat. Thành viên SOAR chỉ chiếm 1 seat **nếu** dùng tài khoản riêng trong tailnet này |
| User devices | **Unlimited** | ✅ |
| Tagged resources | **0 / 50** | ✅ cần 2: `wazuh01` (`tag:wazuh`) + máy SOAR (`tag:soar`) |
| ACL / tags / `tests` | dùng được trên gói Free (policy 3 khối `tests` đã Save thành công) | ✅ bắt buộc (constitution I) |
| Node sharing | **chưa ghi** — trang Billing không hiện; xem trang giá công khai `https://tailscale.com/pricing` khi làm T006 nếu cần nhánh dự phòng (a) | — |

Nhận xét: máy SOAR join bằng auth key `tag:soar` là **tagged resource** (không tốn seat của người dùng); chỉ
tốn seat nếu thành viên SOAR đăng nhập bằng tài khoản riêng vào tailnet này. Với 5 seat còn trống, nhánh
"Không đạt (a)" của T006 (thiếu chỗ) khó xảy ra.

## Kết quả T004 (2026-11-24)

- Tailnet `<TS_TAILNET>` **dùng lại từ dự án cũ**, đã dọn: thành viên cũ Suspended (nhãn "Suspended" thấy rõ
  trong `users-suspended.png`, chụp lại 2026-11-24), auth key Reusable cũ revoke, Machines trống
  (`evidence/T004/20261124-0943/{users-suspended,keys-clean,machines-empty}.png`).
- Policy `configs/tailscale/policy.hujson` (render từ `.env`) **Save thành công**, server chạy **3 khối `tests`
  PASS** (`acl-saved.png`, `acl-tests.png`). Không có SSH tests (`ssh: []`).
- MagicDNS bật; Manually approve new devices bật (Tailnet Lock vì vậy không bật được); key expiry 180 ngày
  (`dns.png`, `device-mgmt.png`). Chi tiết: `configs/tailscale/tailnet-settings.md`.
- Auth key `tag:wazuh` (single-use, pre-approved) và API token đã tạo, lưu trong `.env`
  (`keys-list-before-rotate.png` — chỉ hiện ID). Auth key `tag:soar` **chưa tạo**.
- Script kiểm policy qua API (`tailscale-policy-check` / `tests/host/tailscale-policy-drift.ps1`) **chưa có**
  → chưa đối chiếu policy đang chạy với repo bằng API; bằng chứng hiện tại là ảnh console. Viết script đó ở
  task drift check, chạy sau khi xoay vòng API token (R-T004-1).

## Sai lệch so với thiết kế và mục chờ

| # | Nội dung | Thiết kế | Thực tế | Xử lý |
|---|---|---|---|---|
| D1 | Hạn auth key `tag:wazuh` | ≤ 7 ngày | 90 ngày | ✅ đóng: key không được tạo lại, nhưng đã tiêu thụ lúc join T005 (API `invalid: true`) → không còn dùng được |
| D2 | Auth key `tag:soar` | tạo ở T004 | chưa tạo | Tạo khi nhóm SOAR sẵn sàng (theo runbook T004 bước d, 7 ngày, single-use, pre-approved) |
| D3 | `SOAR_WEBHOOK_PORT` | nhóm SOAR cung cấp | **8443 tạm thời** | ⏳ chờ nhóm SOAR xác nhận; đổi thì render lại + Save policy + ghi `docs/phu-luc/interface-tich-hop-soar.md` |
| D4 | Tailnet | tạo mới riêng cho đồ án | dùng lại tailnet cũ đã dọn | chấp nhận; 1/6 seat, Machines trống lúc bắt đầu |

## Rủi ro tồn đọng (chủ dự án chấp nhận 2026-11-24)

Auth key `tag:wazuh` và API token **từng lộ trong chat** khi chụp màn hình.

| ID | Rủi ro | Hành động xoay vòng | Hạn |
|---|---|---|---|
| R-T004-1 | API token 90 ngày bị lộ | Revoke token `k2gK8ZBuNg11CNTRL` → tạo mới → cập nhật `TS_API_TOKEN` trong `.env` + `tailnet-settings.md` | **Trước khi** chia sẻ repo hoặc nộp báo cáo |
| R-T004-2 | Auth key `tag:wazuh` pre-approved bị lộ: tới khi dùng, người có key thêm được thiết bị `tag:wazuh` không qua duyệt (tới được `tag:soar:8443`) | ✅ **Đóng 2026-11-24**: key single-use đã tiêu thụ lúc `wazuh01` join (API: `invalid: true`, `revoked: 2026-11-24T10:09:28Z`); API devices: tailnet chỉ có **1** thiết bị `wazuh01` mang `tag:wazuh` (`machines-wazuh01.png`). Trong khoảng tạo key (09:55:58Z) → tiêu thụ (10:09:28Z) không có thiết bị lạ | đã xong |

## Kết quả T005 (2026-11-24)

Chạy bằng `scripts/host/wazuh01-tailscale-window.ps1` → trong VM `scripts/wazuh01/tailscale-join.sh`
(auth key qua biến `LC_TSKEY` của SSH → stdin → `tailscale up --auth-key=file:/dev/stdin`; không in, không ghi đĩa,
không trên dòng lệnh). Bằng chứng: `evidence/T005/20261124-1008/{window.txt,t005-verify.txt,machines-wazuh01.png}`.

**Cửa sổ provisioning**: mở 10:08:47Z → đóng 10:09:42Z (**55 s**), join exit 0. ⚠️ Cửa sổ **không có egress
filter** (`ufw`/`harden-egress.sh` chưa có — T014): trong 55 s đó `wazuh01` ra Internet tự do qua VMnet8; DNS tạm
qua gateway VMnet8 (`resolvectl`, tự revert). Đóng cửa sổ kiểm bằng SSH qua NIC1: carrier `ens33` = 0, không
default route (không dùng `vmrun readVariable` — SP5).

| Tiêu chí | Kết quả | Dòng bằng chứng (`t005-verify.txt` trừ khi ghi khác) |
|---|---|---|
| Tag `tag:wazuh` | ✅ ĐẠT | `AdvertiseTags: ["tag:wazuh"]`; `Self.Tags: ['tag:wazuh']`; API devices: `tags: ['tag:wazuh']`, `authorized: True` |
| `ip_forward = 0` | ✅ ĐẠT | `net.ipv4.ip_forward = 0`; `net.ipv6.conf.all.forwarding = 0` |
| Không quảng bá route / exit node | ✅ ĐẠT | `AdvertiseRoutes: null`; `PrimaryRoutes: None`; API: `advertisedRoutes: None`, `enabledRoutes: None` |
| Không nhận route / không dùng exit node | ✅ ĐẠT | `RouteAll: false`; `ExitNodeID: ""`; `ExitNodeIP: ""`; bảng 52 chỉ có `100.100.100.100` và `fd7a:115c:a1e0::53` (DNS), không subnet |
| Không Tailscale SSH | ✅ ĐẠT | `RunSSH: false` |
| MagicDNS / accept-dns | ✅ ĐẠT | `CorpDNS: true`; `MagicDNSSuffix: <TS_TAILNET>`; `resolvectl query <WAZUH_TAILNET_FQDN>` → `<WAZUH_TAILNET_IP> -- link: tailscale0`; `tailscale0` DNS `100.100.100.100` |
| `tailscale status` | ✅ ĐẠT | `BackendState: Running`, `Self.Online: True`, `Peers: 0`; `<WAZUH_TAILNET_IP>  wazuh01  <WAZUH_TAILNET_FQDN>  linux` |
| Phiên bản | 1.104.7, `apt-mark hold` | `tailscale 1.104.7 hold ok installed` → `docs/phu-luc/phien-ban-va-tien-do.md` |
| Không chạy như operator | ✅ | `OperatorUser: null` |
| Auth key không còn trên VM | ✅ | đếm chuỗi `tskey-`: `~/.bash_history` 0, `ps` 0, `/proc/*/environ` 0, `/etc` (đọc được) 0, `journalctl -b` 0, `/var/log` 0, `/opt/soc-lab` 0 chuỗi dạng khoá; `/var/lib/tailscale` root-only không đọc được — `tailscaled` không lưu auth key và key đã `invalid` nên không còn giá trị |

Sau khi đóng cửa sổ: `Self.Online: False`, journal `tailscaled` chỉ còn các lần dial control thất bại → không
còn đường ra. API `lastSeen: 10:13:13Z` (sau giờ đóng) là lúc server ghi nhận phiên long-poll hết hạn, không phải
kết nối mới (carrier 0 suốt từ 10:09:42Z).

**Chưa làm của T005**: nối thiết bị thử `tag:soar` (chờ nhóm SOAR / auth key `tag:soar`, D2) → nghiệm thu
"`tailscale status` trên cả hai đầu" làm cùng T006.

## T006 — việc còn lại trước khi chạy được (cập nhật 2026-11-24, sau T007)

| # | Việc | Ai | Chặn T006? | Ghi chú |
|---|---|---|---|---|
| B1 | Tạo auth key `tag:soar` (single-use, pre-approved, 7 ngày) | chủ dự án (console) | **CHẶN** | runbook T004 bước (d); chỉ tạo khi thiết bị sẵn sàng để key không nằm chờ |
| B2 | Thiết bị thử `tag:soar` (máy nhóm SOAR hoặc laptop riêng) cài Tailscale, join bằng B1, online cùng lúc với `wazuh01` | nhóm SOAR / chủ dự án | **CHẶN** | cũng là phần còn thiếu của T005 ("`tailscale status` cả hai đầu") |
| B3 | Quyết định thứ tự: `wazuh01` phải online suốt T006 (NIC NAT kết nối 15–30 phút). Trước T008 = cửa sổ **không có egress filter** dài; sau T008 = có bộ lọc | chủ dự án | **quyết định** | khuyến nghị: làm T006 **sau T008** (đổi thứ tự SP4 → SP1 trong tasks.md) |
| B4 | Listener tạm trên `wazuh01`: 55000/9200 (python, không cần root), 22 (sshd sẵn có), 443/1514 (cần root) | chủ dự án (sudo) | có | nếu ufw đã bật: [T1] chỉ cho 55000/9200 vào → deny 22/443/1514 bị chặn ở **cả** ACL lẫn ufw (và K2: ts-input có thể bỏ qua ufw) — ghi cả hai lớp vào kết quả |
| B5 | Listener webhook `${SOAR_WEBHOOK_PORT}` (8443 **tạm** *(bản nháp cũ, đã đổi sang 443/HTTPS — 2026-11-28, xem `docs/phu-luc/interface-tich-hop-soar.md`)*) trên thiết bị `tag:soar` để thử luồng `tag:wazuh → tag:soar` | nhóm SOAR | có | xác nhận cổng (D3) trước; đổi cổng → render + Save policy |
| B6 | Script dò: `tests/wazuh01/acl-probe.sh` (phía wazuh01) + lệnh phía SOAR, ghi `evidence/SPIKE-SP4/<ts>/acl-probe.txt` | Claude | không (viết được ngay) | chưa viết |
| B7 | Giới hạn gói từ **trang giá công khai** (node sharing, tagged device có tính seat không) | chủ dự án | không | T006 yêu cầu; hiện chỉ có trang Billing |
| B8 | R-T004-1 xoay vòng API token | chủ dự án | không | trước khi chia sẻ repo/nộp báo cáo |

| B9 | Đo độ trễ + đường đi `tag:soar` ↔ `wazuh01`: `tailscale ping <peer>` (≥ 10 lần, ghi "via DERP(...)" hay "via <ip:port>" trực tiếp), `tailscale status` cột relay/direct, thời gian phản hồi API 55000 qua tailnet | Claude (script) + nhóm SOAR | không | T010 (SP1 §8.6): STUN **hoạt động** (`udp=true`, endpoint STUN tìm được, R1 cho qua 80 gói) → kỳ vọng có đường trực tiếp; DERP (TCP 443) là dự phòng. Con số "25 lần UDP is blocked" từng ghi là logtail phát lại của tiến trình trước (lúc NIC NAT ngắt), không phải trạng thái thật |

**T006 đang chặn ở B1 + B2** (cần thiết bị/khoá `tag:soar` — phụ thuộc bên ngoài), sau đó là quyết định B3.

## Kết quả T006

(chưa làm)

## Kết luận

(chưa kết luận — sau T006)


---

<!-- Nguồn gốc: docs/phu-luc/nghien-cuu-kha-thi.md -->

# SP5 — `vmrun` đọc trạng thái NIC khi VM đang chạy

**Task**: T010 · **Trạng thái**: ❌ **KHÔNG ĐẠT** (2026-11-24) → đã áp nhánh dự phòng: carrier qua SSH
**Bằng chứng**: `evidence/SPIKE-SP5/20261124-1110/` (`nic-state-table.md`, `host-run.txt`, `q-counters-observe.txt`,
`window-accuracy.txt`), `evidence/T010/20261124-1129/lab-netcheck-selftest.txt`

## Giả định cần kiểm (research R-20)

`vmrun -T ws readVariable <vmx> runtimeConfig ethernet1.startConnected` đổi giá trị theo
`connectNamedDevice` / `disconnectNamedDevice`, nên `Get-NicRuntimeConnected` trong
`scripts/host/LabCommon.psm1` đọc được trạng thái kết nối của NIC khi VM đang chạy.

## Quan sát sớm (trong T003, 2026-11-24 — chưa phải lần đo của T010)

Bằng chứng: `evidence/T003/20261124-0907/ip-route-nic2-toggle.txt`,
`evidence/T003/20261124-0907/after-rtc-reboot.txt` (VMware Workstation 17.6.4 build-24832109).

| Bước | Lệnh vmrun trước đó | carrier `ens33` trong guest (`ip -br link`) | `readVariable runtimeConfig ethernet1.startConnected` |
|---|---|---|---|
| 0 | (NIC ngắt từ lúc boot) | DOWN / NO-CARRIER | `FALSE` |
| 1 | `connectNamedDevice ethernet1` | UP | **`FALSE`** |
| 2 | `disconnectNamedDevice ethernet1` | DOWN / NO-CARRIER | `FALSE` |
| 3 | `connectNamedDevice ethernet1` | UP | **`FALSE`** |
| 4 | `disconnectNamedDevice ethernet1` | DOWN / NO-CARRIER | `FALSE` |
| sau reboot | — | DOWN / NO-CARRIER | `FALSE` |

→ Ở cả hai lần NIC đang kết nối (bước 1, 3), biến runtime vẫn `FALSE`: có vẻ nó phản ánh giá trị
`startConnected` lúc khởi động chứ không phải trạng thái kết nối hiện tại. Nếu T010 xác nhận, giả định R-20
**không đúng** và nhiều khả năng phải dùng phương án dự phòng của T010: hỏi carrier qua SSH
(`ip -br link show ${WAZUH_NAT_IFACE}`, biến `SSH_TARGET_<VM>`), dùng trong `tests/host/lab-netcheck.ps1`
thay cho `readVariable`.

Lưu ý an toàn: với kết quả trên, `Get-NicRuntimeConnected` hiện tại sẽ báo NIC NAT của VM khác là "ngắt"
ngay cả khi nó đang kết nối → `lab-netcheck.ps1` có thể PASS sai. Chưa dùng `lab-netcheck.ps1` làm bằng
chứng cô lập cho tới khi SP5 kết luận.

## Quan sát thêm (T008, 2026-11-24) — `vmrun reset soft` giữ trạng thái kết nối NIC

`evidence/T008/20261124-1042/host-run.txt`: NIC NAT đã được `connectNamedDevice` trước khi `vmrun reset <vmx> soft`;
sau reset SSH thấy `carrier=1`. Đây là hành vi đúng: `reset soft` chỉ khởi động lại **guest** trong cùng tiến trình
VM, trạng thái kết nối runtime của `ethernet1` được giữ; `ethernet1.startConnected = "FALSE"` chỉ áp dụng lúc **bật
nguồn**. Vì vậy **không** phải bằng chứng `startConnected` hỏng, và cũng không nói gì về `readVariable`.
Hệ quả vận hành: reboot guest (kể cả `sudo reboot` trong VM) **không** ngắt kênh — chỉ `disconnectNamedDevice` hoặc
tắt nguồn mới ngắt.

## Cách chạy T010 (chuẩn bị 2026-11-24)

```powershell
.\scripts\host\wazuh01-t010.ps1          # mật khẩu sudo MỘT lần (bước 0); ~15–20 phút, 3 lần tắt/bật VM
```

| Bước | Việc | Kỳ vọng |
|---|---|---|
| 0 | bootstrap (harden-egress mới + sudoers NOPASSWD `--status`); cửa sổ egress 1 phút tự đóng (NIC NAT ngắt) | `duration` ≈ 60 s (trước: 80 s) |
| 1 | VM chạy: 3 vòng `connectNamedDevice`/`disconnectNamedDevice`; mỗi lần đọc carrier (SSH) + `readVariable runtimeConfig ethernet1.{startConnected,connected,present}` | carrier 1/0 theo thao tác; xem biến nào (nếu có) đổi theo |
| 2 | NIC cắm → `stop soft` → `start`, `.vmx` `startConnected=FALSE` | carrier 0 |
| 3 | `stop soft` → `.vmx` `startConnected=TRUE` → `start`; giữ NIC NAT bật ≥ 5 phút → bộ đếm Q1/Q2, `[UFW EGRESS BLOCK]` gom nhóm (`tests/wazuh01/egress-block-summary.sh`), số lần netcheck "trying ICMP", egress-check | carrier 1; Q1/Q2 > 0 nếu tailscaled có dò |
| 4 | khôi phục `startConnected=FALSE` (power cycle) | carrier 0; `finally` luôn ngắt NIC + đảm bảo `.vmx` FALSE |

Bằng chứng: `evidence/SPIKE-SP5/<ts>/` (`nic-state-table.md`, `q-counters-observe.txt`, `window-accuracy.txt`, `host-run.txt`).

## Kết luận (T010, 2026-11-24)

| Câu hỏi | Kết luận | Bằng chứng (`nic-state-table.md`) |
|---|---|---|
| `readVariable runtimeConfig ethernet1.startConnected` phản ánh kết nối lúc chạy? | **Không** — trả **giá trị `.vmx` tĩnh** | dòng 1, 3, 5, 7: `connectNamedDevice` → carrier **1** nhưng readVariable **FALSE**; dòng 9–10 (`.vmx` TRUE) → TRUE |
| Biến khác (`ethernet1.connected`, `ethernet1.present`) | `connected` luôn **rỗng**; `present` luôn TRUE (chỉ nói NIC có trong cấu hình) | cả 11 dòng |
| Nguồn sự thật | **carrier trong guest** đọc qua SSH trên NIC mgmt (`/sys/class/net/<NAT>/carrier`) | đổi đúng 1/0 theo mọi thao tác |
| Power cycle (`stop soft` → `start`) | **tuân theo `.vmx` `startConnected`**: FALSE → carrier 0 (kể cả khi NIC đang cắm trước khi tắt), TRUE → carrier 1 | dòng 7→8 (1→0), 9 (1), 11 (0) |
| `reset soft` / reboot guest | **giữ** trạng thái kết nối đang có (T008) | `evidence/T008/20261124-1042/host-run.txt` |
| suspend/resume | **chưa thử — không tin cậy**; không dùng suspend trong vận hành lab | — |

Hệ quả (nhánh "Không đạt" của T010, đã làm):

- `LabCommon.psm1`: bỏ `Get-NicRuntimeConnected` (readVariable); thêm `Get-LabNicCarrier` (SSH BatchMode, timeout 10 s),
  `Get-LabVmSsh` (`WAZUH_SSH_TARGET` cho wazuh01; `SSH_TARGET_<VM>`/`SSH_KEY_<VM>` cho VM khác),
  `Get-LabVmNatIface` (`WAZUH_NAT_IFACE`; `NAT_IFACE_<VM>`). Không đọc được carrier → `$null` → người gọi coi là **đang
  kết nối** (an toàn).
- `tests/host/lab-netcheck.ps1`: VM đang chạy → carrier qua SSH (mục `nat-state-readable:<vm>/<nic>`, FAIL nếu không đọc
  được); VM tắt → `.vmx`; **mục riêng** `vmx-startConnected-false:<vm>/<nic>` (mọi NIC NAT phải FALSE); `one-nat-nic`;
  thêm `-Vms` (phạm vi khi lab chưa đủ VM) và `-EnvOverride` (chỉ cho test). readVariable không còn quyết định PASS/FAIL.
- `lab-up.ps1` (`Disconnect-Channel`) và `lab-provision.ps1 -Close`: sau `disconnectNamedDevice` xác nhận carrier = 0 qua
  SSH, cảnh báo đỏ nếu không xác nhận được. Không script nào còn dùng readVariable để quyết định.
- `.env` cần thêm cho VM sau này: `SSH_TARGET_WEB01`, `NAT_IFACE_WEB01`, `SSH_TARGET_KALI01`, `NAT_IFACE_KALI01` (T023,
  T025) — thiếu thì lab-netcheck FAIL `nat-state-readable` khi VM đó chạy (an toàn, không PASS sai).
- Self-test `tests/host/lab-netcheck-selftest.ps1` (không cần sudo, phạm vi wazuh01): **6/6 ĐẠT** — A cắm→PASS; B ngắt→FAIL
  `connected`; C SSH sai→FAIL `nat-state-readable` + coi là kết nối; D `.vmx` TRUE→FAIL `vmx-startConnected-false`;
  E Provision web01 + kênh cắm→FAIL `disconnected`; F kênh ngắt→PASS.

## Phụ: bộ đếm Q1/Q2 + log chặn khi NIC NAT bật từ boot (T010 bước 3, 330 s)

Xem SP1 §8.6 (Q1 = 13 gói, Q2 = 13 gói — quiet drop đã chứng minh bằng gói thật; 36 dòng `[UFW EGRESS BLOCK]` TCP 443 là gói
kết thúc kết nối của tailscaled). Cửa sổ egress 1 phút sau `AccuracySec=1s`: **61 s** (`window-accuracy.txt`; trước: 80 s).

## Đã làm (T010) — giữ lại để đối chiếu

- Chạy đủ 3 lần connect/disconnect theo T010, thử thêm biến khác (vd. `readVariable runtimeConfig
  ethernet1.connectionType`, `guestVar`, `vmrun getGuestIPAddress`) trước khi kết luận.
- **Power cycle**: với NIC đang cắm, `vmrun stop <vmx> soft` → `vmrun start <vmx> nogui` → đọc carrier qua SSH
  (kỳ vọng 0 vì `startConnected = FALSE`); so với `reset soft` (carrier giữ nguyên). Ghi cả hai vào bảng T010.
- Ghi kết luận Đạt/Không đạt và sửa đúng mục nêu trong T010.
