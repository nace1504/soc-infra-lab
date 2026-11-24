<!--
Sync Impact Report
==================
Version change: 4.0.0 → 4.1.0 (MINOR)
(Lịch sử: 1.0.0 phê chuẩn lần đầu; 1.1.0 thêm ngoại lệ kênh tích hợp (WireGuard/bridge có firewall);
 2.0.0 Tailscale subnet router trên host; 3.0.0 Tailscale trong wazuh01, NIC NAT chỉ bật khi tích hợp;
 4.0.0 NIC NAT của wazuh01 kết nối mọi profile, chỉ ngắt khi provisioning, kèm biện pháp bù bắt buộc.)

Lý do thay đổi:
  /speckit-analyze (C1) phát hiện kali01 không gửi log về Wazuh, trái nguyên tắc III "mọi thành phần
  MUST có log về Wazuh". Quyết định: miễn trừ kali01 vì nó mô phỏng tác nhân bên ngoài tổ chức, không
  phải tài sản được giám sát; mở luồng 1514 từ WAN/Internal vào SOC chỉ để thu log attacker sẽ làm yếu
  phân vùng mạng. Bằng chứng phía attacker lấy từ output lệnh và pcap lưu tay vào evidence/.

Thay đổi nội dung nguyên tắc III:
  - Thêm mục "Miễn trừ duy nhất — máy attacker (kali01)" với 3 điều kiện: không mở luồng mới vào SOC;
    bằng chứng phía attacker (output có mốc UTC, pcap khi cần) MUST lưu vào evidence/; hành vi attacker
    MUST được quan sát qua log của tài sản bị nhắm. Miễn trừ không áp dụng cho thành phần nào khác.
  - Mở rộng phần Lý do.

Lý do chọn MINOR:
  Thêm một ngoại lệ có giới hạn và điều kiện bù; mọi thiết kế tuân thủ 4.0.0 vẫn tuân thủ 4.1.0 (gửi log
  từ kali01 không bị cấm, chỉ không còn bắt buộc). Không bỏ hay định nghĩa lại nguyên tắc — áp dụng cùng
  quy tắc như lần thêm ngoại lệ ở 1.1.0.

Modified principles:
  - III. Log về Wazuh mới là xong (NON-NEGOTIABLE) — thêm mục miễn trừ cho máy attacker.
Modified sections: không có.
Added sections: không có (mục miễn trừ nằm trong nguyên tắc III).
Removed sections: không có.

Ảnh hưởng tới artifact hiện có (cập nhật ngay sau lệnh này, theo yêu cầu của người dùng):
  - specs/001-soc-infra-lab/data-model.md (§2 nguồn log kali01), plan.md (Constitution Check III),
    tasks.md (chrony kali01 cho dấu thời gian bằng chứng, pcap)  ✅

Templates (không sửa trong lệnh này — chúng đọc constitution lúc chạy):
  - .specify/templates/plan-template.md      ⚠ kiểm tra mục "Constitution Check" khi chạy /speckit-plan
  - .specify/templates/spec-template.md      ✅ không cần thay đổi cấu trúc
  - .specify/templates/tasks-template.md     ⚠ task nên có bước "xác nhận log về Wazuh" + "lưu evidence"

Follow-up TODOs: không có placeholder bị hoãn.
-->

# Hạ tầng SOC trên VMware (soc-infra-lab) Constitution

Constitution này áp dụng cho phần **hạ tầng** của đồ án tốt nghiệp "Hệ thống SOC" (đồ án nhóm).
Phần SOAR và AI agent do nhóm khác đảm nhận và nằm ngoài phạm vi repo này; repo này chỉ cam kết
cung cấp interface để các phần đó đấu nối.

## Core Principles

### I. Lab cô lập trên VMware Workstation (NON-NEGOTIABLE)

- Mọi thành phần (Wazuh, firewall/router, endpoint, máy tấn công, DVWA, …) MUST chạy dưới dạng VM
  trên VMware Workstation của máy host.
- Các VM MUST nằm trên mạng ảo cô lập (VMnet host-only / custom / LAN segment). KHÔNG VM nào được
  dùng chế độ Bridged hay có port-forward ra ngoài host.
- Không lưu lượng nào từ lab (đặc biệt traffic tấn công, scan, malware sample) được phép đi ra mạng
  thật (LAN trường/nhà, Internet), trừ ngoại lệ duy nhất là kênh tích hợp SOAR/AI mô tả bên dưới.
