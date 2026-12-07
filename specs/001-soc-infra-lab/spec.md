# Feature Specification: Hạ tầng SOC mô phỏng doanh nghiệp trên VMware

**Feature Branch**: `001-soc-infra-lab`

**Created**: 2026-11-24

**Status**: Draft

> **Thay đổi (2026-11-26) — phạm vi "chế độ nhanh tối giản"**: mục tiêu rút về *7 kịch bản chạy được và alert tới
> nhóm SOAR* — S1, S2, S4, S5, S6, S7, S8 (**bỏ S3** command injection); kênh sang SOAR: **push webhook là luồng
> chính**, **pull Wazuh Indexer** để đối soát. Không làm bằng chứng/nghiệm thu chính thức: mỗi task chỉ smoke test,
> log gốc ở `evidence/raw/`. Nội dung gốc bên dưới **giữ nguyên**; chỗ nào khác thực tế được đánh dấu **Thay đổi**
> hoặc **DEFERRED** ngay tại chỗ (kèm task). Tổng hợp: [`docs/phu-luc/phien-ban-va-tien-do.md`](../../docs/phu-luc/phien-ban-va-tien-do.md),
> [`docs/phu-luc/nhat-ky-quyet-dinh.md`](../../docs/phu-luc/nhat-ky-quyet-dinh.md). — lý do: thời hạn đồ án; ưu tiên hệ thống chạy được cho nhóm SOAR/AI.

**Input**: User description: "Xây hệ thống hạ tầng SOC mô phỏng doanh nghiệp trên VMware, gồm: firewall
phân vùng mạng (WAN/attacker, DMZ, Internal, SOC/Mgmt) theo least privilege; web server DVWA trong DMZ
có WAF đứng trước; máy Windows làm AD (domain controller); Wazuh thu thập log từ firewall, WAF, web
server, Windows/AD, có dashboard và rule/alert cho các kịch bản tấn công chính; một máy attacker ở
vùng WAN; interface cho nhóm SOAR/AI agent đọc alert/gọi API của Wazuh. Người dùng chính: sinh
viên/giảng viên đánh giá đồ án, và nhóm SOAR/AI cần môi trường ổn định để tích hợp."

## Bối cảnh & phạm vi

- **Trong phạm vi**: dựng lab mô phỏng mạng doanh nghiệp (4 vùng mạng), các máy chủ/dịch vụ mục tiêu,
  máy tấn công, hệ thống giám sát Wazuh, các kịch bản tấn công kiểm thử kèm bằng chứng, và tài liệu
  interface cho nhóm khác.
- **Ngoài phạm vi**: SOAR (playbook, phản ứng tự động), AI agent phân tích/triage alert, máy và endpoint
  của nhóm SOAR/AI, mọi kết nối tới mạng thật ngoài kênh tích hợp có kiểm soát (constitution, nguyên tắc I).

## Clarifications

### Session 2026-11-24

- Q: Nhóm SOAR/AI nhận alert bằng cách nào? → A: Cả pull (Wazuh API + Indexer read-only) và push
  (webhook tới endpoint của nhóm SOAR/AI). → FR-022, FR-022a, FR-022b, SC-011.
- Q: Hệ thống SOAR/AI chạy ở đâu? → A: Trên máy khác của nhóm, kết nối qua LAN/VPN bằng kênh tích hợp có
  kiểm soát (constitution v1.1.0, nguyên tắc I). → FR-025 đến FR-025e, SC-009.
- Q (sửa đổi sau plan): Kênh tích hợp dùng công nghệ gì? → A: Tailscale trên máy host làm subnet router
  vào SOC/Mgmt, ACL tailnet chỉ cho 3 luồng; bỏ WireGuard trên OPNsense, NIC bridged và port-forward.
  Constitution nâng lên v2.0.0. → FR-025 đến FR-025e, US4-5/6, SC-009, edge cases.
- Q (sửa đổi lần 2): Đặt Tailscale ở đâu? → A: Trong VM Wazuh (`tag:wazuh`), NIC NAT riêng chỉ cho
  Tailscale, egress khác bị chặn, không định tuyến; bỏ subnet router/relay/agent trên host. Constitution
  v3.0.0. → FR-025 đến FR-025f, SC-009, SC-013, edge cases.
- Q (sửa đổi lần 3): NIC NAT của máy Wazuh bật khi nào? → A: Kết nối trong MỌI profile khi lab chạy
  (kể cả lúc chạy kịch bản tấn công), chỉ ngắt trong cửa sổ provisioning; bù bằng các biện pháp luôn bật.
  Constitution v4.0.0. → FR-005, FR-025e, FR-025g, SC-009, edge cases.
  > **Thay đổi (2026-11-27)**: NIC NAT `wazuh01/ethernet1` **tự nối khi bật máy** (`ethernet1.startConnected = "TRUE"` — ngoại lệ có chủ đích cho chế độ ổn định; các VM khác vẫn mặc định ngắt), không qua `lab-up.ps1`. Bù bằng `ufw` chặn chiều ra (chỉ `tailscaled`, theo cgroup), `ip_forward=0`. — lý do: nhóm SOAR cần `wazuh01` online liên tục; script bật profile chưa kiểm chứng (T042–T045 DEFERRED).
- Q: Máy host có bao nhiêu RAM/CPU? → A: 16 GB RAM / 8 luồng. → FR-029, FR-029a, FR-029b, SC-012,
  WAF gộp với web server.
  > **Thay đổi (2026-11-26)**: RAM khả dụng thực tế của host là **13,7 GB**; chỉ chạy một profile một lúc (`web` = fw01+wazuh01+web01+kali01, `ad` = fw01+wazuh01+dc01+kali01, tắt web01), không chạy 5 VM cùng lúc; nhóm SOAR chạy trên máy riêng. — lý do: đo thực tế, host chỉ còn ~150 MB trống khi chạy profile `web`.

**Tác nhân (actors)**:

- **Người đánh giá** (giảng viên/hội đồng, sinh viên trình bày): xem kiến trúc, chạy/quan sát kịch bản
  tấn công, kiểm tra alert và bằng chứng.
- **Người vận hành lab** (sinh viên phụ trách hạ tầng): dựng, cấu hình, khôi phục lab.
- **Nhóm tích hợp SOAR/AI**: đọc alert và truy vấn dữ liệu từ Wazuh qua interface được công bố.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Phát hiện tấn công web vào DMZ (Priority: P1)

