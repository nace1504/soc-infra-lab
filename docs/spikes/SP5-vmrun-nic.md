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