- Nếu cần Internet để cài gói, MUST dùng NAT tạm thời trên một VM cụ thể, ghi lại trong snapshot
  notes, và tắt NAT trước khi chạy bất kỳ attack-simulation nào. (NIC kênh tích hợp của `wazuh01`
  tuân theo mục ngoại lệ bên dưới, không theo quy tắc này.)
- Máy host MUST NOT làm router, subnet router, relay hay VPN gateway giữa lab và mạng bên ngoài.
- Sơ đồ mạng (VMnet, subnet, gateway) MUST được ghi trong repo và khớp với cấu hình thực tế.

**Ngoại lệ hẹp — kênh tích hợp SOAR/AI qua Tailscale trên `wazuh01`**: nhóm SOAR/AI chạy trên máy khác
được phép kết nối tới lab qua đúng MỘT kênh, chỉ khi thoả TẤT CẢ điều kiện sau:

- **Chỉ `wazuh01`, chỉ Tailscale**: `wazuh01` là VM DUY NHẤT có đường ra Internet lâu dài, qua một NIC
  NAT gắn vào một VMnet mà không VM nào khác dùng cùng lúc. Trên NIC đó chỉ tiến trình `tailscaled`
  được phép đi ra; mọi outbound khác của `wazuh01` MUST bị chặn mặc định (host firewall default deny
  outbound), kể cả trình quản lý gói. Cập nhật gói chỉ làm trong cửa sổ provisioning có ghi lại.
- **`wazuh01` không làm router**: `net.ipv4.ip_forward=0`; Tailscale trên `wazuh01` MUST NOT quảng bá
  route (không subnet router), MUST NOT làm exit node, MUST NOT nhận route của tailnet (không
  `--accept-routes`), và không bật Tailscale SSH.
- **Mã hoá và xác thực**: lưu lượng tailnet mã hoá đầu-cuối; mỗi thiết bị xác thực bằng khoá thiết bị
  và tag do nhóm hạ tầng sở hữu (`tag:wazuh`, `tag:soar`). Wazuh API/Indexer qua kênh MUST dùng TLS và
  tài khoản riêng; Indexer read-only. Không chấp nhận kết nối nặc danh hay plaintext.
- **ACL tailnet default deny**, thay hoàn toàn chính sách mặc định "cho phép tất cả"; chỉ đúng 3 luồng:
  1. `tag:soar` → `tag:wazuh` TCP 55000 (Wazuh API).
  2. `tag:soar` → `tag:wazuh` TCP 9200 (Wazuh Indexer, tài khoản read-only).
  3. `tag:wazuh` → `tag:soar` TCP cổng webhook đã công bố.

  ACL MUST được lưu trong repo, MUST có kiểm thử accept/deny tự động chạy mỗi khi áp dụng, và MUST
  được so khớp (drift check) giữa bản đang chạy và bản trong repo trước mỗi phiên tích hợp. Host
  firewall của `wazuh01` MUST áp lại cùng allowlist trên giao diện tailnet (phòng thủ hai lớp).
- **Các vùng WAN/attacker, DMZ, Internal tuyệt đối không có đường tới NIC NAT của `wazuh01`, tới dải
  địa chỉ tailnet, hay ra ngoài host**; firewall lab MUST chặn và log mọi lần thử.
- **Ghi log về Wazuh**: MUST log về Wazuh: mọi truy cập Wazuh API/Indexer qua kênh (xác thực thành
  công/thất bại, request, IP tailnet nguồn), mọi lần gửi webhook (thành công/thất bại), log của
  `tailscaled`, và mọi outbound bị chặn trên `wazuh01`. Lưu lượng bị ACL tailnet chặn SHOULD được ghi
  nhận qua log `tailscaled` khi có; giới hạn của nó MUST được ghi trong tài liệu interface.
- Kênh MUST có kiểm chứng (nguyên tắc IV): 3 luồng chạy được; một luồng ngoài allowlist bị chặn; một
  outbound không phải Tailscale từ `wazuh01` bị chặn và có alert; WAN/DMZ/Internal không tới được NIC
  NAT hay tailnet.
- **Trạng thái NIC NAT của `wazuh01`**: khi lab chạy (mọi profile, kể cả lúc chạy attack-simulation),
  NIC NAT của `wazuh01` MUST được kết nối và là NIC DUY NHẤT trên VMnet NAT. Trong cửa sổ provisioning
  của VM khác, NIC đó MUST ngắt (VMnet NAT khi ấy chỉ phục vụ VM đang provisioning). Trạng thái NIC
  MUST được kiểm tra tự động trước khi bật profile hay mở cửa sổ provisioning; sai trạng thái thì
  không được tiếp tục. Trạng thái kênh MUST được ghi trong bằng chứng.