Người đánh giá chạy một kịch bản tấn công web (SQL injection, XSS, brute force đăng nhập) từ máy
attacker ở vùng WAN vào ứng dụng DVWA trong DMZ. Họ quan sát được WAF chặn hoặc cho qua từng request,
và thấy alert tương ứng xuất hiện trên Wazuh Dashboard kèm thông tin nguồn tấn công, loại tấn công,
quyết định của WAF.

**Why this priority**: Đây là luồng demo cốt lõi của đồ án — chứng minh chuỗi "tấn công → phòng thủ →
phát hiện" hoạt động đầu-cuối. Chỉ riêng luồng này đã là một MVP có thể bảo vệ được.

**Independent Test**: Dựng chỉ các thành phần WAN, firewall, DMZ (WAF + DVWA) và Wazuh; chạy kịch bản
SQLi từ attacker; kiểm tra alert trên Wazuh.

**Acceptance Scenarios**:

1. **Given** WAF ở chế độ chặn, **When** attacker gửi payload SQL injection tới DVWA, **Then** request bị
   chặn, attacker nhận phản hồi từ chối, và Wazuh hiển thị alert "SQL injection bị WAF chặn" với IP
   nguồn của attacker trong vòng 60 giây.
   > **Thay đổi (2026-11-26)**: WAF = Apache `mod_security2` + OWASP CRS 3.3.2 mặc định (`SecRuleEngine On`), sau Nginx :80. Alert thực tế: **100101** (WAF phát hiện SQLi, CRS 942xxx) + **100110** (WAF chặn 403), level 10. — lý do: Ubuntu 22.04 không có gói ModSecurity cho Nginx.
2. **Given** WAF ở chế độ chỉ phát hiện (không chặn), **When** attacker gửi cùng payload, **Then**
   request đến được DVWA, log web server ghi nhận request, và Wazuh hiển thị alert ghi rõ "phát hiện
   nhưng không chặn".
   > **DEFERRED (không làm trong phạm vi này)**: không chuyển chế độ detect-only (CRS mặc định, không tinh chỉnh) — task T056/V-04. — lý do: phạm vi tối giản.
3. **Given** attacker thực hiện brute force form đăng nhập DVWA (≥ 10 lần thất bại trong 1 phút),
   **When** chuỗi request diễn ra, **Then** Wazuh sinh alert brute force với mức độ cao hơn alert đơn lẻ.
   > **Thay đổi (2026-11-26)**: rule **100120** (≥ 10 POST `/login.php` / 60 s cùng IP, level 10) so với 100119 (một lần POST, level 3).
4. **Given** attacker gửi payload XSS, **When** request đi qua WAF, **Then** Wazuh hiển thị alert XSS
   tương ứng với quyết định của WAF.
   > **Thay đổi (2026-11-26)**: rule **100103** (CRS 941xxx, level 10) + 100110 khi bị chặn.

---

### User Story 2 - Phân vùng mạng và giám sát firewall (Priority: P1)

Người đánh giá kiểm tra rằng mạng được chia 4 vùng (WAN/attacker, DMZ, Internal, SOC/Mgmt) và chỉ
các luồng được phép theo chính sách least privilege mới đi qua. Mọi kết nối bị chặn ở firewall đều
xuất hiện trong Wazuh.

**Why this priority**: Phân vùng mạng là nền tảng an toàn của lab (cô lập DVWA, bảo vệ AD và Wazuh)
và là điều kiện để các story khác có ý nghĩa.

**Independent Test**: Từ máy attacker thử kết nối tới Internal và SOC/Mgmt, và quét cổng DMZ; kiểm tra
kết quả bị chặn/cho phép đúng ma trận chính sách và log chặn xuất hiện trong Wazuh.

**Acceptance Scenarios**:

1. **Given** ma trận chính sách vùng đã được công bố, **When** attacker thử kết nối trực tiếp tới máy
   AD hoặc Wazuh, **Then** kết nối bị chặn và Wazuh ghi nhận sự kiện firewall chặn với IP nguồn/đích.
2. **Given** attacker chạy quét cổng toàn DMZ, **When** quá trình quét diễn ra, **Then** chỉ cổng web
   công khai (qua WAF) phản hồi, và Wazuh sinh alert quét cổng.
   > **Thay đổi (2026-11-26)**: rule **100201** chỉ tính nguồn WAN-sim `10.10.10.0/24` (≥ 15 lần chặn / 60 s cùng IP). — lý do: `dc01` sinh nhiều gói ra ngoài bị chặn → báo giả.
3. **Given** máy trong DMZ bị coi là đã bị chiếm, **When** nó cố kết nối vào vùng Internal, **Then**
   kết nối bị chặn và có alert "DMZ → Internal bị từ chối".
   > **Thay đổi (2026-11-26)**: S6 dùng 100202–100206 (DMZ → Internal = **100204**; WAN → Internal 100202, WAN → SOC 100203, DMZ → SOC 100205, Internal → SOC 100206).
4. **Given** một luồng hợp lệ (ví dụ agent gửi log về Wazuh), **When** luồng diễn ra, **Then** nó đi qua
   firewall bình thường.

---

### User Story 3 - Giám sát xác thực trên Active Directory (Priority: P2)

Người đánh giá mô phỏng hành vi đáng ngờ trên miền AD nội bộ (đăng nhập sai liên tiếp, khoá tài khoản,
tạo tài khoản mới, thêm user vào nhóm đặc quyền) và thấy các sự kiện này thành alert trong Wazuh.

**Why this priority**: Mô phỏng mạng nội bộ doanh nghiệp và log xác thực là thành phần bắt buộc của SOC
thực tế, nhưng có thể demo độc lập sau luồng tấn công web.

**Independent Test**: Chỉ cần máy AD và Wazuh; thực hiện các thao tác đăng nhập sai và thay đổi tài
khoản; kiểm tra alert.

**Acceptance Scenarios**:

1. **Given** domain đang hoạt động, **When** có ≥ 5 lần đăng nhập sai cho cùng một tài khoản trong 2
   phút, **Then** Wazuh sinh alert brute force xác thực ghi rõ tài khoản và máy nguồn.
   > **Thay đổi (2026-11-26)**: S7 chỉ brute force/spray **SMB** (`netexec smb`, bỏ Kerberos) → rule **100301** (≥ 8 sự kiện 4625 / 120 s trên dc01, level 10).
