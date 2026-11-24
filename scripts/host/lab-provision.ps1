<#
.SYNOPSIS
  Mở/đóng cửa sổ provisioning (cài gói qua VMnet NAT) cho đúng một VM — constitution v4.0.0, research R-02.

.DESCRIPTION
  -Open, VM khác wazuh01:
     1. Từ chối nếu đã có cửa sổ mở.
     2. NGẮT wazuh01/ethernet1 (nếu wazuh01 đang chạy) — VMnet NAT lúc này chỉ phục vụ VM đang provisioning.
     3. Yêu cầu kali01 tắt (trừ khi chính nó là VM provisioning).
     4. Kết nối <VM>/ethernet1 (NIC provisioning trên VMnet NAT; VM phải đang chạy).
     5. Ghi state + snapshot note; chạy lab-netcheck.ps1 -Mode Provision -Vm <VM> (FAIL → đóng lại).
  -Open, VM là wazuh01:
     NIC NAT của wazuh01 là NIC của chính nó; chỉ ghi state + snapshot note và nhắc chạy
     `harden-egress.sh --open-apt` trong guest (mở tạm egress cho apt). Kiểm tra: chỉ wazuh01 trên VMnet NAT.
  -Close:
     VM khác wazuh01: ngắt <VM>/ethernet1. wazuh01: nhắc chạy `harden-egress.sh --close` + egress-check.
     Xoá state, ghi snapshot note. NIC của wazuh01 KHÔNG tự kết nối lại — chạy lab-up.ps1 để bật profile.

.EXAMPLE
  .\scripts\host\lab-provision.ps1 -Vm web01 -Open
  .\scripts\host\lab-provision.ps1 -Vm web01 -Close
#>
[CmdletBinding(DefaultParameterSetName = 'Open')]
param(
    [Parameter(Mandatory = $true)][ValidateSet('wazuh01', 'web01', 'kali01')][string]$Vm,
    [Parameter(ParameterSetName = 'Open', Mandatory = $true)][switch]$Open,
    [Parameter(ParameterSetName = 'Close', Mandatory = $true)][switch]$Close,
    [string]$Reason = ''
)
# fw01 (OPNsense) và dc01 (Windows) không provisioning qua NAT: gói/ISO tải trên host,
# đưa vào bằng vmrun CopyFileFromHostToGuest (R-02).

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole   # giải mã output ssh.exe/vmrun bằng UTF-8 (PS 5.1)

$labEnv = Read-LabEnv
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$channelVm = Get-LabChannelVm
$channelNic = Get-LabChannelNic
$repo = Get-LabRepoRoot
$running = Get-RunningVmxPaths -Vmrun $vmrun
$targetVmx = Get-LabVmxPath -LabEnv $labEnv -Vm $Vm
$wVmx = Get-LabVmxPath -LabEnv $labEnv -Vm $channelVm
$provNic = 'ethernet1'

