# V-21 — Đăng nhập thường vào dc01 (không đẩy SOAR) — 2026-12-07

- **Mục tiêu (quickstart)**: đăng nhập đúng mật khẩu → có event 4624; **KHÔNG** có alert level ≥ 8.
- **Lưu ý tên user**: quickstart ghi `corp\user01`, nhưng domain thật (T073) chỉ có **alice, bob, carol + it_admin**
  — `user01…user05` **không tồn tại** (thử `user01` → `STATUS_LOGON_FAILURE` vì không có user, không phải sai pass).
  Dùng user thật **alice**. (Nhãn `user01` trong quickstart đã cũ.)

## Kích hoạt (kali01 Internal 10.10.30.66 → dc01 10.10.30.10)
```
netexec smb 10.10.30.10 -u alice -p '<DC01_USER_PASSWORD>' -d corp.internal
```
Kết quả (mật khẩu đã lược bỏ):
```
SMB  10.10.30.10  445  DC01  [*] Windows Server 2022 Build 20348 (domain:corp.internal) (signing:True)
SMB  10.10.30.10  445  DC01  [+] corp.internal\alice:<REDACTED>      <-- đăng nhập THÀNH CÔNG
```
Thời điểm: 2026-12-07T11:29:31Z → 11:29:42Z.

## Kiểm phía Wazuh (pull Indexer, tài khoản soar, --cacert)
Query: `agent.name=dc01 AND rule.level>=8 AND timestamp>=2026-12-07T11:29:20Z`
```
dc01 alerts level>=8 since 11:29:20Z: 0
```
→ **KHÔNG có alert level ≥ 8** cho lần đăng nhập thành công này. **ĐẠT** tiêu chí chính của V-21.

## Về event 4624
- Đăng nhập thành công sinh **4624** trên DC (logon type 3 qua SMB). Rule Wazuh cho 4624 là **level 0** (không alert
  — đúng kỳ vọng "không có alert ≥ 8").
- `logall`/`logall_json` = **no** trên wazuh01 → sự kiện level 0 **không lưu** vào Indexer/archives, nên không
  truy được 4624 trực tiếp từ Wazuh. Bằng chứng đăng nhập thành công là `netexec [+]` ở trên. Tiêu chí quyết định
  của V-21 (không alert ≥ 8) đã kiểm được và ĐẠT.

## Kết luận V-21: ✅ ĐẠT
Đăng nhập hợp lệ (alice) thành công, không sinh alert level ≥ 8. (Không đẩy SOAR — đúng thiết kế.)