2. **Given** chính sách khoá tài khoản bật, **When** tài khoản bị khoá, **Then** Wazuh có alert khoá tài
   khoản.
   > **DEFERRED (không làm trong phạm vi này)**: alert khoá tài khoản (4740) — audit chỉ bật 4625/4720/4728/4732; task T074 (bản gọn), T076/V-22.
3. **Given** quản trị viên (hoặc kẻ tấn công giả lập) thêm một user vào nhóm quản trị miền, **When**
   thay đổi được áp dụng, **Then** Wazuh sinh alert mức cao về thay đổi nhóm đặc quyền.
   > **Thay đổi (2026-11-26)**: S8 dùng `net rpc` (SAMR) bằng thông tin `it_admin` bị lộ: tạo user (**100305**, 4720) rồi thêm vào Domain Admins (**100304**, 4728/4732/4756, level 12).
4. **Given** đăng nhập thành công bình thường, **When** người dùng đăng nhập, **Then** sự kiện được ghi
   nhận (tra cứu được) nhưng không sinh alert mức cao.
   > **DEFERRED (không làm trong phạm vi này)**: không kiểm V-21 — task T076. — lý do: chỉ smoke test S7/S8.

---

### User Story 4 - Interface cho nhóm SOAR/AI (Priority: P2)

Nhóm SOAR/AI đọc tài liệu interface, dùng tài khoản được cấp để lấy danh sách alert và truy vấn thông
tin từ Wazuh, mà không cần hỏi thêm người vận hành lab.

**Why this priority**: Điều kiện để đồ án nhóm ghép được; phụ thuộc vào việc alert đã tồn tại (P1).

**Independent Test**: Một thành viên nhóm khác, chỉ với tài liệu interface và file cấu hình bí mật được
chuyển riêng, lấy được alert mới nhất của kịch bản SQLi.

**Acceptance Scenarios**:

1. **Given** tài liệu interface và thông tin đăng nhập được cấp, **When** nhóm SOAR/AI gọi interface đọc
   alert, **Then** họ nhận được alert ở định dạng đúng như tài liệu mô tả.
2. **Given** tài khoản dành cho nhóm SOAR/AI, **When** họ thử thao tác ngoài quyền được cấp (ví dụ xoá
   agent, sửa rule), **Then** thao tác bị từ chối.
   > **Thay đổi (2026-11-26)**: nhóm SOAR chỉ có **một** tài khoản dùng chung: user Indexer `soar`, role `soar_read` (đọc `wazuh-alerts-*` → 200, ghi → 403). Không cấp tài khoản Wazuh API `soar_ro`, không RBAC (T081 DEFERRED) — lý do: alert chỉ có ở Indexer.
3. **Given** có thay đổi IP/port/định dạng alert, **When** thay đổi được áp dụng, **Then** tài liệu
   interface và changelog đã được cập nhật trước đó.
   > **DEFERRED (không làm trong phạm vi này)**: `docs/phu-luc/interface-tich-hop-soar.md` chưa có; thay đổi ghi trong `docs/phu-luc/nhat-ky-quyet-dinh.md` — task T093 (phần changelog).
4. **Given** kênh tích hợp đang bật và endpoint webhook của nhóm SOAR/AI hoạt động, **When** kịch bản SQLi
   sinh alert vượt ngưỡng mức độ, **Then** endpoint nhận được alert qua webhook trong vòng 60 giây.
   > **Thay đổi (2026-11-26)**: smoke test với mock receiver trên `wazuh01` (`127.0.0.1:8443/wazuh`, S1–S8 đạt 3/3). URL thật = `SOAR_WEBHOOK_URL` trong `.env` (HTTP qua tailnet, đề xuất path `/wazuh`); đo ≤ 60 s với SOAR thật DEFERRED — task T088.
5. **Given** kênh tích hợp đang bật, **When** máy SOAR/AI thử truy cập một dịch vụ ngoài allowlist (ví dụ
   SSH tới Wazuh, dashboard, hoặc bất kỳ máy nào trong DMZ/Internal), **Then** kết nối thất bại, và kiểm thử
   ACL của tailnet xác nhận luồng đó bị từ chối.
   > **DEFERRED (không làm trong phạm vi này)**: kiểm thử ACL tự động (T078 `tailscale-policy-apply`, T079 drift, T080, T091); ACL quản lý **tay** trong admin console Tailscale. **Còn mở**: T006 (kiểm ACL thực tế) chưa chạy.
6. **Given** kênh tích hợp đang bật, **When** máy SOAR/AI đăng nhập Wazuh API hoặc Indexer với mật khẩu sai,
   **Then** Wazuh sinh alert xác thực thất bại ghi rõ tài khoản.
   > **DEFERRED (không làm trong phạm vi này)**: audit log Indexer + rule 100403/100404 — task T082/T083.

---

### User Story 5 - Tái lập và khôi phục lab (Priority: P3)

Người vận hành (hoặc thành viên khác) dựng lại toàn bộ lab, hoặc khôi phục về trạng thái sạch sau một
buổi demo, chỉ dựa vào tài liệu và file trong repo.

**Why this priority**: Đảm bảo môi trường ổn định cho nhóm tích hợp và cho buổi bảo vệ, nhưng không
phải chức năng demo.

**Independent Test**: Khôi phục tất cả VM về snapshot "baseline" và chạy lại kịch bản của Story 1.
> **Thay đổi (2026-11-26)**: snapshot chuẩn là **`20-demo-ready`** cho cả 5 VM (chụp lúc tắt, không RAM); không có `20-baseline`. Script khôi phục và đo thời gian DEFERRED — task T095–T100. — lý do: phạm vi tối giản.

**Acceptance Scenarios**:

1. **Given** lab đã bị "làm bẩn" bởi kịch bản tấn công, **When** người vận hành khôi phục snapshot
   baseline theo tài liệu, **Then** lab hoạt động lại và log tiếp tục về Wazuh.
2. **Given** một thành viên chưa từng dựng lab, **When** họ làm theo tài liệu trong repo, **Then** họ dựng
   được lab và chạy được ít nhất một kịch bản mà không cần hỏi tác giả.

---

### Edge Cases

