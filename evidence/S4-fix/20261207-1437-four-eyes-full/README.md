# S4 Active Response — Four-Eyes END-TO-END THẬT (block → unblock) — 2026-12-07

**Kết luận: ✅ Four-Eyes hoạt động THẬT, không chỉ dừng ở quyết định.** SOAR (Quang), sau khi L2 duyệt,
**tự gọi lệnh AR thật** xuống Wazuh API :55000 → `firewall-drop` chặn IP tấn công trên web01 bằng **iptables
thật**, sinh **651**; hết **timeout 900 s** tự gỡ chặn, sinh **652**. Claude **KHÔNG** mô phỏng gọi API — chỉ
trigger S4 và quan sát. Lệnh chặn do **SOAR của Quang** phát.

## Bối cảnh
- profile `web`; web01 (agent 001) **Active**; SOAR thật (endpoint Quang); Quang duyệt Four-Eyes (L2).
- Trigger (kali 10.10.10.66): `bash scenarios.sh s4` lúc 2026-12-07T14:36:54Z (hydra brute force /login.php).
- (Lần trigger 14:28 trước đó Quang báo "trục trặc" phía SOAR, không ra lệnh AR — bỏ; lần 14:36 mới thành công.)

## Dòng thời gian (hai phía)
| Thời điểm (UTC) | Sự kiện | Phía | Bằng chứng |
|---|---|---|---|
| 14:36:57.195 | **Detection 100120** srcip 10.10.10.66 (brute force S4) | Wazuh | alert id `1796654217.6981921` |
| 14:36:58 | 100120 → SOAR | giao | integrations.log HTTP **202** |
| *(giữa)* | **Quang: L2 duyệt Four-Eyes → SOAR gọi `PUT /active-response` thật** | SOAR | *(phía Quang)* |
| 14:37:55 | web01 `firewall-drop` **command=add** (+ check_keys + continue) | web01 | active-responses.log |
| 14:37:55 | **iptables THẬT áp**: `-A INPUT -s 10.10.10.66/32 -j DROP` + `-A FORWARD -s 10.10.10.66/32 -j DROP` | web01 | iptables -S (IPT66: 0→2) |
| 14:37:57.200 | **651 "Host Blocked by firewall-drop"** srcip 10.10.10.66, cmd=add | Wazuh | alert id `1796654277.7167030` |
| 14:38:26 | 651 → SOAR | giao | integrations.log HTTP **202** |
| 14:52:56 | web01 `firewall-drop` **command=delete** (hết timeout 900 s) | web01 | active-responses.log |
| 14:52:56 | **iptables THẬT gỡ**: DROP 10.10.10.66 biến mất (IPT66: 2→0) | web01 | iptables -S trống |
| 14:52:57.606 | **652 "Host Unblocked by firewall-drop"** srcip 10.10.10.66, cmd=delete | Wazuh | alert id `1796655177.7596962` |
| 14:53:00 | 652 → SOAR | giao | integrations.log HTTP **202** |

## Kiểm chứng timeout
- Block (add) 14:37:55 → Unblock (delete) 14:52:56 = **900 s (15 phút)** — **đúng** `<active-response><timeout>900</timeout>`.
- 651 alert 14:37:57 → 652 alert 14:52:57 = **900 s**. Khớp.

## Hai phía
- **Wazuh/web01 (Claude quan sát)**: iptables thật áp rồi gỡ; active-responses.log add→delete; alert 651→652;
  cả 100120/651/652 giao SOAR **HTTP 202**. (Xem `web01-ar-iptables.txt`, `wazuh01-alerts-delivery.txt`,
  `poll-block-detect.txt`, `poll-unblock-detect.txt`.)
- **SOAR (Quang)**: chính SOAR của Quang phát lệnh AR sau khi L2 duyệt (nếu không có xác nhận này thì 651 không
  thể xuất hiện — Claude không gọi API). Đề nghị Quang đối chiếu ingress/PROCESSED cho:
  - 651 `event_id=1796654277.7167030`
  - 652 `event_id=1796655177.7596962`

## Ghi chú
- Claude tuyệt đối **không** gọi `PUT /active-response`; chỉ trigger S4 (attack) + quan sát 3 nguồn (poll ~12 s).
- Lệnh AR xuống web01 ~58 s sau detection (14:36:57 → 14:37:55) — gồm thời gian Quang duyệt Four-Eyes + SOAR gọi API.
