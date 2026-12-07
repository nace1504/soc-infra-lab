# Feasibility Study — Khảo sát tính khả thi

> Hồi cứu 07/12/2026. Trước khi dựng lab đầy đủ, nhóm đã chạy 5 "spike" (thử nghiệm nhỏ, có giới hạn
> thời gian) để kiểm các giả định kỹ thuật rủi ro nhất — đúng tinh thần feasibility study nhưng ở mức
> kỹ thuật chi tiết thay vì khảo sát thị trường/tài chính.

## 1. Mục đích

Trước khi cam kết kiến trúc (đặc biệt kênh tích hợp SOAR/AI và cơ chế bật/tắt NIC theo profile), kiểm
chứng các giả định có rủi ro kỹ thuật cao nhất bằng thử nghiệm thực tế trên chính máy host, thay vì chỉ
dựa vào tài liệu.

## 2. Các spike đã chạy và kết luận

| Spike | Giả định cần kiểm | Kết quả | Trạng thái |
|---|---|---|---|
| **SP1** — Egress theo cgroup | iptables/cgroup v2 lọc được outbound chỉ cho tiến trình `tailscaled` trên NIC NAT của `wazuh01` | Đạt: cgroup v2 thuần, `iptables -m cgroup --path` hoạt động đúng trên kernel 5.15, kiểm trong netns tạm không đụng firewall thật | ✅ ĐẠT (24/11/2026) |
| **SP2** — DNS khi egress bị chặn | `tailscaled` vẫn kết nối được dù DNS hệ thống không ra ngoài (dùng DERP map lưu sẵn + bootstrap DNS qua HTTPS) | Đạt | ✅ ĐẠT (24/11/2026) |
| **SP3** — VMware chỉ có 1 VMnet NAT | VMware Workstation trên host chỉ có một VMnet NAT (VMnet8) khả dụng | Đạt → quyết định kiến trúc "VMnet8 dùng chung có kiểm soát" | ✅ ĐẠT (24/11/2026) |
| **SP4** — Giới hạn gói Tailscale miễn phí | Gói Free đủ seat/tagged resource cho 2 bên (hạ tầng + SOAR) | Đạt một phần: 1/6 seat, 0/50 tagged resource dùng — đủ dư; T006 (ACL deny-all) chưa chạy tại thời điểm spike | ⏳ Đạt với điều kiện, hoàn thiện ở giai đoạn sau |
| **SP5** — `vmrun` đọc trạng thái NIC runtime | `vmrun readVariable` phản ánh đúng trạng thái connect/disconnect của NIC khi VM đang chạy | **Không đạt** — phải chuyển sang nhánh dự phòng: kiểm tra qua SSH (carrier state) thay vì `vmrun` | ❌ KHÔNG ĐẠT → đã có phương án thay thế |

Chi tiết từng spike, bằng chứng thô: `docs/01-ky-thuat/spikes/SP1-cgroup-egress.md` … `SP5-vmrun-nic.md`,
`evidence/SPIKE-SP*/`.

## 3. Đánh giá khả thi tổng thể

- **Khả thi về kỹ thuật**: 4/5 giả định rủi ro cao được xác nhận đạt trực tiếp; 1/5 (SP5) không đạt
  nhưng có phương án thay thế khả thi (SSH carrier-state check) nên không chặn tiến độ.
- **Khả thi về tài nguyên**: phát hiện sau khi đã bắt đầu triển khai (26/11/2026) — RAM khả dụng thực tế
  chỉ 13,7 GB, không phải 16 GB như giả định ban đầu trong spec. Quyết định thu hẹp phạm vi (1
  profile/lúc, bỏ S3) được đưa ra dựa trên dữ liệu đo thực tế này — xem `docs/01-ky-thuat/decisions.md`.
- **Khả thi về thời gian**: ràng buộc bởi thời hạn đồ án; một số tiêu chí thành công định lượng
  (SC-002…SC-013) được đánh giá là không khả thi trong thời hạn và chuyển sang DEFERRED có ghi chú rõ
  trong spec.

## 4. Kết luận

Dự án được đánh giá khả thi để triển khai với phạm vi đã điều chỉnh (26/11/2026). Việc chạy spike trước
khi triển khai kiến trúc đầy đủ đã tránh được rủi ro lớn nhất (SP5 phát hiện sớm, có phương án thay thế
trước khi phụ thuộc vào `vmrun` cho cơ chế vận hành chính).

---
*Phase 1/8 — tiếp theo: `docs/03-phu-luc-pm-sdlc/phase1-khoi-tao-lap-ke-hoach/project-plan.md`.*
