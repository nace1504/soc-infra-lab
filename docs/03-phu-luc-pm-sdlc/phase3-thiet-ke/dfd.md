# Data Flow Diagram (DFD)

**Vai trò tài liệu**: Security Architect / Data Architect. **Phạm vi**: luồng dữ liệu an ninh (log/alert/webhook),
không phải luồng nghiệp vụ (lab không có dữ liệu người dùng thật). Nguồn: `docs/01-ky-thuat/architecture.md` §4,
`docs/01-ky-thuat/design/HLD.md`, `docs/01-ky-thuat/decisions.md`.

## DFD mức 0 (ngữ cảnh)

```mermaid
flowchart LR
    attacker["kali01\n(nguồn tấn công mô phỏng)"]
    web["web01\nnginx+ModSecurity+DVWA"]
    dc["dc01\nWindows AD"]
    fw["fw01\nOPNsense (filterlog)"]
    wazuh["wazuh01\nWazuh manager+indexer+dashboard"]
    soar["SOAR (Quang)\nrepo SOC-AIsoar-HybridRAG"]
    analyst["Người vận hành\n(dashboard, GUI AR)"]

    attacker -->|"1. HTTP(S) payload tấn công"| web
    attacker -->|"2. traffic quét/bruteforce"| fw
    attacker -->|"3. SMB bruteforce (Internal)"| dc
    web -->|"4. access/error log + ModSecurity audit log"| wazuh
    fw -->|"5. filterlog (syslog, UUID rule)"| wazuh
    dc -->|"6. Windows Security Event (4625/4720/4728/4732/4756)"| wazuh
    wazuh -->|"7. alert (rule.level ≥ 10) qua HTTPS webhook, TLS CA riêng"| soar
    wazuh -->|"8. Active Response (firewall-drop/netsh) khi rule trong ADR-63"| web
    wazuh -->|"8b"| dc
    wazuh -->|"9. dashboard, truy vấn Indexer (9200)"| analyst
    soar -->|"10. lệnh Active Response qua API (ngưỡng/threshold)"| wazuh
```

## DFD mức 1 — luồng alert tới Active Response (chi tiết tại wazuh01)

```mermaid
flowchart TD
    A["Log nguồn\n(access/audit/filterlog/eventlog)"] --> B["Decoder\n(ar_log_json, pf, windows_security, ...)"]
    B --> C["Rule engine\n(100101–100305 + built-in)"]
    C -->|"level ≥ 10"| D["integratord\n(hàng đợi tuần tự, ~12.5s/alert)"]
    D --> E["custom-socwebhook.py\n(TLS, SAN check, không tắt verify)"]
    E --> F["SOAR /api/webhook/wazuh\n(HTTP 400 nếu body rỗng, 200 nếu hợp lệ)"]
    C -->|"rule ∈ SOAR_EDR_RULE_IDS\n(ADR-63: 100101/103/110/120/301)"| G["API Active Response\n(POST tới wazuh01)"]
    G --> H["execd → ossec-authd\nfirewall-drop (web01) / netsh (dc01)"]
    H --> I["active-responses.log\n(JSON, decoder ar_log_json)"]
    I --> C
```

**Điểm rủi ro đã ghi nhận trên luồng này** (không lặp lại chi tiết, xem `docs/01-ky-thuat/decisions.md` 2026-12-04 và
`docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/risk-register.md`):
- Hàng đợi `integratord` tuần tự → alert có thể mất nếu `wazuh-manager` restart giữa chừng (rủi ro vận hành
  chưa sửa code).
- R-INT-1: chưa xác minh SOAR có gọi lại Active Response thật qua webhook end-to-end (chỉ xác nhận HTTP 200
  tới nơi, chưa xác nhận IP bị chặn do SOAR chủ động ra lệnh).

## Không áp dụng

Lab không xử lý dữ liệu cá nhân thật của người dùng cuối (xem `docs/03-phu-luc-pm-sdlc/phase2-phan-tich-yeu-cau/security-requirements.md`
mục Nghị định 13/2023) nên không có DFD cho luồng dữ liệu nghiệp vụ/khách hàng.
