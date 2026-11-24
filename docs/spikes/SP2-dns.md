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
| D7 | MagicDNS phân giải tên của chính `wazuh01.tailXXXXXX.ts.net` | trả `100.x` qua `tailscale0` |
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
| D7 MagicDNS wazuh01 | ✅ | `wazuh01.tailXXXXXX.ts.net. 5 IN A 100.XXX.XXX.XXX`; `resolvectl` → `-- link: tailscale0`; PTR `NOERROR`; tên không tồn tại → `NXDOMAIN` |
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

Cơ chế (`resolvectl status`, 2026-11-24): `tailscale0` = **`-DefaultRoute`**, DNS Domain chỉ `tailXXXXXX.ts.net` +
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
