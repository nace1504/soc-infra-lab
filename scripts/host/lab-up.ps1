<#
.SYNOPSIS
  Bật một run profile của lab và KẾT NỐI NIC NAT của wazuh01 (kênh Tailscale) — constitution v4.0.0.

.DESCRIPTION
  Thứ tự:
    1. Từ chối nếu đang có cửa sổ provisioning mở (lab-provision.ps1 -Close trước).
    2. Kiểm tra tổng RAM (memsize trong .vmx) của profile ≤ 12288 MB.
    3. Kiểm kali01 dual-homed: ethernet0=VMnet2, ethernet2=VMnet4 (không chuyển VMnet theo profile nữa — 2026-11-30).
    4. Khởi động VM theo thứ tự fw01 → wazuh01 → các VM còn lại (nogui).
    5. Kết nối wazuh01/ethernet1 (vmrun connectNamedDevice).
    6. Chạy egress-check trong wazuh01 qua SSH (cgroup egress, ip_forward=0, prefs Tailscale, ufw khớp repo).
    6b. Chờ SSH các VM còn lại có đích SSH trong .env (web01, kali01; ≤ 300 s mỗi VM, Wait-LabSsh).
    7. Chạy lab-netcheck.ps1 -Mode Run.
    8. kali01 lab-vmnet4 (eth2): profile ad → nmcli up; profile khác → down (idempotent, qua sudo -n hẹp).
  Nếu bước 6 hoặc 7 FAIL: NGẮT wazuh01/ethernet1 và dừng với lỗi (thiếu biện pháp bù thì không được giữ kênh).

  -Stop: tắt các VM của profile (soft), không đổi trạng thái NIC trong .vmx.
  -DryRun: chỉ in kế hoạch và kiểm tra RAM, không khởi động gì.

.EXAMPLE
  .\scripts\host\lab-up.ps1 -ProfileName web
  .\scripts\host\lab-up.ps1 -ProfileName ad -DryRun
  .\scripts\host\lab-up.ps1 -ProfileName web -Stop
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('web', 'ad', 'integration')][string]$ProfileName,
    [switch]$Stop,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole   # giải mã output ssh.exe/vmrun bằng UTF-8 (PS 5.1)

$labEnv = Read-LabEnv
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vms = @(Get-LabProfileVms -ProfileName $ProfileName)
$channelVm = Get-LabChannelVm
$channelNic = Get-LabChannelNic
$repo = Get-LabRepoRoot

# Thứ tự khởi động: firewall, Wazuh, rồi phần còn lại
$order = @('fw01', 'wazuh01') + @($vms | Where-Object { $_ -ne 'fw01' -and $_ -ne 'wazuh01' })

if ($Stop) {
    [array]::Reverse($order)
    foreach ($name in $order) {
        $p = Get-LabVmxPath -LabEnv $labEnv -Vm $name
        Write-Host "stop $name"
        Invoke-Vmrun -Vmrun $vmrun -Arguments @('stop', $p, 'soft') -AllowFail | Out-Null
    }
    exit 0
}

# 1. Không chạy profile khi cửa sổ provisioning đang mở
$prov = Get-ProvisionState
if ($null -ne $prov) {
    throw "Cửa sổ provisioning đang mở cho '$($prov.vm)' (từ $($prov.opened_utc)). Chạy lab-provision.ps1 -Vm $($prov.vm) -Close trước."
}

# 2. Ngân sách RAM
$total = 0
foreach ($name in $vms) {
    $vmx = Read-VmxFile -Path (Get-LabVmxPath -LabEnv $labEnv -Vm $name)
    if (-not $vmx.ContainsKey('memsize')) { throw "$name.vmx không có memsize." }
    $total += [int]$vmx['memsize']
}
$limit = Get-LabRamLimitMb
Write-Host ("Profile '{0}': {1} — RAM {2} MB / giới hạn {3} MB" -f $ProfileName, ($vms -join ', '), $total, $limit)
if ($total -gt $limit) { throw "Tổng RAM $total MB vượt $limit MB (FR-029)." }
if ($DryRun) { Write-Host "DryRun: dừng ở đây."; exit 0 }