- Wazuh tạm dừng/khởi động lại: log phát sinh trong lúc đó phải được gửi bù khi Wazuh hoạt động lại
  (không mất log của khoảng ngắn ≤ 10 phút).
  > **DEFERRED (không làm trong phạm vi này)**: kiểm FR-018 (T011, T102).
- WAF ngừng hoạt động: lưu lượng web KHÔNG được đi thẳng tới DVWA (fail-closed); sự cố được ghi nhận.
  > **Thay đổi (2026-11-26)**: không thiết kế/kiểm fail-closed riêng (T059/V-08 DEFERRED). Về cấu trúc: ModSecurity chạy **trong** Apache phục vụ DVWA, Apache chỉ nghe `127.0.0.1:8080` → không có đường vòng qua WAF; chưa kiểm bằng thực nghiệm.
- Đồng hồ các máy lệch nhau: thời gian trên alert phải nhất quán giữa các nguồn để dựng lại chuỗi sự kiện.
  > **DEFERRED (không làm trong phạm vi này)**: đồng bộ/resync giờ (T037, T102, **T108**); đo được dc01 nhanh ~+5 s so host.
- Lượng log tăng đột biến khi brute force/quét: lab không bị treo, alert vẫn được sinh.
- Host thiếu RAM khi chạy đồng thời mọi VM: phải có cấu hình tối thiểu cho từng kịch bản demo.
- Payload tấn công bị mã hoá/biến thể (URL-encode, chữ hoa/thường) vẫn phải được WAF ghi nhận.
  > **Thay đổi (2026-11-26)**: CRS mặc định, không tinh chỉnh, không đo tỉ lệ (T058 DEFERRED).
- Một VM được đặt nhầm vào chế độ mạng kết nối ra mạng thật: phải có bước kiểm tra phát hiện được.
- Endpoint webhook của nhóm SOAR/AI ngừng hoạt động: alert vẫn còn trong Wazuh để pull, lỗi gửi được ghi nhận.
- Kênh tích hợp bị đứt giữa chừng: lab vẫn chạy và giám sát bình thường; khi kênh nối lại, nhóm SOAR/AI
  pull bù được alert đã bỏ lỡ.
- Một máy đã bị "chiếm" trong DMZ/Internal cố đi ra ngoài qua kênh tích hợp (tới NIC NAT của máy Wazuh
  hoặc dải địa chỉ tailnet): bị firewall lab chặn và có alert.
- Máy Wazuh bị chiếm (ví dụ qua log độc hại do kẻ tấn công giả lập cố tình tạo ra trong lúc chạy kịch bản
  — lúc này kênh vẫn bật) và một tiến trình khác Tailscale cố ra Internet: bị firewall của máy Wazuh chặn và
  có alert; máy Wazuh không chuyển tiếp được gói từ vùng khác ra ngoài.
- Một VM khác bị gắn nhầm vào mạng NAT trong lúc lab chạy, hoặc NIC NAT của máy Wazuh còn kết nối khi mở
  cửa sổ provisioning: script kiểm tra phát hiện và dừng trước khi bật profile / mở cửa sổ.
- Có người dùng tài khoản quản trị Wazuh từ tailnet: có alert mức cao.
  > **DEFERRED (không làm trong phạm vi này)**: rule 100409 (T083).
- Chính sách ACL của tailnet bị sửa nhầm (ví dụ quay về "cho phép tất cả"): kiểm thử ACL phải thất bại
  trước khi chính sách được áp dụng; kiểm tra định kỳ phát hiện được sai lệch giữa ACL đang chạy và bản
  trong repo.
  > **DEFERRED (không làm trong phạm vi này)**: kiểm thử/drift ACL (T078, T079); ACL quản lý tay.
- Dịch vụ điều phối của tailnet hoặc Internet của host (đường ra của NIC NAT máy Wazuh) gián đoạn: lab vẫn chạy và giám sát bình thường;
  alert vẫn còn trong Wazuh để pull bù.

## Requirements *(mandatory)*

### Functional Requirements

**Phân vùng mạng & firewall**

- **FR-001**: Lab MUST có 4 vùng mạng tách biệt: WAN/attacker, DMZ, Internal, SOC/Mgmt; mọi lưu lượng
  giữa các vùng MUST đi qua firewall.
- **FR-002**: Firewall MUST áp dụng chính sách mặc định từ chối (default deny) giữa các vùng; chỉ mở các
  luồng có trong ma trận chính sách được tài liệu hoá.
- **FR-003**: Ma trận chính sách MUST tối thiểu đảm bảo: WAN chỉ tới được dịch vụ web công khai trong DMZ
  (qua WAF); DMZ không khởi tạo được kết nối vào Internal; chỉ các luồng gửi log/quản trị cần thiết được
  đi tới SOC/Mgmt; WAN không tới được Internal và SOC/Mgmt.
- **FR-004**: Firewall MUST ghi log mọi kết nối bị chặn và các kết nối được phép được đánh dấu "ghi log" trong
  ma trận chính sách (tối thiểu: web công khai từ WAN, truy cập quản trị từ máy host), và gửi log về Wazuh.
- **FR-005**: Lab MUST không có đường kết nối ra mạng thật trong khi chạy kịch bản tấn công, ngoại trừ
  đúng kênh tích hợp của máy Wazuh (FR-025a) — kênh này vẫn bật trong lúc chạy kịch bản nhưng chỉ tiến
  trình Tailscale được ra ngoài và không VM nào khác dùng được nó.

**DMZ: WAF + web server DVWA**

- **FR-006**: Vùng DMZ MUST chứa một web server chạy DVWA, chỉ được truy cập từ bên ngoài thông qua WAF.
- **FR-007**: WAF MUST phát hiện tối thiểu các lớp tấn công: SQL injection, XSS, command injection, path
  traversal/file inclusion, và brute force đăng nhập.
  > **Thay đổi (2026-11-26)**: có rule Wazuh cho SQLi (100101/100110), XSS (100103) và brute force đăng nhập (100120). Command injection / path traversal (S3) **bỏ** — task S3 trong T054/T057 DEFERRED.
- **FR-008**: WAF MUST chuyển được giữa chế độ chặn và chế độ chỉ phát hiện để quan sát sự khác biệt
  chặn/cho qua.
  > **DEFERRED (không làm trong phạm vi này)**: WAF/CRS mặc định, không chuyển chế độ — task T056 (V-04).
