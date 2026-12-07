# Rủi ro & giới hạn của đồ án — SOC infra lab

> Tài liệu này nêu **giới hạn ở mức đồ án tốt nghiệp** để hội đồng hiểu đúng phạm vi thật: cái gì **không
> làm / bị cắt / có giới hạn**, và vì sao. Đây **không** phải nơi phân tích rủi ro bảo mật chi tiết — phần đó
> ở [`docs/01-ky-thuat/threat-model.md`](threat-model.md); ở đây chỉ **tham chiếu lại bằng ID** (vd `R-AR1`). Trạng thái
> kiểm thử từng kịch bản ở [`docs/01-ky-thuat/test-plan.md`](test-plan.md); danh mục cắt giảm kỹ thuật ở
> [`docs/01-ky-thuat/architecture.md`](architecture.md) §7.

---

## 1. Giới hạn phạm vi (scope cuts)

Ngày **2026-11-26** dự án chuyển sang **"chế độ nhanh tối giản"** vì thời hạn đồ án, ưu tiên một hệ thống
end-to-end chạy được cho nhóm SOAR/AI (`docs/01-ky-thuat/decisions.md` 2026-11-26). Hệ quả:

- **Bỏ kịch bản S3 (command injection)**: danh mục còn **7 kịch bản** (S1, S2, S4–S8). WAF do đó **không** có
  rule Wazuh cho command injection / path traversal. *(Nguồn: `docs/01-ky-thuat/decisions.md` 2026-11-26; đã nêu ở
  `architecture.md` §7.)*
- **Các phần DEFERRED chính thức** (ghi trong `specs/001-soc-infra-lab/spec.md` và `architecture.md` §7 — liệt
  kê lại ngắn, **không** chép chi tiết):
  - WAF: dùng OWASP CRS 3.3.2 **mặc định**, **không** tinh chỉnh, **không** chế độ detect-only, **không** kiểm
    fail-closed (T056/T058/T059, V-04/V-08).
  - AD: audit gọn 4625/4720/4728/4732, **bỏ Sysmon**, **bỏ** cảnh báo khoá tài khoản 4740 (T074/T076, V-21/V-22).
  - Kênh tích hợp: ACL tailnet quản lý **tay**, **chưa** tự áp + tự kiểm/drift (T006/T078/T079/T080).
  - Pull: một tài khoản `soar` dùng chung (chỉ đọc), **không** RBAC pull, **không** audit log Indexer
    (T081/T082/T083).
  - Quan sát: dùng dashboard Wazuh mặc định, **chưa** dựng dashboard "SOC Lab" riêng (T060).
  - Thời gian: **chưa** đồng bộ chrony/NTP hoàn chỉnh mọi VM (T037/T102/T108).
  - Nghiệm thu: **chỉ smoke test**, không làm bộ tài liệu/bằng chứng chính thức đầy đủ (T062/T069/T077); nhiều
    chỉ tiêu SC-0xx (≥ 95%, < 60 s…) **chưa** đo chính thức.

> Ý nghĩa cho hội đồng: hệ thống chứng minh **được chuỗi phát hiện + kênh tích hợp**, nhưng nhiều hạng mục
> "nâng cao" (tinh chỉnh WAF, dashboard riêng, tự động hoá kiểm thử) **có chủ đích để lại** chứ không phải bỏ sót.

## 2. Giới hạn môi trường lab (so với hệ thống thật)

- **Máy ảo thay vì phần cứng thật**: toàn bộ 5 VM chạy trên **một host VMware Workstation**. Ràng buộc RAM
  khiến **chỉ chạy một profile một lúc** (`web` hoặc `ad`, `docs/01-ky-thuat/test-plan.md` §0.1) → **không thể** demo đồng
  thời tấn công web (web01) và tấn công AD (dc01).
- **"Internet" là WAN-sim, không phải Internet thật**: vùng WAN-sim là dải RFC1918 `10.10.10.0/24` do fw01 mô
  phỏng. Hệ quả cụ thể: **không có NTP ngoài thật** → fw01 chỉ có refclock `.LOCL.`, **không tự sửa được lệch
  giờ** sau khi host ngủ (→ `threat-model.md` **R-OPS1**). Lab **cố ý không ra Internet thật** (constitution
  nguyên tắc I) nên không kiểm được hành vi với hạ tầng/threat-intel bên ngoài.
- **Lưu lượng là giả lập, không phải lưu lượng thật**: tấn công do `tests/kali01/scenarios.sh` sinh ra theo
  kịch bản cố định (payload, số lần, thời điểm). **Không** có traffic nền người dùng thật, **không** có nhiễu
  thật → tỉ lệ phát hiện/độ ồn alert trong lab **không** phản ánh môi trường production.
- **Dữ liệu AD là dữ liệu test**: domain `corp.internal`, 3 user mẫu + `it_admin`, mật khẩu test trong
  `scenarios.sh` (không phải bí mật thật). S8 thao tác trên user test `soc_bd*` → không đại diện cho một AD
  thật có quy mô, GPO, phân quyền phức tạp.
