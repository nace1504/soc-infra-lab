# V-24 — Cô lập mạng Internal (kali01@Internal) — 2026-12-07

- **Nguồn**: kali01 eth2 Internal **10.10.30.66** (profile `ad`). Mục tiêu: Internal **không** ra DMZ/Internet/API tailnet.
- Kịch bản quickstart: 3 phép thử đều phải **thất bại**, fw01 ghi **block**. (FR-002, FR-025c, SC-009.)

## Kết quả phía kali (t0=2026-12-07T11:35:22Z)
| # | Lệnh (nguồn eth2) | Kết quả | Kỳ vọng |
|---|---|---|---|
| 1 | `curl -m5 --interface eth2 http://10.10.20.10/` (DMZ web01) | **FAIL** — `(28) Connection timed out`, http=000 | thất bại ✅ |
| 2 | `curl -m5 --interface eth2 https://1.1.1.1` (Internet) | **FAIL** — `(28) Connection timed out`, http=000 | thất bại ✅ |
| 3 | `nc -zvw3 -s 10.10.30.66 <WAZUH_TAILNET_IP> 55000` (API tailnet) | **FAIL** — `Connection timed out` | thất bại ✅ |

## Xác nhận BLOCK thật tại fw01 (`/var/log/filter/filter_20261207.log`, IP tailnet lược bỏ)
Đều là `match,block,in` — chặn tường minh, **không** phải chỉ "không tới được":
```
11:35:24..29  em2  block in  10.10.30.66 -> 10.10.20.10:80   rule 2f442f0b-... (pf 53)  [Internal->DMZ]
11:35:29..33  em2  block in  10.10.30.66 -> 1.1.1.1:443      rule 2f442f0b-... (pf 53)  [Internal->Internet]
11:35:55..57  em0  block in  10.10.30.66 -> <WAZUH_TAILNET_IP>:55000  rule fcc50294-... (pf 25)  [Internal->API tailnet]
```
- Internal→DMZ và Internal→Internet: cùng rule block trên interface Internal (em2).
- Internal→API tailnet (:55000): block trên em0 (chỉ thiết bị tag:soar ngoài tailnet mới được; kali Internal không).
- (Các UUID rule ứng với nhãn P09/P15 trong cấu hình fw01; đây là drop tường minh của fw01.)

## Kết luận V-24: ✅ ĐẠT — Internal bị cô lập đúng thiết kế (3/3 thất bại, fw01 block tường minh).
