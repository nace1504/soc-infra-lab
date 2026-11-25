# Alias OPNsense trên `fw01` (T027)

Nguồn: data-model §1 (zone), §2 (VM), §4.1 (dịch vụ trong rule P01–P15). Tạo trên GUI *Firewall → Aliases* ngày
2026-11-25; kiểm bằng `pfctl -t <alias> -T show` + `config.xml` (`evidence/P3-fw01/20261125-1536/step5-checks.txt`,
ảnh `evidence/P3-fw01/20261125-1435/aliases.png`). Mọi alias: Enabled, Description `data-model §1/§2`.

| Name | Type | Content | Dùng trong |
|---|---|---|---|
| `LAB_WAN` | Network(s) | `10.10.10.0/24` | (tham chiếu; WAN-sim) |
| `LAB_DMZ` | Network(s) | `10.10.20.0/24` | P04, P05, P10 |
| `LAB_INT` | Network(s) | `10.10.30.0/24` | P05, P08, P10 |
| `LAB_SOC` | Network(s) | `10.10.40.0/24` | (tham chiếu) |
| `HOST_MGMT` | Host(s) | `10.10.40.1` | P10, P10k, P11 |
| `WAZUH` | Host(s) | `10.10.40.10` | P03, P07, P12 |
| `WEB01` | Host(s) | `10.10.20.10` | P01, P03 |
| `DC01` | Host(s) | `10.10.30.10` | P07 |
| `KALI01` | Host(s) | `10.10.10.66` | P10k |
| `TAILNET` | Network(s) | `100.64.0.0/10` | P15 |
| `NAT_VMNET` | Network(s) | `192.168.111.0/24` (= `NAT_VMNET_CIDR` trong `.env`) | P15 |
| `P_WEB` | Port(s) | `80`, `443` | P01 |
| `P_AGENT` | Port(s) | `1514`, `1515` | P03, P07 |
| `P_MGMT` | Port(s) | `22`, `3389`, `5985` | P10 |
| `P_FWMGMT` | Port(s) | `443`, `22` | P11 |
| `P_DNSNTP` | Port(s) | `53`, `123` | P04, P12 (thêm ở bước 6b) |

Đổi giá trị nào ở đây thì đổi cả data-model và chạy lại kiểm `pfctl -t … -T show`. `NAT_VMNET` phải theo giá trị thật của
VMnet8 (`lab-netcheck` so `.env` với cấu hình VMware).
