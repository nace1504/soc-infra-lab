# SP2 — `tailscaled` kết nối khi không có DNS ra ngoài

**Task**: T009 · **Trạng thái**: ⏳ script đã chuẩn bị (2026-11-24), **chưa chạy** — chưa kết luận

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
- logtail tra `log.tailscale.com` qua DNS hệ thống (127.0.0.53) → timeout (xem SP1 §8.6, đính chính logtail).

## Kết quả

(chưa chạy)
