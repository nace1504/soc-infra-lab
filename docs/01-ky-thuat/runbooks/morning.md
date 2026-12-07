# Sáng nay — kết quả chạy qua đêm (2026-11-25 → 26, chế độ nhanh)

## Tóm tắt
**Mục tiêu đạt**: S1, S2, S4, S5, S6, S7, S8 mỗi kịch bản chạy 3 lần liên tiếp đều có alert Wazuh tới webhook (HMAC hợp lệ);
smoke cuối (profile web) S1/S2/S4/S5/S6 lại PASS. Pull API: user Indexer `soar` chỉ đọc.

| Hạng mục | Trạng thái |
|---|---|
| T018 snapshot wazuh01 `05-egress-hardened`, xoá 03 | XONG |
| T031–T034 Wazuh 4.14.11 (SAN tailnet, mật khẩu .env, ISM 30d, syslog fw01, Restart=always) | XONG |
| T038/T039/T063/T064 fw01 → Wazuh: S5 (100201), S6 (100202–100206) | XONG 3/3 |
| T046–T054 web01: Nginx :80 → Apache mod_security2 + CRS 3.3.2 + DVWA, agent; S1 (100101/100110), S2 (100103), S4 (100120) | XONG 3/3 |
| T084 webhook HMAC + retry; T085 mock (vì .env không có SOAR_WEBHOOK_URL thật) | XONG |
| T093 `docs/01-ky-thuat/interface/README.md` + `root-ca.pem`; user Indexer `soar` (đọc 200, ghi 403) | XONG |
| T070–T075 AD `corp.internal`: audit 4625/4720/4728/4732, agent dc01, users; S7 (100301), S8 (100304/100305) | XONG 3/3 |
| Smoke cuối | XONG (profile web 22:34Z; AD 3/3 lúc 22:24–22:33Z) |
| Bỏ qua (đúng phạm vi) | S3; mọi task DEFERRED trong tasks.md |

**VM đang bật**: fw01, wazuh01, web01, kali01 (profile `web`). dc01 tắt. RAM host rất thấp (~150 MB trống) — đóng bớt ứng dụng.
> **Thay đổi (2026-11-26)**: sau buổi sáng đã tắt lab và chụp `20-demo-ready` cho cả 5 VM. RAM khả dụng host 13,7 GB → chỉ một profile một lúc (`web` hoặc `ad`).

## Việc bạn làm sáng nay (theo thứ tự)
1. Khi nhóm SOAR có thiết bị `tag:soar` trên tailnet: điền `.env`
   `SOAR_WEBHOOK_URL=https://<SOAR_TAILNET_IP>/api/webhook/wazuh` (HTTPS, cổng 443 = `SOAR_WEBHOOK_PORT`),
   `SOAR_WEBHOOK_CA=configs/wazuh/soar-ca.pem` (CA của nhóm SOAR — kiểm SHA-256 trước khi dùng; `configure.sh` cài vào
   `/var/ossec/etc/soar-webhook-ca.pem`), `SOAR_WEBHOOK_MOCK=0`, rồi:
   > **Thay đổi (2026-11-28)**: bản cũ ghi `http://<IP tailnet SOAR>:<SOAR_WEBHOOK_PORT>/<path>`; nay chỉ `https://` (mock
   > `http://127.0.0.1` là ngoại lệ duy nhất). **Đã làm 2026-11-28**: webhook thật trỏ SOAR. Kiểm (không `-k`):
   > `sudo curl -m5 --cacert /var/ossec/etc/soar-webhook-ca.pem -X POST -d '{}' https://<SOAR_TAILNET_IP>/api/webhook/wazuh` → 400.
   ```powershell
   .\scripts\host\sync-to-wazuh01.ps1 -RunRoot t034-run.sh -SudoFromEnv WAZUH01_SUDO_PASSWORD
   ```
   ~~(NIC NAT của wazuh01 phải nối để webhook/pull qua tailnet chạy: `vmrun -T ws connectNamedDevice D:\VMs\soc-lab\wazuh01\wazuh01.vmx ethernet1`.)~~
   **Không còn cần nối NAT thủ công** (2026-11-28): NIC tự nối khi bật, và `sync-to-wazuh01.ps1` ngắt NIC trong lúc chạy rồi
   **trả về trạng thái cũ** khi xong (trước 2026-11-28 script để ngắt luôn).
   > **Thay đổi (2026-11-27)**: không cần bước này nữa — `wazuh01/ethernet1` **tự nối khi bật** (`startConnected = "TRUE"`, ngoại lệ có chủ đích cho chế độ ổn định); kiểm `ssh nguyen@10.10.40.10 'sudo -n /opt/soc-lab/tests/wazuh01/egress-check.sh'`. Chỉ ngắt tay khi mở cửa sổ provisioning VM khác (`vmrun -T ws disconnectNamedDevice <wazuh01.vmx> ethernet1`).
