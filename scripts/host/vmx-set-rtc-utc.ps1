<#
.SYNOPSIS
  Đặt rtc.diffFromUTC = "0" trong .vmx để RTC của guest chạy theo UTC (xem docs/01-ky-thuat/vm-build-notes.md).

.DESCRIPTION
  VMware Workstation mặc định cấp RTC cho guest theo giờ địa phương của host; guest Linux coi RTC là UTC
  → đồng hồ lệch đúng bằng múi giờ host (UTC+7 → +7 giờ). Phát hiện ở T003 (wazuh01).
  Thứ tự:
    1. Từ chối nếu có VM KHÁC (bất kỳ .vmx nào khác trong `vmrun list`) đang chạy.
    2. Nếu VM đích đang chạy: `vmrun stop <vmx> soft`, chờ tới khi tắt (≤ 180 s).
    3. Sao lưu .vmx thành <vmx>.bak-<UTC> (cạnh file, ngoài repo), ghi rtc.diffFromUTC = "0".
    4. -Start: `vmrun start <vmx> nogui`.
  Idempotent: nếu giá trị đã là "0" thì không ghi lại.

.EXAMPLE
  .\scripts\host\vmx-set-rtc-utc.ps1 -Vm wazuh01 -Start
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('fw01', 'wazuh01', 'web01', 'dc01', 'kali01')][string]$Vm,
    [switch]$Start
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force

$labEnv = Read-LabEnv
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vmx = (Resolve-Path -LiteralPath (Get-LabVmxPath -LabEnv $labEnv -Vm $Vm)).Path

# 1. Không có VM khác đang chạy
$running = @(Get-RunningVmxPaths -Vmrun $vmrun)
$others = @($running | Where-Object { $_ -and ($_ -ine $vmx) })
if ($others.Count -gt 0) { throw "Có VM khác đang chạy: $($others -join ', '). Tắt trước khi sửa .vmx." }

# 2. Tắt VM đích
if (Test-VmRunning -RunningPaths $running -VmxPath $vmx) {
    Write-Host "stop $Vm (soft)"
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('stop', $vmx, 'soft') | Out-Null
    $deadline = (Get-Date).AddSeconds(180)
    while (Test-VmRunning -RunningPaths @(Get-RunningVmxPaths -Vmrun $vmrun) -VmxPath $vmx) {
        if ((Get-Date) -gt $deadline) { throw "$Vm chưa tắt sau 180 s." }
        Start-Sleep -Seconds 3
    }
    Write-Host "$Vm đã tắt"
}

# 3. Ghi rtc.diffFromUTC
$cur = (Read-VmxFile -Path $vmx)['rtc.difffromutc']
if ($cur -eq '0') {
    Write-Host "rtc.diffFromUTC đã = 0 — không đổi"
} else {
    $bak = $vmx + '.bak-' + (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmmss-fff')
    Copy-Item -LiteralPath $vmx -Destination $bak
    Set-VmxSetting -Path $vmx -Key 'rtc.diffFromUTC' -Value '0'
    $after = (Read-VmxFile -Path $vmx)['rtc.difffromutc']
    if ($after -ne '0') { throw "Ghi rtc.diffFromUTC thất bại (đọc lại: '$after'); bản gốc: $bak" }
    Write-Host "rtc.diffFromUTC: '$cur' → '0' (backup: $bak)"
}

# 4. Khởi động lại
if ($Start) {
    Write-Host "start $Vm nogui"
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('start', $vmx, 'nogui') | Out-Null
}