- **FR-009**: WAF MUST ghi log mỗi request bị đánh dấu với: thời gian, IP nguồn, URL, loại tấn công/rule
  khớp, quyết định (chặn/cho qua); log MUST về Wazuh.
  > **Thay đổi (2026-11-26)**: dòng ModSecurity trong Apache `error.log` (thời gian, IP nguồn, URI, rule CRS) về Wazuh; ModSecurity audit log JSON **không** thu. Quyết định chặn thấy qua 100110 (403).
- **FR-010**: Web server MUST ghi access log và error log và gửi về Wazuh.
  > **Thay đổi (2026-11-26)**: agent thu Nginx `access.log` (dòng thô), Apache `error.log` + `access.log`.
- **FR-011**: Nếu WAF ngừng hoạt động, truy cập web từ WAN MUST bị gián đoạn thay vì đi thẳng tới DVWA.
  > **DEFERRED (không làm trong phạm vi này)**: không thiết kế/kiểm fail-closed — task T059 (V-08); xem Edge Cases.

**Internal: Active Directory**

- **FR-012**: Vùng Internal MUST có một domain controller Windows quản lý một miền mô phỏng doanh nghiệp
  với tối thiểu 5 tài khoản người dùng, một nhóm quản trị và chính sách khoá tài khoản.
  > **Thay đổi (2026-11-26)**: domain `corp.internal`, **3 user mẫu** (alice, bob, carol) + `it_admin` (Domain Admins, thông tin "bị lộ" cho S8); chính sách khoá tài khoản không cấu hình/kiểm.
- **FR-013**: Domain controller MUST gửi về Wazuh các sự kiện: đăng nhập thành công/thất bại, khoá tài
  khoản, tạo/xoá/bật/tắt tài khoản, thay đổi thành viên nhóm đặc quyền, xoá nhật ký sự kiện.
  > **Thay đổi (2026-11-26)**: chỉ agent Wazuh (kênh Security), audit 4625/4720/4728/4732; **bỏ Sysmon**. Khoá tài khoản, xoá/bật/tắt tài khoản, xoá nhật ký DEFERRED (T071/T074 bản gọn).

**SOC/Mgmt: Wazuh**

- **FR-014**: Wazuh MUST nằm trong vùng SOC/Mgmt và nhận log từ: firewall, WAF, web server, domain controller.
- **FR-015**: Wazuh MUST có dashboard cho phép người đánh giá xem alert theo nguồn, theo kịch bản tấn
  công, theo IP nguồn và theo thời gian.
  > **DEFERRED (không làm trong phạm vi này)**: dashboard `SOC Lab` riêng (T060); dùng dashboard mặc định của Wazuh.
- **FR-016**: Wazuh MUST có rule/alert (dùng sẵn hoặc tuỳ chỉnh) cho mọi kịch bản tấn công trong danh
  mục kịch bản (FR-019), mỗi alert có mức độ nghiêm trọng phân biệt rõ hành vi đơn lẻ và hành vi lặp lại/
  tương quan (ví dụ brute force).
  > **Thay đổi (2026-11-26)**: 7 kịch bản đều có rule: S1 100101/100110, S2 100103, S4 100120, S5 100201, S6 100202–100206, S7 100301, S8 100304/100305 (bảng `docs/phu-luc/interface-tich-hop-soar.md` §5).
- **FR-017**: Mọi máy trong lab MUST đồng bộ thời gian từ cùng một nguồn trong lab.
  > **DEFERRED (không làm trong phạm vi này)**: T037 (chrony wazuh01), T102 (V-02), T108 (resync sau khi host ngủ) — đồng hồ VM có thể lệch.
- **FR-018**: Log phát sinh khi Wazuh tạm ngừng ≤ 10 phút MUST không bị mất khi Wazuh hoạt động lại.
  > **DEFERRED (không làm trong phạm vi này)**: T011 (SP6), T102 (V-07).

**Attacker & kịch bản kiểm thử**

- **FR-019**: Lab MUST có một máy attacker, đặt ở vùng WAN cho kịch bản 1–6 và chuyển được sang vùng
  Internal cho kịch bản 7–8 (FR-021), với công cụ đủ để chạy danh mục kịch bản tối thiểu:
  (1) SQL injection, (2) XSS, (3) command injection, (4) brute force đăng nhập web, (5) quét cổng,
  (6) thử truy cập vùng bị cấm, (7) brute force xác thực miền AD, (8) thay đổi nhóm đặc quyền AD.
  > **Thay đổi (2026-11-26)**: kịch bản (3) command injection **bỏ**; còn 7 kịch bản. Script: `tests/kali01/scenarios.sh s1|s2|s4|s5|s6|s7|s8`.
- **FR-020**: Mỗi kịch bản MUST có tài liệu gồm: mục tiêu, bước thực hiện, kết quả mong đợi (WAF/firewall
  xử lý thế nào, alert nào xuất hiện), và bằng chứng đã thu (ảnh/log) liên kết với requirement ID.
  > **Thay đổi (2026-11-26)**: không làm tài liệu/bằng chứng chính thức (T062, T069, T077 DEFERRED); kịch bản mô tả trong `tests/kali01/scenarios.sh` và `docs/phu-luc/interface-tich-hop-soar.md` §5, log gốc smoke test ở `evidence/raw/`.
- **FR-021**: Kịch bản AD (7, 8) MUST thực hiện được trong phạm vi lab mà không cần mở luồng WAN →
  Internal (ví dụ thực hiện từ bên trong vùng Internal, mô phỏng kẻ tấn công đã xâm nhập).

**Interface cho SOAR/AI**

- **FR-022**: Lab MUST cung cấp cho nhóm SOAR/AI cả hai cơ chế nhận alert:
  (a) **pull** — chủ động truy vấn alert/dữ liệu qua Wazuh API và Wazuh Indexer (read-only);
  (b) **push** — Wazuh tự đẩy alert (từ một ngưỡng mức độ được tài liệu hoá trở lên) tới endpoint
  webhook của nhóm SOAR/AI.
  > **Thay đổi (2026-11-26)**: **push** là luồng chính (HMAC, header `X-SOC-*`, alert level ≥ 10); **pull** chỉ qua Wazuh Indexer (9200, `wazuh-alerts-*`) để đối soát — không qua Wazuh API.
