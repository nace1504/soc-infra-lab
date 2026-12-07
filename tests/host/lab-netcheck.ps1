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

  Trạng thái NIC NAT (SP5, T010):
    * VM đang chạy → carrier trong guest đọc qua SSH trên NIC mgmt (Get-LabNicCarrier). KHÔNG dùng
      `vmrun readVariable` (chỉ trả giá trị .vmx tĩnh). Không đọc được carrier → FAIL mục nat-state-readable và
      coi NIC là ĐANG KẾT NỐI (an toàn).
    * VM đang tắt → `startConnected` trong .vmx (power cycle tuân theo giá trị này — T010).
    * Mục riêng vmx-startConnected-false: MỌI NIC NAT phải có startConnected = FALSE trong .vmx (chỉ
      lab-up/lab-provision cắm NIC bằng connectNamedDevice; reset/reboot guest giữ trạng thái đang có).
      Ngoại lệ duy nhất (2026-11-30): NIC kênh tích hợp của VM kênh (wazuh01/ethernet1) = TRUE → PASS có ghi chú.

  Trả exit code 0 khi PASS, 1 khi FAIL. Không thay đổi gì trên VM.

.EXAMPLE
  .\tests\host\lab-netcheck.ps1 -Mode Run
  .\tests\host\lab-netcheck.ps1 -Mode Provision -Vm web01
  .\tests\host\lab-netcheck.ps1 -Mode Run -Vms wazuh01        # chỉ kiểm VM đã dựng (khi lab chưa đủ 5 VM)
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('Run', 'Provision')][string]$Mode,
    [ValidateSet('fw01', 'wazuh01', 'web01', 'dc01', 'kali01')][string]$Vm,
    # Giới hạn phạm vi kiểm (mặc định cả 5 VM). Chỉ dùng khi lab chưa dựng đủ hoặc khi tự kiểm.
    [ValidateSet('fw01', 'wazuh01', 'web01', 'dc01', 'kali01')][string[]]$Vms,
    # CHỈ DÙNG CHO TEST (tests/host/lab-netcheck-selftest.ps1): ghi đè khoá .env, vd. @{ WAZUH_SSH_TARGET = '...' }
    [hashtable]$EnvOverride
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\..\scripts\host\LabCommon.psm1') -Force
Initialize-LabConsole   # giải mã output ssh.exe/vmrun bằng UTF-8 (PS 5.1)

if ($Mode -eq 'Provision' -and -not $Vm) { throw "-Mode Provision cần -Vm." }

$labEnv = Read-LabEnv
if ($EnvOverride) { foreach ($k in $EnvOverride.Keys) { $labEnv[$k] = $EnvOverride[$k] }; Write-Host "CẢNH BÁO: -EnvOverride (chế độ test): $($EnvOverride.Keys -join ', ')" -ForegroundColor Yellow }
$scope = if ($Vms) { @($Vms) } else { @(Get-LabVmNames) }
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$running = Get-RunningVmxPaths -Vmrun $vmrun
$channelVm = Get-LabChannelVm
$channelNic = Get-LabChannelNic

$results = New-Object System.Collections.ArrayList
function Add-Check {
    param([string]$Name, [bool]$Pass, [string]$Detail)
    [void]$results.Add([pscustomobject]@{ Check = $Name; Result = $(if ($Pass) { 'PASS' } else { 'FAIL' }); Detail = $Detail })
}

# Kết nối hiệu lực của NIC NAT trên từng VM: đang chạy → carrier qua SSH; đang tắt → startConnected trong .vmx
$natConnected = @{}
foreach ($name in $scope) {
    $vmxPath = Get-LabVmxPath -LabEnv $labEnv -Vm $name
    if (-not (Test-Path $vmxPath)) { Add-Check "vmx:$name" $false "không tìm thấy $vmxPath"; continue }
    $vmx = Read-VmxFile -Path $vmxPath
    $nics = @(Get-VmxNics -Vmx $vmx)
    $isRunning = Test-VmRunning -RunningPaths $running -VmxPath $vmxPath

    $bridged = @($nics | Where-Object { $_.IsBridged })
    Add-Check "no-bridged:$name" ($bridged.Count -eq 0) ("bridged: " + (($bridged | ForEach-Object { $_.Nic }) -join ','))

    $connectedNat = @()
    $natNics = @($nics | Where-Object { $_.IsNat })
    if ($natNics.Count -gt 1) { Add-Check "one-nat-nic:$name" $false "có $($natNics.Count) NIC NAT ($(($natNics | ForEach-Object { $_.Nic }) -join ',')) — mỗi VM tối đa 1 (carrier chỉ đo được 1 NIC/VM)" }
    foreach ($n in $natNics) {
        # Mục riêng: .vmx phải để FALSE (power cycle tuân theo giá trị này — T010)
        # Ngoại lệ có chủ đích (2026-11-27, docs/01-ky-thuat/network/vmnet-config.md "NIC NAT"): NIC kênh tích hợp của VM kênh
        # (wazuh01/ethernet1) để TRUE cho chế độ ổn định → PASS kèm ghi chú. Trước 2026-11-30 mục này FAIL nên
        # lab-up ngắt kênh mỗi lần chạy (rớt webhook). Mọi NIC NAT khác vẫn bắt buộc FALSE.
        $exempt = $n.StartConnected -and $name -eq $channelVm -and $n.Nic -eq $channelNic
        $detail = if ($exempt) { '.vmx startConnected = TRUE — ngoại lệ có chủ đích cho kênh tích hợp (vmnet-config.md)' }
                  elseif ($n.StartConnected) { '.vmx startConnected = TRUE → NIC tự cắm khi bật VM' } else { '' }
        Add-Check "vmx-startConnected-false:$name/$($n.Nic)" ((-not $n.StartConnected) -or $exempt) $detail
        if ($isRunning) {
            $c = Get-LabNicCarrier -LabEnv $labEnv -Vm $name
            if ($null -eq $c.Carrier) {
                Add-Check "nat-state-readable:$name/$($n.Nic)" $false "$($c.Detail) → coi là ĐANG KẾT NỐI"
                $connectedNat += $n.Nic   # không xác định được → coi là kết nối (an toàn)
            } else {
                Add-Check "nat-state-readable:$name/$($n.Nic)" $true $c.Detail
                if ($c.Carrier) { $connectedNat += $n.Nic }
            }
        } elseif ($n.StartConnected) {
            $connectedNat += $n.Nic       # tắt nhưng sẽ tự gắn vào VMnet NAT khi khởi động
        }
    }
    $natConnected[$name] = [pscustomobject]@{ Running = $isRunning; Nics = $connectedNat }
}

$others = @($scope | Where-Object { $_ -ne $channelVm })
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
        foreach ($o in @($scope | Where-Object { $_ -ne $Vm -and $_ -ne $channelVm })) {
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