if ($Open) {
    $prov = Get-ProvisionState
    if ($null -ne $prov) { throw "Đã có cửa sổ mở cho '$($prov.vm)' từ $($prov.opened_utc)." }

    if ($Vm -ne $channelVm) {
        if (Test-VmRunning -RunningPaths $running -VmxPath $wVmx) {
            Write-Host "ngắt $channelVm/$channelNic (kênh tích hợp tạm dừng trong cửa sổ provisioning)"
            Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $wVmx, $channelNic) | Out-Null
        }
        if ($Vm -ne 'kali01') {
            $kaliVmx = Get-LabVmxPath -LabEnv $labEnv -Vm 'kali01'
            if ((Test-Path $kaliVmx) -and (Test-VmRunning -RunningPaths $running -VmxPath $kaliVmx)) {
                throw 'kali01 đang chạy — tắt kali01 trước khi mở cửa sổ provisioning.'
            }
        }
        if (-not (Test-VmRunning -RunningPaths $running -VmxPath $targetVmx)) {
            throw "$Vm phải đang chạy để kết nối $provNic."
        }
        $nat = @(Get-VmxNics -Vmx (Read-VmxFile -Path $targetVmx) | Where-Object { $_.Nic -eq $provNic -and $_.IsNat })
        if ($nat.Count -eq 0) { throw "$Vm không có $provNic trên VMnet NAT (xem data-model §2)." }
    }

    $state = Set-ProvisionState -Vm $Vm
    if ($Vm -ne $channelVm) {
        Write-Host "connect $Vm/$provNic"
        Invoke-Vmrun -Vmrun $vmrun -Arguments @('connectNamedDevice', $targetVmx, $provNic) | Out-Null
    }
    Add-SnapshotNote -Vm $Vm -Text ("mở cửa sổ NAT provisioning ({0}) {1}" -f $state.opened_utc, $Reason)

    & (Join-Path $repo 'tests\host\lab-netcheck.ps1') -Mode Provision -Vm $Vm
    if ($LASTEXITCODE -ne 0) {
        if ($Vm -ne $channelVm) {
            Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $targetVmx, $provNic) -AllowFail | Out-Null
        }
        Clear-ProvisionState
        Add-SnapshotNote -Vm $Vm -Text 'cửa sổ bị huỷ: lab-netcheck -Mode Provision FAIL'
        throw 'lab-netcheck -Mode Provision FAIL — cửa sổ đã đóng.'
    }
    if ($Vm -eq $channelVm) {
        Write-Host "Trong wazuh01: sudo /opt/soc-lab/scripts/wazuh01/harden-egress.sh --open-apt" -ForegroundColor Yellow
    }
    Write-Host "Cửa sổ provisioning mở cho $Vm. Xong việc: lab-provision.ps1 -Vm $Vm -Close" -ForegroundColor Green
    exit 0
}

# Close
$prov = Get-ProvisionState
if ($null -eq $prov -or $prov.vm -ne $Vm) {
    Write-Warning "Không có cửa sổ đang mở cho $Vm (state: $(if ($prov) { $prov.vm } else { 'trống' })). Vẫn ngắt NIC cho chắc."
}
if ($Vm -ne $channelVm) {
    if (Test-VmRunning -RunningPaths $running -VmxPath $targetVmx) {
        Write-Host "ngắt $Vm/$provNic"
        Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $targetVmx, $provNic) -AllowFail | Out-Null
        # Xác nhận bằng carrier trong guest (SP5: vmrun không phản ánh trạng thái kết nối)
        Start-Sleep -Seconds 3
        $c = Get-LabNicCarrier -LabEnv $labEnv -Vm $Vm
        if ($c.Carrier -eq $false) { Write-Host "xác nhận: $($c.Detail)" }
        else { Write-Host "CẢNH BÁO: chưa xác nhận được $Vm/$provNic đã ngắt — $($c.Detail). Kiểm tay (lab-netcheck)!" -ForegroundColor Red }
    }
    # Đảm bảo lần khởi động sau NIC provisioning không tự gắn vào VMnet NAT
    if (-not (Test-VmRunning -RunningPaths $running -VmxPath $targetVmx)) {
        Set-VmxSetting -Path $targetVmx -Key "$provNic.startConnected" -Value 'FALSE'
    }
} else {
    Write-Host "Trong wazuh01: sudo /opt/soc-lab/scripts/wazuh01/harden-egress.sh --close && sudo /opt/soc-lab/tests/wazuh01/egress-check.sh" -ForegroundColor Yellow
}
Clear-ProvisionState
Add-SnapshotNote -Vm $Vm -Text ("đóng cửa sổ NAT provisioning {0}" -f $Reason)
Write-Host "Đã đóng cửa sổ. Bật lại lab (và kênh tích hợp) bằng lab-up.ps1 -ProfileName <profile>." -ForegroundColor Green
