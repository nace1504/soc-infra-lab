# fw01 - MAC do VMware tu sinh (truoc khi dat MAC tinh)

Nguon: anh Hardware > Network Adapter > Advanced... (2026-11-24 19:26 gio may).
Cac MAC nay chi la tam: buoc 3 cua runbook T022 (vmx-nic-map.ps1) se dat lai MAC tinh 00:50:56:0A:01:<so VMnet>.
Sau buoc do, doi chieu tren console OPNsense theo MAC tinh, khong theo bang nay.

| Card VMware | VMnet | Vung | MAC tu sinh |
|---|---|---|---|
| Network Adapter (ethernet0) | VMnet2 | WAN | 00:50:56:38:49:34 |
| Network Adapter 2 (ethernet1) | VMnet3 | DMZ | 00:50:56:31:FC:0E |
| Network Adapter 3 (ethernet2) | VMnet4 | INT | 00:50:56:37:C0:19 |
| Network Adapter 4 (ethernet3) | VMnet5 | SOC/LAN | 00:50:56:27:9A:3E |

Trang thai: 4 card deu tick "Connect at power on"; Connected bi xam vi VM dang tat (binh thuong).
Con lai: xoa USB Controller, Sound Card (buoc 13).
