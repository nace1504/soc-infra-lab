# V-22 / S7 — Brute force SMB vào dc01 → rule 100301 → SOAR thật — 2026-12-07

- **SOAR = THẬT (endpoint Quang)**, Quang theo dõi log trước khi trigger.
- **Kích hoạt** (kali01 Internal 10.10.30.66 → dc01 10.10.30.10):
  `ssh kali@10.10.10.66 "bash scenarios.sh s7"` lúc 2026-12-07T11:31:01Z — `netexec smb` 5 user × 5 pass
  (administrator/alice/bob/carol/svc_backup × Winter2026!/Password1/Welcome1/Spring2026!/Company123) → 25 lần
  đăng nhập SMB thất bại.

## Phía Wazuh (pull Indexer, tài khoản soar, --cacert) — rule BẮN ĐÚNG KỲ VỌNG
- **24× rule 60122** (event **4625** Logon Failure), `data.win.eventdata.ipAddress = 10.10.30.66` (IP nguồn kali).
  → **Giải toả nghi vấn trong rule 100300-ad.xml**: 4625 qua SMB **CÓ** populate `win.eventdata.ipAddress`, nên
  `same_field` gom đúng theo IP nguồn.
- **rule 100301 — level 10 — BẮN** lúc **2026-12-07T11:31:13.237Z**, evt 4625, ip 10.10.30.66:
  `S7 brute force AD: ≥8 lần đăng nhập thất bại (4625) từ cùng IP 10.10.30.66 trên dc01 trong 120 s`
  - alert id = `1796643073.1892083`
- (raw: `s7-alerts-indexer.json` — 64 alert dc01 trong cửa sổ; chỉ **1** alert level ≥ 10 = 100301, không FP.)

## Giao SOAR thật (integrations.log, URL lược bỏ)
```
2026/12/07 11:31:14 custom-socwebhook: rule=100301 alert=1796643073.1892083 lần 1: HTTP 202 (1065 ms) \
  resp={"status":"ACCEPTED","mode":"ASYNC_WORKER","delivery":"queued","ingress_id":"ing-503287fdee064291",\
  "event_id":"1796643073.1892083","durable":true,"queue_backend":"postgresql"}
```
- **HTTP 202 ACCEPTED, durable:true**, SOAR echo `event_id == id`, `ingress_id = ing-503287fdee064291`.
- Độ trễ 100301 → webhook ≈ **1 s** (sinh 11:31:13.237Z, giao 11:31:14Z).

## Đối chiếu hai phía
- ✅ **Phía Wazuh**: 100301 level 10, 11:31:13.237Z, ip 10.10.30.66.
- ✅ **Phía SOAR (giao)**: HTTP 202, durable, ingress_id=ing-503287fdee064291, event_id khớp id.
- ⏳ **Xác nhận xử lý phía Quang (PROCESSED/ingress_id)**: **CHỜ Quang đối chiếu** — gửi Quang:
  `event_id=1796643073.1892083` → `ingress_id=ing-503287fdee064291`, rule 100301, 2026-12-07T11:31:13.237Z.
  (Không tự suy ra trạng thái xử lý phía SOAR.)

## Kết luận V-22: ✅ phát hiện + giao SOAR ĐẠT; chờ Quang xác nhận đã nhận/xử lý.