$running = Get-RunningVmxPaths -Vmrun $vmrun

# VM của profile khác còn chạy sẽ làm vượt ngân sách RAM → yêu cầu tắt trước
foreach ($name in @(Get-LabVmNames | Where-Object { $vms -notcontains $_ })) {
    $p = Get-LabVmxPath -LabEnv $labEnv -Vm $name
    if ((Test-Path $p) -and (Test-VmRunning -RunningPaths $running -VmxPath $p)) {
        throw "$name đang chạy nhưng không thuộc profile '$ProfileName'. Tắt nó trước (ngân sách RAM)."
    }
}

# 3. kali01 dual-homed (2026-11-30): ethernet0 = VMnet2 (WAN-sim), ethernet2 = VMnet4 (Internal) ở MỌI profile,
#    không chuyển VMnet nữa; trong guest net.ipv4.ip_forward=0 (/etc/sysctl.d/99-soc-no-forward.conf). Chỉ kiểm .vmx.
if ($vms -contains 'kali01') {
    $kaliVmx = Get-LabVmxPath -LabEnv $labEnv -Vm 'kali01'
    $kv = Read-VmxFile -Path $kaliVmx
    foreach ($want in (Get-LabKaliNics).GetEnumerator()) {
        $cur = $kv["$($want.Key).vnet"]
        if ($kv["$($want.Key).present"] -ne 'TRUE' -or $cur -ne $want.Value) {
            throw "kali01/$($want.Key) phải nối $($want.Value) (đang: present=$($kv["$($want.Key).present"]) vnet=$cur) — xem docs/network/vmnet-config.md (kali01 dual-homed)."
        }
    }
    Write-Host "kali01: dual-homed $(((Get-LabKaliNics).GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ')"
}

# 4. Khởi động
foreach ($name in $order) {
    $p = Get-LabVmxPath -LabEnv $labEnv -Vm $name
    if (Test-VmRunning -RunningPaths $running -VmxPath $p) { Write-Host "$name đã chạy"; continue }
    Write-Host "start $name"
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('start', $p, 'nogui') | Out-Null
}

# 5. Kết nối NIC kênh tích hợp
$wVmx = Get-LabVmxPath -LabEnv $labEnv -Vm $channelVm
Write-Host "connect $channelVm/$channelNic"
Invoke-Vmrun -Vmrun $vmrun -Arguments @('connectNamedDevice', $wVmx, $channelNic) | Out-Null

function Disconnect-Channel {
    param([string]$Reason)
    Write-Host "NGẮT $channelVm/${channelNic}: $Reason" -ForegroundColor Red
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $wVmx, $channelNic) -AllowFail | Out-Null
    # Xác nhận bằng carrier trong guest (SP5: vmrun readVariable không phản ánh trạng thái kết nối)
    Start-Sleep -Seconds 3
    $c = Get-LabNicCarrier -LabEnv $labEnv -Vm $channelVm
    if ($c.Carrier -eq $false) { Write-Host "xác nhận đã ngắt: $($c.Detail)" }
    else { Write-Host "CẢNH BÁO: chưa xác nhận được kênh đã ngắt — $($c.Detail). Ngắt tay: vmrun disconnectNamedDevice." -ForegroundColor Red }
}