- **FR-022a**: Alert đẩy qua webhook và alert truy vấn qua pull MUST có cùng nội dung cốt lõi (cùng
  định danh alert, thời gian, rule, mức độ, nguồn) để nhóm SOAR/AI đối chiếu được.
- **FR-022b**: Nếu endpoint webhook không phản hồi, alert MUST vẫn truy vấn được qua pull (không mất dữ
  liệu phía lab) và lỗi gửi webhook MUST được ghi nhận trong Wazuh.
  > **Thay đổi (2026-11-26)**: lỗi gửi ghi ở `/var/ossec/logs/integrations.log`; rule 100405 DEFERRED (T086).
- **FR-023**: Nhóm SOAR/AI MUST có tài khoản riêng với quyền tối thiểu (đọc alert/dữ liệu; không sửa
  cấu hình, rule hay agent).
  > **Thay đổi (2026-11-26)**: một tài khoản dùng chung: user Indexer `soar`, role `soar_read` (chỉ đọc). Không tài khoản API `soar_ro`, không RBAC — T081 DEFERRED.
- **FR-024**: Repo MUST có tài liệu interface gồm: điểm truy cập (địa chỉ/port), cách xác thực, định dạng
  alert kèm ví dụ thực tế từ các kịch bản, danh sách trường quan trọng, quyền của tài khoản, và changelog.
  > **Thay đổi (2026-11-26)**: `docs/phu-luc/interface-tich-hop-soar.md` + `root-ca.pem` (T093); changelog DEFERRED (dùng `docs/phu-luc/nhat-ky-quyet-dinh.md`).
- **FR-025**: Hệ thống SOAR/AI chạy trên máy khác của nhóm và MUST kết nối tới lab chỉ qua **kênh tích
  hợp có kiểm soát** (constitution v3.0.0, nguyên tắc I): Tailscale chạy **trong máy Wazuh** (`tag:wazuh`);
  thiết bị nhóm SOAR/AI mang `tag:soar`. Máy host không làm router/relay; không VM nào có NIC bridged hay
  port-forward ra ngoài host.
- **FR-025a**: Máy Wazuh MUST là VM duy nhất có đường ra Internet, qua một NIC NAT riêng không VM nào khác
  dùng cùng lúc, và chỉ tiến trình Tailscale được đi ra qua NIC đó; mọi outbound khác của máy Wazuh MUST bị
  chặn mặc định. Máy Wazuh MUST không chuyển tiếp gói (không định tuyến), không quảng bá route, không làm
  exit node, không nhận route của tailnet.
- **FR-025b**: Kênh tích hợp MUST chỉ cho phép đúng 3 luồng, thực thi bằng ACL tailnet (default deny) và
  được firewall của máy Wazuh áp lại: `tag:soar` → Wazuh API; `tag:soar` → Wazuh Indexer (tài khoản
  read-only); `tag:wazuh` → cổng webhook của `tag:soar`. ACL MUST lưu trong repo kèm kiểm thử accept/deny
  tự động khi áp dụng và kiểm tra lệch (drift) giữa bản đang chạy với bản trong repo.
  > **DEFERRED (không làm trong phạm vi này)**: ACL trong repo áp tự động + `tests` + drift (T078 `tailscale-policy-apply`, T079, T080). ACL quản lý **tay** trong admin console; thiết bị nhóm SOAR (`soar-virtual-machine`) vào tailnet bằng auth key gắn `tag:soar`. T006 (kiểm ACL thực tế) **chưa chạy**.
- **FR-025c**: Các vùng WAN/attacker, DMZ, Internal MUST không có bất kỳ đường nào (trực tiếp hay gián
  tiếp) tới NIC NAT của máy Wazuh, tới dải địa chỉ tailnet, hoặc ra ngoài host; firewall lab MUST chặn và
  log các lần thử.
- **FR-025d**: MUST ghi log về Wazuh: mọi truy cập Wazuh API/Indexer qua kênh (tài khoản, IP tailnet nguồn,
  xác thực thành công/thất bại, request), mọi lần gửi webhook (thành công/thất bại), log của Tailscale trên
  máy Wazuh, và mọi outbound bị chặn trên máy Wazuh. Lưu lượng bị ACL tailnet chặn SHOULD được ghi nhận khi
  log Tailscale có; giới hạn này MUST được ghi trong tài liệu interface.
  > **DEFERRED (không làm trong phạm vi này)**: decoder/rule cho `api.log`, audit Indexer, `integrations.log`, `tailscaled` (T035, T082, T083, T086).
- **FR-025e**: Khi lab chạy (mọi profile, kể cả lúc chạy kịch bản tấn công), NIC NAT của máy Wazuh MUST ở
  trạng thái kết nối và là NIC duy nhất trên mạng NAT; trong cửa sổ provisioning của VM khác, NIC này MUST
  ngắt. Việc bật profile và mở cửa sổ provisioning MUST đi qua script có kiểm tra trạng thái NIC tự động;
  sai trạng thái thì script dừng. Khi NIC ngắt, lab vẫn hoạt động bình thường (chỉ mất kênh tích hợp).
  > **Thay đổi (2026-11-27)**: NIC NAT `wazuh01` **tự nối khi bật** (`ethernet1.startConnected = "TRUE"`, ngoại lệ có chủ đích cho chế độ ổn định). Script bật profile/kiểm NIC (`lab-up`, `lab-netcheck`, `lab-provision` — T042–T045) DEFERRED; khi mở cửa sổ provisioning VM khác phải ngắt tay (`vmrun disconnectNamedDevice <wazuh01.vmx> ethernet1`). Kiểm biện pháp bù: `egress-check.sh` (PASS 2026-11-27).
- **FR-025f**: Alert MUST phân biệt được: truy cập hợp lệ của tài khoản SOAR qua tailnet; tài khoản SOAR
  dùng từ nguồn không thuộc tailnet; tài khoản không phải SOAR (ví dụ quản trị) đăng nhập từ tailnet; tiến
  trình không phải Tailscale cố ra Internet từ máy Wazuh.
  > **DEFERRED (không làm trong phạm vi này)**: rule 100406/100407/100409/100410 (T036, T083).
