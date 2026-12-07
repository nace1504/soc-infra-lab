# V-23 / S8 — Leo đặc quyền AD (net rpc) → rule 100305 + 100304 → SOAR thật — 2026-12-07

- **SOAR = THẬT (endpoint Quang)**, Quang theo dõi log trước khi trigger.
- **Kích hoạt** (kali01 Internal → dc01 10.10.30.10, dùng creds `it_admin` "bị lộ"):
  `S8_USER=it_admin S8_PASS=<DC01_S8_PASSWORD> DOMAIN=CORP bash scenarios.sh s8` lúc 2026-12-07T11:33:01Z.
  `net rpc user add soc_bd063301` → `net rpc group addmem "Domain Admins" soc_bd063301`.
  Kết quả kali: `Added user 'soc_bd063301'`; Domain Admins giờ gồm `Administrator, it_admin, soc_bd063301`.

## Phía Wazuh (pull Indexer, tài khoản soar, --cacert) — rule BẮN ĐÚNG KỲ VỌNG
4 alert level ≥ 8 trong cửa sổ (không FP):
```
11:33:02.877Z rule 60109 lvl 8  evt 4722  (account enabled)       target soc_bd063301 by it_admin
11:33:02.877Z rule 100305 lvl 10 evt 4720 S8 tạo user AD mới      target soc_bd063301 by it_admin
11:33:02.908Z rule 60110 lvl 8  evt 4738  (account changed)       target soc_bd063301 by it_admin
11:33:02.986Z rule 100304 lvl 12 evt 4728 S8 thêm Domain Admins   target "Domain Admins" by it_admin
```
- **100305 (level 10)** id `1796643182.2154600` — tạo user (4720).
- **100304 (level 12)** id `1796643182.2176663` — thêm vào **Domain Admins** (4728). `targetUserName=Domain Admins`
  khớp regex neo `^Domain Admins$` → **không FP** (chỉ nhóm tier-0 mới bắn level 12). 60109/60110 (lvl 8) là
  rule nền cho 4722/4738, **không** đẩy SOAR (< 10). (raw: `s8-alerts-indexer.json`.)

## Giao SOAR thật (integrations.log, URL lược bỏ)
```
2026/12/07 11:33:04 rule=100305 alert=1796643182.2154600 lần 1: HTTP 202 (477 ms) resp={... "ingress_id":"ing-9a8aa85291f04878","event_id":"1796643182.2154600","durable":true ...}
2026/12/07 11:33:05 rule=100304 alert=1796643182.2176663 lần 1: HTTP 202 (486 ms) resp={... "ingress_id":"ing-7b49cadaf63e4bb3","event_id":"1796643182.2176663","durable":true ...}
```
- Cả 2: **HTTP 202 ACCEPTED, durable:true**, SOAR echo `event_id == id`. Độ trễ ≈ 2–3 s mỗi alert.

## Đối chiếu hai phía
- ✅ **Phía Wazuh**: 100305 (lvl10) + 100304 (lvl12), 11:33:02Z, by it_admin.
- ✅ **Phía SOAR (giao)**: cả 2 HTTP 202, durable, ingress_id riêng, event_id khớp id.
- ⏳ **Xác nhận xử lý phía Quang (PROCESSED/ingress_id)**: **CHỜ Quang đối chiếu** — gửi Quang:
  - `event_id=1796643182.2154600` → `ingress_id=ing-9a8aa85291f04878` (100305, tạo user)
  - `event_id=1796643182.2176663` → `ingress_id=ing-7b49cadaf63e4bb3` (100304, Domain Admins, lv12)
  (Không tự suy ra trạng thái xử lý phía SOAR.)

## Dọn dẹp (chưa làm — chờ ý bạn)
S8 để lại user **`soc_bd063301`** đang enabled + trong **Domain Admins** (artefact test). Dọn trên dc01 (PowerShell admin):
`Remove-ADGroupMember "Domain Admins" -Members soc_bd063301 -Confirm:$false; Disable-ADAccount soc_bd063301`
(hoặc net rpc từ kali). Thao tác dọn sẽ sinh thêm alert 4729/60159 — để tránh nhiễu khi Quang đang theo dõi, chưa dọn tự động.

## Kết luận V-23: ✅ phát hiện (100305+100304) + giao SOAR ĐẠT; chờ Quang xác nhận đã nhận/xử lý.
