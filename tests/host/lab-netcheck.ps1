<#
.SYNOPSIS
  Kiểm tra cô lập mạng và trạng thái NIC NAT của lab (constitution v4.0.0, nguyên tắc I).

.DESCRIPTION
  -Mode Run        Lab đang chạy kịch bản:
                     * không VM nào có NIC bridged;
                     * wazuh01 đang chạy và wazuh01/ethernet1 (NIC NAT, kênh Tailscale) ĐANG KẾT NỐI;
                     * wazuh01 là VM DUY NHẤT có NIC kết nối trên VMnet NAT (VM khác đang chạy: NIC NAT ngắt;
                       VM khác đang tắt: NIC NAT có startConnected = FALSE để khởi động không tự gắn vào);
                     * không có cửa sổ provisioning đang mở.
  -Mode Provision  Đang trong cửa sổ provisioning của -Vm:
                     * không VM nào có NIC bridged;
                     * nếu -Vm khác wazuh01: wazuh01/ethernet1 ĐANG NGẮT (hoặc wazuh01 tắt), chỉ -Vm có NIC NAT
                       kết nối, kali01 tắt (trừ khi -Vm là kali01);
                     * nếu -Vm là wazuh01: chỉ wazuh01 có NIC trên VMnet NAT (NIC của nó dùng cho apt, xem R-02).

  Trả exit code 0 khi PASS, 1 khi FAIL. Không thay đổi gì trên VM.

.EXAMPLE
  .\tests\host\lab-netcheck.ps1 -Mode Run
  .\tests\host\lab-netcheck.ps1 -Mode Provision -Vm web01
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('Run', 'Provision')][string]$Mode,
    [ValidateSet('fw01', 'wazuh01', 'web01', 'dc01', 'kali01')][string]$Vm
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\..\scripts\host\LabCommon.psm1') -Force
Initialize-LabConsole   # giải mã output ssh.exe/vmrun bằng UTF-8 (PS 5.1)

if ($Mode -eq 'Provision' -and -not $Vm) { throw "-Mode Provision cần -Vm." }

$labEnv = Read-LabEnv
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$running = Get-RunningVmxPaths -Vmrun $vmrun
$channelVm = Get-LabChannelVm
$channelNic = Get-LabChannelNic

$results = New-Object System.Collections.ArrayList
function Add-Check {
    param([string]$Name, [bool]$Pass, [string]$Detail)
    [void]$results.Add([pscustomobject]@{ Check = $Name; Result = $(if ($Pass) { 'PASS' } else { 'FAIL' }); Detail = $Detail })
}

# Kết nối hiệu lực của NIC NAT trên từng VM: đang chạy → trạng thái runtime; đang tắt → startConnected trong .vmx
$natConnected = @{}
foreach ($name in Get-LabVmNames) {
    $vmxPath = Get-LabVmxPath -LabEnv $labEnv -Vm $name
    if (-not (Test-Path $vmxPath)) { Add-Check "vmx:$name" $false "không tìm thấy $vmxPath"; continue }
    $vmx = Read-VmxFile -Path $vmxPath
    $nics = @(Get-VmxNics -Vmx $vmx)
    $isRunning = Test-VmRunning -RunningPaths $running -VmxPath $vmxPath

    $bridged = @($nics | Where-Object { $_.IsBridged })
    Add-Check "no-bridged:$name" ($bridged.Count -eq 0) ("bridged: " + (($bridged | ForEach-Object { $_.Nic }) -join ','))

    $connectedNat = @()
    foreach ($n in @($nics | Where-Object { $_.IsNat })) {
        if ($isRunning) {
            $rt = Get-NicRuntimeConnected -Vmrun $vmrun -VmxPath $vmxPath -Nic $n.Nic
            if ($null -eq $rt) {
                Add-Check "nat-state-readable:$name/$($n.Nic)" $false "không đọc được trạng thái runtime (research R-20)"
                $connectedNat += $n.Nic   # không xác định được → coi là kết nối (an toàn)
            } elseif ($rt) { $connectedNat += $n.Nic }
        } elseif ($n.StartConnected) {
            $connectedNat += $n.Nic       # tắt nhưng sẽ tự gắn vào VMnet NAT khi khởi động
        }
    }
    $natConnected[$name] = [pscustomobject]@{ Running = $isRunning; Nics = $connectedNat }
}

$others = @(Get-LabVmNames | Where-Object { $_ -ne $channelVm })
$prov = Get-ProvisionState

if ($Mode -eq 'Run') {
    Add-Check 'no-open-provision-window' ($null -eq $prov) $(if ($prov) { "cửa sổ đang mở cho $($prov.vm) từ $($prov.opened_utc)" } else { '' })
    $w = $natConnected[$channelVm]
    Add-Check "$channelVm-running" ($null -ne $w -and $w.Running) ''
    Add-Check "$channelVm/$channelNic-connected" ($null -ne $w -and ($w.Nics -contains $channelNic)) 'kênh Tailscale phải kết nối khi lab chạy'
    foreach ($o in $others) {
        if ($natConnected.ContainsKey($o)) {
            $c = $natConnected[$o]
            Add-Check "only-$channelVm-on-nat:$o" ($c.Nics.Count -eq 0) ("NIC NAT kết nối: " + ($c.Nics -join ','))
        }
    }
} else {
    Add-Check 'provision-window-matches' ($null -ne $prov -and $prov.vm -eq $Vm) $(if ($prov) { "state: $($prov.vm)" } else { 'chưa mở cửa sổ (lab-provision.ps1 -Open)' })
    if ($Vm -ne $channelVm) {
        $w = $natConnected[$channelVm]
        Add-Check "$channelVm/$channelNic-disconnected" ($null -eq $w -or -not ($w.Nics -contains $channelNic)) 'kênh phải ngắt khi provisioning VM khác'
        foreach ($o in @(Get-LabVmNames | Where-Object { $_ -ne $Vm -and $_ -ne $channelVm })) {
            if ($natConnected.ContainsKey($o)) {
                Add-Check "only-$Vm-on-nat:$o" ($natConnected[$o].Nics.Count -eq 0) ("NIC NAT kết nối: " + ($natConnected[$o].Nics -join ','))
            }
        }
        if ($Vm -ne 'kali01' -and $natConnected.ContainsKey('kali01')) {
            Add-Check 'kali01-off' (-not $natConnected['kali01'].Running) 'kali01 phải tắt trong cửa sổ provisioning'
        }
    } else {
        foreach ($o in $others) {
            if ($natConnected.ContainsKey($o)) {
                Add-Check "only-$channelVm-on-nat:$o" ($natConnected[$o].Nics.Count -eq 0) ("NIC NAT kết nối: " + ($natConnected[$o].Nics -join ','))
            }
        }
    }
}

$results | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
$failed = @($results | Where-Object { $_.Result -eq 'FAIL' })
if ($failed.Count -gt 0) {
    Write-Host "lab-netcheck ($Mode): FAIL ($($failed.Count) mục)" -ForegroundColor Red
    exit 1
}
Write-Host "lab-netcheck ($Mode): PASS" -ForegroundColor Green
exit 0