- **WAF nằm trong Apache phục vụ DVWA** (Ubuntu 22.04 không có ModSecurity cho Nginx) → mô hình chặn khác với
  một WAF đứng trước độc lập.

## 3. Giới hạn về bằng chứng / kiểm thử

Chi tiết trạng thái từng kịch bản ở bảng tổng hợp `docs/01-ky-thuat/test-plan.md`. Các giới hạn **ý nghĩa** (không chép bảng):

- **Active Response mới ở mức API / dry-run**: cơ chế `firewall-drop` (web01) và `netsh` (dc01) đã chạy được khi
  **gọi API trực tiếp**, nhưng **chưa** có buổi diễn tập AR hoàn chỉnh qua luồng SOAR với **IP tấn công thật**
  (→ `test-plan.md` S1/S2/S4/S7, mục AR). Lần diễn tập gần nhất ("D", 03/12) đã kích hoạt AR thật nhưng **alert
  kết quả bị mất, không tới SOAR** (→ `threat-model.md` **R-AR3**).
- **Chưa có diễn tập Four-Eyes nào**: không kịch bản nào được chạy qua luồng phê duyệt con người, vì luồng đó
  **ở phía SOAR** (→ **R-AR2**); hạ tầng chỉ cung cấp API.
- **S7/S8 thiếu log thô**: smoke 3/3 của S7/S8 **chỉ ghi trong `docs/`** (morning.md, snapshots), **không** có
  file `evidence/raw/s7-*/s8-*` để đối chiếu số liệu như S1–S6. S8 **chưa** có bằng chứng alert tới **SOAR thật**.
- **S6 chưa phủ hết ma trận**: chỉ quan sát 100202/100203 (nguồn WAN); **chưa test** 100204–100206 (nguồn
  DMZ/Internal).
- **Vì sao chưa đủ**: (a) **thời gian** đồ án ngắn (§4); (b) **phụ thuộc đội SOAR** — webhook/AR/Four-Eyes cần
  thiết bị `tag:soar` online và đội SOAR phối hợp, nằm ngoài tầm kiểm soát của phần hạ tầng.

## 4. Giới hạn về con người / thời gian

- **Một người làm phần hạ tầng**, trong khoảng **có commit thật** chỉ **12 ngày** (24/11 → 05/12/2026),
  **118 commit** (`docs/01-ky-thuat/weekly-report.md`; chốt tại commit `6f5c13f` — các commit tài liệu nộp bài sau đó, gồm
  chính các file docs/ này, không nằm trong đếm này; xem `git log --oneline` để biết tổng số hiện tại).
- **Phân bố rất lệch**: Tuần 2 (26–27/11) **54 commit** — dồn vào **một đợt "chế độ nhanh" xuyên đêm** đưa toàn
  bộ chuỗi end-to-end lên chạy; các giai đoạn sau thưa dần (T3 9, T4 8, **T5 chỉ 1**, T6 9). Việc dồn vào một
  đợt ngắn là lý do trực tiếp của phạm vi tối giản ở §1.
- **Thời gian mất vì sự cố môi trường**: host ngủ (Modern Standby) nhiều lần làm **tắt cứng VM** và **lệch giờ
  fw01** (02/12: lệch **−20,57 giờ**; trước đó −2401 s) → Tuần 5 gần như chỉ ghi nhận sự cố, không tiến triển
  tính năng (`weekly-report.md` Tuần 5).

> Ý nghĩa: phạm vi và độ sâu kiểm thử phản ánh **nguồn lực một người / thời gian ngắn**, không phải giới hạn
> của thiết kế.

## 5. Rủi ro còn tồn đọng chưa xử lý

Liệt kê ngắn, chi tiết + biện pháp xem `docs/01-ky-thuat/threat-model.md` (cùng ID):