- **Biện pháp bù bắt buộc, luôn bật khi NIC kết nối** (vì thời gian `wazuh01` có đường ra kéo dài suốt
  lúc lab chạy): (a) rule egress chỉ cho tiến trình `tailscaled` đi ra trên NIC NAT, khớp theo tiến
  trình/cgroup chứ không chỉ theo cổng; (b) `ip_forward=0`; (c) VMnet NAT không có VM nào khác lúc lab
  chạy; (d) ACL tailnet default deny có kiểm thử; (e) alert khi có outbound bị chặn trên `wazuh01`, khi
  cấu hình egress/forwarding/Tailscale bị sửa, và khi lưu lượng tailnet chạm cổng không được phép.
  Thiếu bất kỳ biện pháp nào thì NIC NAT MUST bị ngắt và lab coi như không tuân thủ.

**Lý do**: lab chứa công cụ tấn công và ứng dụng có lỗ hổng cố ý; rò ra mạng thật là rủi ro pháp lý
và an ninh không chấp nhận được. Ngoại lệ tồn tại vì nhóm SOAR/AI chạy trên máy khác và cần dữ liệu
thật, kể cả alert sinh ra trong lúc chạy kịch bản tấn công. Giới hạn ngoại lệ vào đúng một VM, một tiến
trình, ba luồng, không định tuyến, giúp phạm vi lộ ra nhỏ và kiểm chứng được; vì đường ra mở suốt lúc
lab chạy, các biện pháp bù phải luôn bật và được kiểm tra tự động thay vì dựa vào việc ngắt NIC.

### II. Tái lập được — mọi thứ là file trong repo

- Mọi cấu hình (Wazuh manager/agent `ossec.conf`, rules/decoders, firewall rules, network config,
  docker-compose, …) MUST được lưu dạng file trong repo.
- Mọi bước cài đặt MUST là script (bash/PowerShell) hoặc hướng dẫn từng lệnh có thể copy-paste.
- Mỗi snapshot VM MUST có snapshot note trong repo: tên VM, tên snapshot, ngày, trạng thái, những gì
  đã thay đổi so với snapshot trước.
- KHÔNG có cấu hình tay nào được phép tồn tại mà không ghi lại. Nếu lỡ cấu hình qua GUI, MUST
  export/ghi lại vào repo trước khi coi thay đổi đó là hợp lệ.
- Một thành viên khác MUST có thể dựng lại lab từ repo + ISO/OVA gốc mà không cần hỏi tác giả.

**Lý do**: hội đồng chấm và nhóm đấu nối cần dựng lại được; cấu hình tay là nguồn lỗi không truy vết.

### III. Log về Wazuh mới là xong (NON-NEGOTIABLE)

- Mọi thành phần trong lab MUST sinh log (system, auth, ứng dụng, firewall, web access/error, …).
- Log MUST được thu về Wazuh (qua Wazuh agent, syslog, hoặc integration) và hiển thị được trên
  Wazuh Dashboard / truy vấn được qua Indexer.
- Một thành phần chỉ được coi là "hoàn thành" khi đã chứng minh: sự kiện phát sinh trên thành phần
  → event/alert tương ứng xuất hiện trong Wazuh.
- Không có log đến Wazuh = chưa xong, bất kể thành phần đã chạy được hay chưa.

**Miễn trừ duy nhất — máy attacker (`kali01`)**: `kali01` mô phỏng tác nhân **bên ngoài tổ chức**, không
phải tài sản được giám sát, nên được miễn yêu cầu gửi log về Wazuh, với điều kiện:

- KHÔNG mở bất kỳ luồng nào (gồm agent 1514/1515, syslog) từ vùng WAN/attacker hay Internal tới SOC/Mgmt
  chỉ để phục vụ `kali01`; ma trận chính sách vùng giữ nguyên.
- Bằng chứng phía attacker (nguyên tắc IV) MUST được lưu tay vào `evidence/`: output lệnh có mốc thời gian
  UTC và pcap của phiên tấn công khi kịch bản cần chứng minh lưu lượng.
- Hành vi của `kali01` MUST được quan sát qua log của các tài sản bị nhắm (firewall, WAF, web server,
  domain controller); miễn trừ không áp dụng cho bất kỳ thành phần nào khác.

