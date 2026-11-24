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
- Host vẫn phải kết nối NIC NAT trong lúc mở (và ghi `docs/snapshots/wazuh01.md`); cửa sổ chỉ nới bộ lọc, không cắm NIC.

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

Khuyến nghị: **A** (giữ nguyên các bảo đảm fail-closed và đóng cửa sổ đã kiểm ở T008); B chỉ chấp nhận nếu A không làm được
về cú pháp, và khi đó phải giới hạn `-p tcp --dport 443 -m cgroup … ` không được (gói không có socket) → B thực tế không thu hẹp
được về tailscaled. Chốt ở T013.

**Đính chính logtail (sau T010, trước T009)**: journal tailscaled ghi `logtail: dial "log.tailscale.com:443" failed: dial tcp:
lookup log.tailscale.com on 127.0.0.53:53: … i/o timeout` → logtail tra tên bằng **DNS hệ thống** (đang hỏng) nên rất có thể
**chưa từng** tải được log lên; các dòng JSON `{"logtail":{"client_time"…}` trong syslog là tailscaled in lại bộ đệm log khi
upload thất bại. Nhận định "tailscaled tải log lên log.tailscale.com" ở trên **chưa được chứng minh** → T009 đo mốc bằng bộ
đếm gói tới dải IP của `log.tailscale.com`. Dù kết quả thế nào vẫn tắt logtail (`TS_NO_LOGS_NO_SUPPORT=true`, drop-in
`20-soc-nologs.conf`): nếu DNS hệ thống có lúc hoạt động (cửa sổ egress mở DNS) thì log — gồm IP công khai — sẽ được tải lên.

**Q3 (ICMP echo của tailscaled) — giữ nguyên, CHƯA bật.** Lần này 0 dòng ICMP bị chặn (UDP hoạt động từ đầu). Tiêu chí bật:
(1) quan sát ≥ 2 lần `lab-up`/cắm NIC NAT có loạt `[UFW EGRESS BLOCK] PROTO=ICMP TYPE=8` tới IP thuộc DERP map, **và**
(2) mỗi lần trùng khung giờ với `netcheck: UDP is blocked, trying ICMP` **trực tiếp** (không phải logtail phát lại —
kiểm `client_time`), **và** (3) không có ICMP tới đích ngoài DERP map. Khi bật: DROP không log, giới hạn
`-m cgroup --path system.slice/tailscaled.service -p icmp --icmp-type echo-request`.

**Quan sát thêm** (xem đính chính logtail ở trên — chưa chứng minh có upload thật): tailscaled cố tải log lên `log.tailscale.com` qua 443 (logtail, R3 cho phép nếu tra được tên); nội dung gồm
endpoint STUN (IP công khai của mạng host). Đề xuất cân nhắc `--no-logs-no-support` (`TS_NO_LOGS_NO_SUPPORT=true`) ở T012/T017
nếu nhóm không cần hỗ trợ từ Tailscale — ghi quyết định vào research R-14.
