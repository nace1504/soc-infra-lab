# S4 Active-Response lost-alert — điều tra, tái hiện & fix (2026-12-07)

Liên quan: `docs/phu-luc/nhat-ky-quyet-dinh.md` (2026-12-04, 2026-12-07), T109 trong `specs/001-soc-infra-lab/tasks.md`,
`docs/05-kiem-thu-danh-gia/ket-qua-kiem-thu.md` §S4.

## Nguyên nhân (xác nhận từ log THẬT trên wazuh01) — `01-rootcause-0312/`
Diễn tập D 2026-12-03: 4 alert Active Response (rule 651×2, 652×2) **được sinh ra** (có trong
`/var/ossec/logs/alerts/2026/Dec/ossec-alerts-03.json`) nhưng **chưa bao giờ được giao** tới webhook — **0 dòng**
cho cả 4 `alert_id` trong `/var/ossec/logs/integrations.log`.
- `integratord` giao tuần tự, mỗi alert ~12,5 s (lần 1 luôn TimeoutError 10 s + retry 200). Lúc 18:18:32Z nó mới giao
  tới alert sinh 17:18:34Z (**trễ ~60 phút**); 4 alert AR sinh 17:28–17:59Z nằm **sau** điểm đó trong hàng đợi.
- Dòng giao kế tiếp trong file là **2026-12-04 12:11Z** → cả backlog (gồm 4 alert AR) bị mất khi `wazuh-manager`
  bị restart nhiều lần (18:18–18:36Z) trong lúc chẩn đoán sai log_format.
- Cơ chế (đo trực tiếp phiên này): `wazuh-integratord` tail `alerts.json` qua một fd; khi restart, Wazuh **tạo lại**
  `alerts.json` (fd cũ thành `… (deleted)`) và integratord mở lại ở **cuối file** → phần chưa đọc mất.

## Fix
`scripts/wazuh01/safe-restart-manager.sh` — chỉ restart `wazuh-manager` khi hàng đợi integratord đã rỗng:
`lag_bytes = size(alerts.json) − pos đọc của integratord (/proc/<pid>/fdinfo/<fd>)` ≤ margin **và** `inflight=0`.
`scripts/wazuh01/configure.sh` gọi guard này thay cho `systemctl restart wazuh-manager` trần.

## Tái hiện & kiểm chứng — `02-repro-fix/`
> ⚠️ **SOAR thật không có trong phiên** (repo khác). Dùng **mock SOAR chậm** cục bộ (127.0.0.1:18443, `slow-mock.py`,
> delay 3 s/alert) để tái tạo đúng backlog tuần tự. Cơ chế mất/khắc phục **giống hệt**; chỉ khác nguồn độ trễ.
> `hook_url` được tạm trỏ sang mock và **đã khôi phục** về SOAR thật sau khi đo.

| Cycle | Restart | Tracked AR (651) alert_id | Generated | Delivered tới mock | Kết quả |
|---|---|---|---|---|---|
| B0-before-fix | `systemctl restart` trần | 1796632242.267937 | YES | 0 dòng | **LOST** |
| A1-after-fix | `safe-restart-manager.sh` | 1796632296.284343 | YES | 1 dòng | DELIVERED |
| A2-after-fix | `safe-restart-manager.sh` | 1796632388.300751 | YES | 1 dòng | DELIVERED |
| A3-after-fix | `safe-restart-manager.sh` | 1796632480.317159 | YES | 1 dòng | DELIVERED |

→ Trước fix: backlog + restart trần → AR 651 **mất**. Sau fix: trigger lại AR **3/3 tới đủ, 0 mất**.
`guard-refuse-test.txt`: khi còn tồn đọng, guard **từ chối** restart (exit 3), manager không bị restart.

Đối soát: `02-repro-fix/s4repro/SUMMARY.txt`, `cycle.log` từng cycle, `slow-mock-recv.jsonl` (bản ghi alert thực giao).

## Còn lại
- Deploy fix xuống VM qua `scripts/host/sync-to-wazuh01.ps1` (guard đã cài sẵn `/opt/soc-lab/scripts/wazuh01/`).
- Đo lại end-to-end với **SOAR thật** khi SOAR online (xác nhận 651/652 tới SOAR, không chỉ tới mock).