**Lý do**: giá trị của hạ tầng SOC nằm ở khả năng quan sát; thành phần không có log là điểm mù. Attacker
không phải tài sản của tổ chức — trong thực tế SOC không có log của kẻ tấn công — và mở luồng log từ
vùng attacker vào SOC sẽ làm yếu phân vùng mạng.

### IV. Có bằng chứng kiểm chứng cho mỗi yêu cầu

- Mỗi yêu cầu (requirement) trong spec MUST có ít nhất một kiểm chứng: test chức năng hoặc
  attack-simulation (ví dụ brute-force SSH, SQLi/XSS vào DVWA, port scan, …).
- Mỗi kiểm chứng MUST có bằng chứng lưu trong repo: ảnh chụp màn hình và/hoặc trích log/alert
  (JSON), kèm lệnh đã chạy, thời điểm, và rule ID Wazuh kích hoạt (nếu có).
- Bằng chứng MUST truy ngược được về requirement ID tương ứng.
- Bằng chứng MUST được che (redact) mật khẩu/token trước khi commit.

**Lý do**: đồ án được chấm bằng bằng chứng; "chạy được trên máy em" không phải bằng chứng.

### V. Interface rõ ràng cho nhóm SOAR / AI agent

- Repo MUST công bố một tài liệu interface duy nhất, luôn cập nhật, gồm:
  - Wazuh API (endpoint, port, cách xác thực) và Indexer API nếu nhóm khác cần.
  - Định dạng alert (JSON schema/ví dụ thực tế, các trường quan trọng: rule.id, rule.level,
    agent, data.srcip, timestamp, …) và kênh nhận alert (API polling, webhook/integration, …).
  - Tài khoản/quyền cấp cho nhóm khác (tên role, quyền tối thiểu — least privilege); mật khẩu
    KHÔNG ghi trong tài liệu, chỉ tham chiếu biến trong `.env`.
  - Bảng địa chỉ IP/hostname/port của mọi VM và dịch vụ.
  - Kênh tích hợp từ máy khác (nguyên tắc I): loại kênh, cách xác thực, allowlist IP/port/chiều,
    endpoint webhook của nhóm SOAR/AI, và cách bật/tắt kênh.
- Mọi thay đổi phá vỡ interface (đổi IP, port, schema, quyền) MUST được ghi changelog và thông
  báo cho nhóm đấu nối trước khi áp dụng.
- Xây dựng SOAR, playbook, hay AI agent nằm NGOÀI phạm vi; repo này chỉ cung cấp điểm đấu nối và
  dữ liệu mẫu để họ kiểm thử.

**Lý do**: đồ án nhóm chỉ thành công khi các phần ghép được với nhau; interface mơ hồ gây trễ tích hợp.

### VI. Bảo mật lab và bí mật (NON-NEGOTIABLE)

- KHÔNG commit mật khẩu, API key, token, private key, certificate key, hay file `.env` thật.
- Mọi bí mật MUST đọc từ `.env` (bị `.gitignore`); repo MUST có `.env.example` liệt kê đủ biến với
  giá trị giả.
- Mật khẩu mặc định của sản phẩm (Wazuh `admin/admin`, DVWA, …) MUST được đổi khi dựng lab.
- DVWA và mọi ứng dụng có lỗ hổng cố ý MUST chỉ đặt trong vùng mạng cô lập dành riêng, không được
  NAT/port-forward ra ngoài host.
- Nếu lỡ commit bí mật: MUST xoay (rotate) bí mật đó ngay và ghi nhận sự cố.

**Lý do**: repo có thể được nộp/công khai; lộ bí mật hoặc lộ DVWA ra ngoài là lỗi bảo mật thật.

### VII. Tiết kiệm tài nguyên host

- Host có RAM/CPU hạn chế; mọi lựa chọn MUST ưu tiên VM nhẹ: bản server/minimal không GUI
  (Ubuntu Server, Alpine, …), chỉ cài GUI khi thật sự cần (ví dụ endpoint Windows).
- Mỗi VM MUST có cấu hình tài nguyên (vCPU, RAM, disk) ghi trong repo, và tổng tài nguyên các VM
  chạy đồng thời MUST vừa với host (chừa tối thiểu một phần RAM cho host OS).
- Ưu tiên gộp dịch vụ hợp lý (ví dụ Wazuh all-in-one) thay vì tách nhiều VM nếu không phục vụ mục
  đích kiểm chứng.