- **FR-025g**: Trong mọi lúc NIC NAT kết nối, các biện pháp bù MUST đang hiệu lực và được kiểm tra trước khi
  bật profile: egress chỉ cho tiến trình Tailscale, không chuyển tiếp gói, mạng NAT không có VM khác, ACL
  tailnet default deny có kiểm thử, và các alert: outbound bị chặn, cấu hình egress/forwarding/Tailscale bị
  sửa, lưu lượng tailnet chạm cổng không được phép.
  > **Thay đổi (2026-11-26)**: egress chỉ `tailscaled` (cgroup), không forwarding, netfilter-mode off — hiệu lực và kiểm bằng `egress-check.sh`; ACL `tests` và alert 100410–100412 DEFERRED (T036, T078, T083).

**Vận hành, tái lập, bảo mật**

- **FR-026**: Mỗi VM MUST có snapshot "baseline" sạch và tài liệu khôi phục.
  > **Thay đổi (2026-11-26)**: snapshot **`20-demo-ready`** cho cả 5 VM (tắt, không RAM), ghi `docs/01-ky-thuat/snapshots/<vm>.md`; wazuh01 giữ thêm `05-egress-hardened` (đã xoá `03-tailscale-joined`). Không có `20-baseline`.
- **FR-027**: Mọi cấu hình, script, ma trận chính sách, bảng địa chỉ IP/port MUST được lưu trong repo;
  không có bí mật trong repo (chỉ `.env.example`).
- **FR-028**: Mật khẩu mặc định của mọi sản phẩm MUST được thay đổi.
  > **Thay đổi (2026-11-26)**: Wazuh (Indexer `admin`, `kibanaserver`, API `wazuh`/`wazuh-wui`) đổi sang giá trị trong `.env` (T033). Sudo trên các VM dùng `sudo -S` đọc mật khẩu từ `.env`; `wazuh01` chỉ NOPASSWD cho `egress-check.sh` và `harden-egress.sh --status` (+ `render-netplan.sh --check|--apply`).
- **FR-029**: Host có 16 GB RAM / 8 luồng CPU. Tổng RAM cấp cho các VM chạy đồng thời MUST không vượt
  quá 12 GB (chừa ≥ 4 GB cho host OS và VMware).
  > **Thay đổi (2026-11-26)**: RAM khả dụng đo được **13,7 GB**; profile `web` 10 GB / `ad` 11 GB chạy được nhưng sát (host ~150 MB trống) → không chạy 5 VM cùng lúc, đóng ứng dụng khác trên host.
- **FR-029a**: Lab MUST định nghĩa các **nhóm chạy (run profile)**, mỗi nhóm chỉ bật các VM cần cho một
  nhóm kịch bản, tối thiểu:
  (1) *Web/Network*: firewall, WAF + web server, Wazuh, attacker — cho kịch bản 1–6;
  (2) *AD*: firewall, domain controller, Wazuh (và máy thực hiện kịch bản trong Internal) — cho kịch bản 7–8;
  (3) *Integration*: cùng tập VM với *Web/Network*; chỉ khác ở chỗ có thiết bị của nhóm SOAR/AI tham gia
  để kiểm chứng kênh tích hợp (kênh tích hợp bật ở mọi profile — FR-025e).
  Mỗi profile MUST có tài liệu bật/tắt và tổng RAM tính sẵn ≤ 12 GB.
  > **Thay đổi (2026-11-26)**: bật/tắt bằng `vmrun` tay theo `docs/06-van-hanh/huong-dan-van-hanh.md`; `lab-up.ps1 -DryRun` (T026, T044) DEFERRED. Profile `ad`: tắt web01, đổi `kali01` sang VMnet4. **Thay đổi (2026-11-30)**: kali01 dual-homed (VMnet2 + VMnet4, `ip_forward=0`) — profile `ad` chỉ tắt web01, bật dc01.
- **FR-029b**: Wazuh và firewall MUST có mặt trong mọi run profile (là thành phần nền).

### Key Entities

- **Vùng mạng (Zone)**: WAN/attacker, DMZ, Internal, SOC/Mgmt; thuộc tính: dải địa chỉ, gateway, danh sách máy.
- **Máy ảo (VM)**: vai trò, vùng, địa chỉ, tài nguyên cấp phát, snapshot baseline, nguồn log.
- **Luật chính sách vùng (Policy rule)**: vùng nguồn, vùng đích, dịch vụ/port, hành động (cho phép/chặn), có ghi log hay không.
- **Nguồn log (Log source)**: thành phần sinh log (firewall, WAF, web server, DC), loại sự kiện, cách đưa về Wazuh.
- **Kịch bản tấn công (Attack scenario)**: mã kịch bản, mục tiêu, bước thực hiện, alert mong đợi, requirement ID liên quan.
- **Alert**: thời gian, mức độ, rule, nguồn (agent/thiết bị), IP nguồn/đích, mô tả, dữ liệu gốc.
- **Bằng chứng (Evidence)**: kịch bản, lệnh đã chạy, thời điểm, ảnh/log trích xuất, requirement ID.
- **Tài khoản tích hợp (Integration account)**: chủ sở hữu (nhóm SOAR/AI), quyền được cấp, phạm vi dữ liệu.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% kịch bản trong danh mục (8 kịch bản) đều sinh alert tương ứng trên dashboard, có bằng
  chứng lưu trong repo.
  > **Thay đổi (2026-11-26)**: 7 kịch bản (S1, S2, S4–S8), mỗi kịch bản smoke 3/3 có alert tới webhook (HMAC hợp lệ); log gốc ở `evidence/raw/`, không bằng chứng chính thức.
- **SC-002**: Alert xuất hiện trên dashboard trong vòng 60 giây kể từ khi hành vi tấn công xảy ra, ở ≥ 95%
  lần chạy thử.
  > **DEFERRED (không làm trong phạm vi này)**: đo ≥ 95% (T055, T089, T090).
- **SC-003**: 100% luồng bị cấm trong ma trận chính sách bị chặn khi kiểm thử, và 100% luồng được phép hoạt
  động; mỗi lần chặn có bản ghi tra cứu được trên dashboard.
  > **DEFERRED (không làm trong phạm vi này)**: chạy ma trận đầy đủ (T065–T069); S5/S6 smoke 3/3.
- **SC-004**: Ở chế độ chặn, WAF chặn ≥ 90% payload trong bộ payload kiểm thử của mỗi lớp tấn công web.
  > **DEFERRED (không làm trong phạm vi này)**: T058 (V-06).