# 6. Biện pháp bù trong wazuh01 (cgroup egress, ip_forward=0, prefs Tailscale, ufw khớp repo)
try { $ssh = Get-LabSshArgs -LabEnv $labEnv }
catch {
    Disconnect-Channel "cấu hình SSH tới wazuh01 lỗi ($($_.Exception.Message)) — không kiểm được biện pháp bù"
    throw 'Không kiểm được egress của wazuh01.'
}
# sudo -n: không bao giờ chờ mật khẩu; chỉ chạy được nhờ /etc/sudoers.d/soc-lab (bootstrap-opt.sh)
# --require-online 120: kênh chỉ coi là 'on' khi tailscaled thật sự online qua bộ lọc egress (C17)
# Chờ SSH wazuh01 sẵn sàng (≤ 300 s) trước egress-check: wazuh01 vừa bật mất ~1–2 phút mới nhận SSH; trước 2026-11-30
# egress-check chạy ngay → "Connection timed out" → FAIL → kênh bị ngắt dù wazuh01 không có lỗi gì.
# PS 5.1 + $ErrorActionPreference=Stop: stderr của ssh.exe (kể cả 2>$null) thành lỗi dừng script → tạm 'Continue',
# đánh giá bằng exit code (lỗi 2026-12-01: timeout lần đầu làm lab-up thoát thay vì chờ).
$deadline = (Get-Date).AddSeconds(300)
$eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
do {
    & ssh @($ssh.Args) -o ConnectTimeout=8 $ssh.Target 'true' 2>$null
    if ($LASTEXITCODE -eq 0) { break }
    Write-Host "chờ SSH $($ssh.Target)…"; Start-Sleep -Seconds 10
} while ((Get-Date) -lt $deadline)
$ErrorActionPreference = $eap
$checkCmd = 'sudo -n /opt/soc-lab/tests/wazuh01/egress-check.sh --require-online 120'
if ($labEnv.ContainsKey('WAZUH_EGRESS_CHECK') -and $labEnv['WAZUH_EGRESS_CHECK']) { $checkCmd = $labEnv['WAZUH_EGRESS_CHECK'] }
Write-Host "egress-check: ssh $($ssh.Target) $checkCmd"
& ssh @($ssh.Args) $ssh.Target $checkCmd
if ($LASTEXITCODE -ne 0) {
    Disconnect-Channel "egress-check FAIL (exit $LASTEXITCODE)"
    throw 'Biện pháp bù trên wazuh01 không đạt — kênh đã ngắt.'
}

# 6b. Chờ SSH các VM còn lại của profile (≤ 300 s mỗi VM) trước lab-netcheck — mở rộng c5330c0 (2026-12-01).
#     lab-netcheck đọc carrier NIC NAT qua SSH đúng MỘT lần; VM vừa boot chưa nhận SSH → "không đọc được carrier"
#     → FAIL (an toàn) → kênh bị ngắt oan. wazuh01 đã chờ ở trên. VM không có đích SSH trong .env (fw01, dc01) bỏ qua.
foreach ($name in @($vms | Where-Object { $_ -ne $channelVm })) {
    $vs = Get-LabVmSsh -LabEnv $labEnv -Vm $name
    if ($null -eq $vs) { continue }
    if (-not (Wait-LabSsh -Ssh $vs -TimeoutSec 300 -Label "$name ($($vs.Target))")) {
        Write-Host "CẢNH BÁO: SSH $name chưa sẵn sàng sau 300 s — lab-netcheck sẽ FAIL (an toàn)." -ForegroundColor Yellow
    }
}

# 7. Kiểm tra cô lập + trạng thái NIC
& (Join-Path $repo 'tests\host\lab-netcheck.ps1') -Mode Run
if ($LASTEXITCODE -ne 0) {
    Disconnect-Channel 'lab-netcheck -Mode Run FAIL'
    throw 'lab-netcheck FAIL — kênh đã ngắt.'
}

# 8. Card Internal của kali01 (eth2/lab-vmnet4): chỉ bật ở profile 'ad' (S7/S8 trực tiếp tới dc01); profile khác tắt
#    để kali → 10.10.30.0/24 đi qua fw01 (S6 sinh 1002xx). Lỗi ở bước này KHÔNG ngắt kênh (không phải biện pháp bù).
if ($vms -contains 'kali01') {
    $kState = if ($ProfileName -eq 'ad') { 'up' } else { 'down' }
    Write-Host "kali01: lab-vmnet4 → $kState"
    Write-Host (Set-LabKaliInternal -LabEnv $labEnv -State $kState)
}

Write-Host "Profile '$ProfileName' sẵn sàng; kênh tích hợp: on. Ghi 'integ_channel=on' vào evidence." -ForegroundColor Green