- Thêm VM mới MUST có lý do rõ ràng trong spec/plan.

**Lý do**: lab chạy trên một máy cá nhân; quá tải làm lab chậm, mất log, và không demo được.

### VIII. Ngôn ngữ tài liệu

- Tài liệu (README, spec, plan, hướng dẫn, báo cáo, snapshot notes) MUST viết bằng tiếng Việt.
- Lệnh, đoạn config, tên file, tên biến, log, tên rule, thông báo lỗi MUST giữ nguyên tiếng Anh,
  đặt trong code block hoặc `inline code`.
- Thuật ngữ kỹ thuật phổ biến (agent, manager, decoder, rule, alert, snapshot, …) được giữ nguyên
  tiếng Anh, không dịch gượng.

**Lý do**: báo cáo đồ án bằng tiếng Việt, nhưng lệnh/config phải chạy được nguyên văn.

## Ràng buộc kỹ thuật & phạm vi

- **Nền tảng ảo hoá**: VMware Workstation trên host Windows. Không dùng cloud cho các thành phần lab.
- **SIEM trung tâm**: Wazuh (manager + indexer + dashboard) là đích đến duy nhất của log.
- **Trong phạm vi**: dựng VM, mạng ảo, firewall/router, endpoint, máy tấn công, DVWA, Wazuh,
  thu thập log, rule/decoder tuỳ chỉnh, attack-simulation, tài liệu interface.
- **Ngoài phạm vi**: SOAR (playbook, response tự động), AI agent phân tích/triage alert. Repo này
  không chứa code của các phần đó.
- **Phiên bản**: phiên bản OS, Wazuh và các công cụ MUST được ghi cụ thể (không dùng "latest" mơ hồ)
  để đảm bảo tái lập.

## Quy trình làm việc & Definition of Done

Quy trình theo Spec Kit: `/speckit-specify` → `/speckit-plan` → `/speckit-tasks` → `/speckit-implement`.
Bước "Constitution Check" trong plan MUST đối chiếu với tất cả nguyên tắc I–VIII.

Một requirement/task chỉ được đánh dấu **DONE** khi thoả toàn bộ:

1. Chạy trong mạng ảo cô lập, không có kết nối ra mạng thật ngoài kênh tích hợp SOAR/AI đã được
   allowlist; kiểm tra tự động trạng thái NIC NAT của `wazuh01` PASS; nếu có đụng tới kênh thì kiểm
   thử ACL, drift check, chặn egress của `wazuh01` và log truy cập kênh đã được kiểm chứng (I).
2. Cấu hình/script/snapshot note đã nằm trong repo (II).
3. Log của thành phần đã xuất hiện trong Wazuh (III).
4. Có bằng chứng (ảnh/log + lệnh) liên kết với requirement ID (IV).
5. Tài liệu interface đã cập nhật nếu có thay đổi IP/port/API/schema/quyền (V).
6. Không có bí mật trong commit; `.env.example` đã cập nhật nếu thêm biến mới (VI).
7. Tài nguyên VM đã ghi lại và vừa với host (VII).
8. Tài liệu viết tiếng Việt, lệnh/config giữ tiếng Anh (VIII).

## Governance

- Constitution này có hiệu lực cao hơn mọi quy ước khác trong repo. Spec, plan, tasks MUST tuân
  thủ; vi phạm MUST được ghi rõ trong mục "Complexity Tracking" của plan kèm lý do và phương án
  thay thế đã bị loại.
- **Sửa đổi**: mọi thay đổi constitution MUST thực hiện qua `/speckit-constitution`, có Sync Impact
  Report, và được thành viên phụ trách hạ tầng đồng ý; thay đổi ảnh hưởng interface (V) MUST báo
  cho nhóm SOAR/AI.
- **Versioning** (semantic):
  - MAJOR: bỏ hoặc định nghĩa lại một nguyên tắc theo cách không tương thích.
  - MINOR: thêm nguyên tắc/mục mới hoặc mở rộng đáng kể hướng dẫn.
  - PATCH: làm rõ câu chữ, sửa lỗi chính tả, không đổi ngữ nghĩa.
- **Kiểm tra tuân thủ**: trước mỗi mốc nộp/demo, rà soát checklist Definition of Done cho mọi
  requirement; `/speckit-analyze` được dùng để phát hiện mâu thuẫn giữa spec/plan/tasks và
  constitution.

**Version**: 4.1.0 | **Ratified**: 2026-11-24 | **Last Amended**: 2026-11-24