- **SC-005**: Trong suốt buổi demo của mỗi profile, 100% nguồn log của các VM đang bật có dữ liệu trên
  dashboard: profile *Web/Network* (và *Integration*) — firewall, web server access log, dòng ModSecurity
  trong error log, ModSecurity audit log; profile *AD* — firewall, Windows Security/System/Directory
  Service, Sysmon.
  > **Thay đổi (2026-11-26)**: nguồn log thực tế: `fw01` syslog; `web01` Nginx access + Apache error (ModSecurity) + access; `dc01` Security. ModSecurity audit log và Sysmon **bỏ**.
- **SC-006**: Người đánh giá có thể chạy một kịch bản demo trọn vẹn (tấn công → quan sát chặn → xem alert)
  trong dưới 10 phút theo tài liệu.
  > **DEFERRED (không làm trong phạm vi này)**: runbook demo T061; tạm dùng `docs/06-van-hanh/huong-dan-van-hanh.md`.
- **SC-007**: Nhóm SOAR/AI lấy được alert đầu tiên trong vòng 30 phút kể từ khi nhận tài liệu interface,
  không cần hỗ trợ thêm.
  > **DEFERRED (không làm trong phạm vi này)**: T094 (V-52).
- **SC-008**: Khôi phục toàn bộ lab về baseline và hoạt động lại trong dưới 30 phút.
  > **DEFERRED (không làm trong phạm vi này)**: T095–T098 (V-40); snapshot dùng là `20-demo-ready`.
- **SC-009**: Ngoài 3 luồng được allowlist trên kênh tích hợp, không có lưu lượng nào từ lab ra mạng thật
  trong suốt các lần chạy kịch bản (kiểm tra: thử kết nối ra ngoài và tới điểm vào kênh từ WAN/DMZ/
  Internal đều thất bại 100% và có log chặn trong Wazuh; thử một luồng ngoài allowlist qua kênh đều thất
  bại và 100% assertion của kiểm thử ACL đạt; 100% lần thử outbound không phải Tailscale từ máy Wazuh bị
  chặn và có alert; trong 100% lần bật profile, kiểm tra tự động xác nhận NIC NAT của máy Wazuh đang kết
  nối, là NIC duy nhất trên mạng NAT, và các biện pháp bù FR-025g đang hiệu lực).
  > **Thay đổi (2026-11-26)**: đã kiểm: `egress-check.sh` PASS (wazuh01). DEFERRED: T006, T066–T068, T091 (kiểm thử C2/C3/C4 và ACL).
- **SC-010**: Không có bí mật nào trong lịch sử repo.
  > **DEFERRED (không làm trong phạm vi này)**: T103 (gitleaks).
- **SC-011**: Nhóm SOAR/AI nhận được alert qua webhook trong vòng 60 giây kể từ khi alert được sinh, ở
  ≥ 95% lần thử khi kênh tích hợp bật.
  > **Thay đổi (2026-11-26)**: smoke 3/3 mỗi kịch bản tới mock; đo ≥ 95% với SOAR thật DEFERRED (T088–T090).
- **SC-012**: Trong mỗi run profile, mọi VM khởi động và lab sẵn sàng demo trong dưới 10 phút, không
  có VM nào bị host thiếu RAM làm treo.
  > **DEFERRED (không làm trong phạm vi này)**: đo V-41 (T098).
- **SC-013**: 100% truy cập Wazuh API/Indexer qua kênh tích hợp có alert/log ghi đúng tài khoản và IP
  tailnet của thiết bị truy cập.
  > **DEFERRED (không làm trong phạm vi này)**: T082 (audit Indexer).

## Assumptions

- Host là một máy Windows cá nhân chạy VMware Workstation; mọi VM chạy trên host này.
- Firewall là một VM đóng vai trò router giữa các vùng (một firewall duy nhất cho 4 vùng).
- Do host chỉ 16 GB RAM, WAF chạy cùng máy với web server (đứng trước DVWA như reverse proxy) thay vì
  một VM riêng; yêu cầu vẫn là mọi request từ WAN tới DVWA phải qua WAF.
  > **Thay đổi (2026-11-26)**: WAF = Apache `mod_security2` + CRS 3.3.2 (Apache `127.0.0.1:8080`) phía sau Nginx :80 trên `web01`; RAM khả dụng host 13,7 GB.
- Do giới hạn RAM, không phải mọi VM đều chạy cùng lúc; demo được chia theo run profile (FR-029a).
- Nhóm SOAR/AI tự dựng và vận hành máy của họ cùng endpoint webhook; lab chỉ chịu trách nhiệm phía kênh
  tích hợp (máy Wazuh) và chính sách ACL của tailnet.
- Tailnet do nhóm hạ tầng sở hữu/quản trị (hoặc một tailnet riêng cho đồ án); thiết bị của nhóm SOAR/AI
  được gắn tag riêng. Máy Wazuh kết nối dịch vụ điều phối của Tailscale qua NIC NAT riêng; các VM khác
  không có Internet; máy host không tham gia tailnet của lab.
- Dùng gói Tailscale miễn phí; các tính năng trả phí (ví dụ network flow logs) không được giả định có sẵn.
- Wazuh triển khai dạng all-in-one trong một VM ở SOC/Mgmt để tiết kiệm tài nguyên.
  > **Thay đổi (2026-11-26)**: Wazuh **4.14.11** all-in-one, heap Indexer 1g, ISM giữ 30 ngày, `apt-mark hold`.
- Không cần máy trạm Windows thành viên domain riêng; kịch bản AD thực hiện trên/hướng tới domain controller.
  Có thể bổ sung sau nếu tài nguyên cho phép.
- Kịch bản AD giả định kẻ tấn công đã có chỗ đứng trong Internal (assume breach), nên không mở WAN → Internal.
- Máy attacker dùng bản phân phối kiểm thử xâm nhập phổ biến; công cụ cụ thể chọn ở bước plan.
- Giấy phép Windows Server dùng bản đánh giá (evaluation), đủ cho thời gian đồ án.
- Lưu trữ alert/log trong Wazuh tối thiểu 30 ngày, đủ cho giai đoạn tích hợp và bảo vệ.
- Lab chỉ có một môi trường (không tách dev/prod); nhóm SOAR/AI dùng chung môi trường này.
