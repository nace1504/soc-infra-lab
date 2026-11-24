# SP1 — Egress theo cgroup: chỉ `tailscaled` ra ngoài trên NIC NAT

**Task**: T007 (bản nháp) · T008 (áp + kiểm) · **Trạng thái**: ⏳ T007 xong (2026-11-24) — **chưa áp lên VM**, chưa kết luận SP1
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
| R2 | cgroup tailscaled, `udp --dport 3478` | STUN tới DERP khi magicsock rebind sang cổng nguồn khác |
| R3 | cgroup tailscaled, `tcp --dport 443` | control plane (Noise/HTTPS) + DERP relay (HTTPS) |
| R4/R5 | cgroup tailscaled, `-d ${NAT_VMNET_GW}` `udp/tcp --dport 53` | chỉ khi **chính** tailscaled gửi DNS; tên hệ thống đi qua systemd-resolved (cgroup khác) → vẫn chặn (SP2) |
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

  Ngắt NIC NAT trên host trước khi gỡ: `vmrun disconnectNamedDevice <vmx> ethernet1`. Snapshot trở về:
  `03-tailscale-joined` (trước ufw).

## 5. Rủi ro / cần xác minh ở T008

| # | Rủi ro | Kiểm / xử lý |
|---|---|---|
| K1 | Match cgroup nạp được nhưng **không khớp** gói thật (vd. socket tạo trước khi vào cgroup) | T008 (b): tailscaled online; counter R1/R3 tăng (`iptables -L ufw-soc-tailscaled-out -v`) |
| K2 | **tailscaled tự chèn chain `ts-input` vào INPUT** (netfilter mode mặc định) có `-i tailscale0 -j ACCEPT` → luật [T1] của ufw bị bỏ qua | T008: `sudo iptables -S INPUT`/`ts-input`. Nếu có → cân nhắc `tailscale up --netfilter-mode=off` (cần xác nhận không ảnh hưởng MagicDNS/route) và ghi contract. ACL tailnet vẫn là lớp chính |
| K3 | Control plane cần TCP 80 (thử 80 trước 443) | T008: join vẫn được khi 80 bị chặn; xem log `[UFW EGRESS BLOCK] ... DPT=80` — nếu join hỏng thì thêm R6 tcp 80 cho cgroup tailscaled (ghi lý do) |
| K4 | `ufw reload` flush chain → tailscaled bị chặn tới khi refresh | fail-closed, chấp nhận; harden-egress gọi refresh sau reload; egress-check `--check` |
| K5 | DNS: tailscaled phân giải qua systemd-resolved (bị chặn trên NIC NAT) | SP2 (T009) — dựa vào DialPlan/bootstrap DNS của tailscaled |
| K6 | `sshd` nghe `0.0.0.0` → cũng nghe trên IP tailnet | ACL chặn 22 (tests), [T1] chặn 22 (nếu K2 xử lý xong); đề xuất `ListenAddress 10.10.40.10` ở T014 |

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