2. Giao cho nhóm SOAR qua kênh riêng: `SOAR_API_PASSWORD` (user `soar`), `SOAR_WEBHOOK_SECRET`, `WAZUH_TAILNET_FQDN`; tài liệu `docs/01-ky-thuat/interface/README.md`.
3. Chạy lại một kịch bản (ví dụ S1) — Git Bash:
   ```bash
   ssh -i ~/.ssh/soc-lab_ed25519 kali@10.10.10.66 "bash scenarios.sh s1"
   ssh -i ~/.ssh/soc-lab_ed25519 nguyen@10.10.40.10 "tail -3 /var/log/soc-webhook-mock/alerts.jsonl"   # chỉ khi SOAR_WEBHOOK_MOCK=1
   # webhook thật (2026-11-28): sudo grep custom-socwebhook /var/ossec/logs/integrations.log | tail
   ```
   Profile AD (S7/S8): tắt web01, bật dc01, chạy `lab-up.ps1 -ProfileName ad` (tự `nmcli connection up lab-vmnet4` trên kali).
   Không đổi `.vmx` kali01 (từ 2026-11-30 **dual-homed**: `eth0` VMnet2 `10.10.10.66` luôn bật; `eth2` VMnet4 `10.10.30.66`
   **chỉ bật ở profile ad**; `ip_forward=0`); SSH kali vẫn `kali@10.10.10.66`. Profile `web` → lab-up tắt `lab-vmnet4`.
   S8 cần `S8_USER=it_admin S8_PASS=<DC01_S8_PASSWORD>`.
4. Khi tắt lab: chụp snapshot sau cùng cho từng VM (đang tắt, không RAM).

## Ghi chú kỹ thuật
- Snapshot mới: web01 `pre-T046`, kali01 `pre-ad`, dc01 `pre-ad` (trước khi promote AD), wazuh01 `05-egress-hardened` (trước khi cài Wazuh).
- dc01 đồng hồ nhanh ~+5 s so với host (V-02 deferred); dc01 sinh nhiều gói ra ngoài bị chặn → đã giới hạn 100201 chỉ nguồn WAN.
- Không người: `tests/wazuh01/sudo-run.sh` (PowerShell 5.1 thêm BOM + CRLF khi pipe); web01 cửa sổ NAT phải giữ route SOC qua fw01.
- Rule Wazuh: `<srcip>!x</srcip>` không phải phủ định. Indexer: role `readall` reserved → role riêng `soar_read`.
- **Sau khi host ngủ** (2026-12-02): VMware tắt cứng mọi VM → bật lại bằng `lab-up.ps1`; kiểm giờ fw01 (NTP chỉ `.LOCL.`, không tự sửa): `ssh -i ~/.ssh/soc-lab_ed25519 root@10.10.40.254 date -u` so với host — lệch thì `ssh -i ~/.ssh/soc-lab_ed25519 root@10.10.40.254 "date -u -f %s $(date -u +%s)"` (Git Bash; chính xác ~1 s; bản canh đầu giây: `evidence/P3-fw01/20261125-1458/timesync.txt`). **Từ 2026-12-05 `lab-up.ps1` tự chỉnh giờ fw01** sau khi VM lên (bỏ qua nếu lệch < 5 s), nên bước thủ công này chỉ cần khi chạy ssh tay. wazuh01/web01/kali01 lấy giờ từ host khi boot nên đúng sẵn.
- Tắt wazuh01 bằng `sudo systemctl poweroff` (`vmrun stop soft` → halt không cắt nguồn).