- **R-AR1** — RBAC Wazuh không khoá được theo tên lệnh AR (chưa có cách ép mức lệnh).
- **R-AR2** — Four-Eyes do SOAR enforce; hạ tầng không kiểm chứng được một lệnh AR đã-duyệt hay chưa.
- **R-AR3** — nghẽn hàng đợi `integratord` + mất alert khi restart manager (**chưa vá code**).
- **R-AR4** — chặn nhầm cả dải → tự cô lập; danh sách "không chặn" là của SOAR (không có trong repo).
- **R-AR5** — nghi vấn trùng lặp alert do timeout + retry (**chưa xác minh**).
- **R-OPS1** — lệch giờ fw01 sau host ngủ (chỉ resync tự động khi `lab-up`, chưa có NTP đầy đủ).
- **R-OPS2** — bài học quy trình: đã áp fix log_format theo chẩn đoán sai rồi phải đính chính.
- **R-DC-1** — user `soc_bd*` có thể sót trong Domain Admins nếu quên bước dọn thủ công sau S8.
- **R-NET-1** — ACL tailnet chưa tự áp + tự kiểm/drift.
- **R-WAF-1** — WAF CRS mặc định, chưa kiểm fail-closed / detect-only.
- **R-WAF-2** — **False positive rule 100103 (XSS) khi chạy thuần S1 (SQLi)** — *đã VÁ 2026-12-06 (deploy
  17:21Z), có bằng chứng hồi quy*. Bản gốc `100103` dùng `<match>XSS</match>` (khớp chuỗi con "XSS" trên toàn
  dòng ModSecurity) nên bắn cả khi không có XSS: 34/37 alert trong một lượt S1 khớp `XSS=0` ở dòng điểm anomaly
  CRS 980130 hoặc chữ "XSS" trong payload sqlmap echo ở `[data]`; chỉ 3/37 là XSS thật (CRS 941xxx). Vì 100103
  ∈ `SOAR_EDR_RULE_IDS` (ADR-63), FP này còn có thể kích hoạt Active Response SAI. **Đã vá**: đổi sang
  `<match>id "941</match>` (chỉ khớp khi CRS bắn rule category 941xxx). **Hồi quy thật** (bằng chứng
  `evidence/raw/s1-s2-crossfire-root-cause-20261206.txt`): S1 100103 giảm **37 → 3** (cả 3 là XSS thật, `[id
  "941..."]`), 100101 **23 → 23** không đổi (không có FP, giữ nguyên), S2 (XSS thật) vẫn bắn **20** alert 100103
  đúng. 100101 đã xác nhận đủ chặt (`<match>SQL Injection</match>` không khớp dòng 980130 vốn viết tắt "SQLI=")
  nên không sửa.
- **R-WAF-3** — **False positive rule 100304 (thêm vào nhóm đặc quyền) do regex không anchor** — *đã VÁ
  2026-12-07 (deploy 17:55Z), có bằng chứng hồi quy*. Bản gốc field `win.eventdata.targetUserName` =
  `...|Administrators|...` **không** anchor `^$` → "Administrators" khớp **chuỗi con** → bắn level 12 cho mọi
  nhóm "* Administrators". Đã chứng minh FP thật trên builtin **Hyper-V Administrators** (4732, SID
  `S-1-5-32-578`) và nhóm custom "Backup Administrators" (4728). (Không ảnh hưởng Active Response: 100304
  **không** thuộc `SOAR_EDR_RULE_IDS`; tác động là nhiễu SIEM + sai phân loại.) **Đã vá**: anchor từng tên —
  `^Domain Admins$|^Enterprise Admins$|^Administrators$|^Schema Admins$` (os_regex không hỗ trợ nhóm `()`, nên
  anchor lặp theo từng nhánh như field `eventID`). **Hồi quy thật 4 case** (bằng chứng
  `evidence/raw/s8-privgroup-audit-20261207.txt`): Domain Admins **vẫn bắn** (TP), Hyper-V Administrators +
  Backup Administrators **hết bắn** (FP đã loại), Backup Operators **vẫn không bắn** (negative). **Cải tiến
  tương lai (chưa làm)**: neo theo `targetSid` well-known (Domain Admins -512, Enterprise Admins -519, Schema
  Admins -518, Administrators builtin S-1-5-32-544) để bền với việc đổi tên nhóm.

## 6. Hướng phát triển nếu có thêm thời gian

Bám đúng các TODO/DEFERRED đã ghi ở `test-plan.md` và `architecture.md` §7, không thêm việc ngoài:

1. **Bổ sung kịch bản S3** (command injection) + rule WAF tương ứng để đủ bộ 8 kịch bản.
2. **Four-Eyes enforce chặt hơn**: phối hợp đội SOAR dựng + **diễn tập thật** luồng phê duyệt con người cho các
   kịch bản có AR (S1/S2/S4/S7), rồi giảm thiểu **R-AR2** bằng giám sát/đối chiếu alert AR (651/652/100151/100152).
3. **Kiểm thử đầy đủ hơn S6/S7/S8**: phủ ma trận 100204–100206 (nguồn DMZ/Internal) cho S6; lưu **log thô
   `evidence/raw/`** cho S7/S8; xác minh 100304/100305 **tới SOAR thật**.
4. **Diễn tập AR end-to-end** với IP tấn công thật qua luồng SOAR (sau khi xử lý **R-AR3** — backpressure /
   không restart manager khi hàng đợi còn tồn).
5. **Đồng bộ thời gian hoàn chỉnh** (chrony/NTP mọi VM — T037/T102/T108) để khép **R-OPS1**.
6. **Tự động hoá kiểm thử ACL tailnet** (T078/T079/T080/T006) để khép **R-NET-1**; tinh chỉnh WAF + kiểm
   fail-closed/detect-only (T056/T058/T059) để khép **R-WAF-1**.
