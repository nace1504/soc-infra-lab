<#
.SYNOPSIS
  Tự kiểm lab-netcheck.ps1 (nhánh đúng + sai) trên wazuh01 đang chạy — sau SP5 (carrier qua SSH thay readVariable).

.DESCRIPTION
  Phạm vi -Vms wazuh01 (lab chưa đủ 5 VM). Mỗi ca: đặt trạng thái → chạy lab-netcheck → so exit code + mục
  PASS/FAIL kỳ vọng. Không cần sudo. Bộ lọc egress của wazuh01 đã áp (T008) nên cắm NIC NAT ở đây không mở
  đường ra (không phải cửa sổ provisioning). Kết thúc LUÔN ngắt NIC NAT và xoá state giả.
    A  NIC NAT cắm                    → Run PASS
    B  NIC NAT ngắt                   → Run FAIL wazuh01/ethernet1-connected
    C  SSH tới đích sai (không đọc được carrier) → FAIL nat-state-readable, NIC bị COI LÀ kết nối (an toàn)
    D  web01 .vmx bản sao startConnected=TRUE → FAIL vmx-startConnected-false (VM không phải kênh)
    D2 wazuh01 .vmx bản sao startConnected=TRUE → mục vmx-startConnected-false PASS (ngoại lệ kênh, 2026-11-30)
    E  Provision -Vm web01 (state giả), NIC NAT cắm  → FAIL wazuh01/ethernet1-disconnected
    F  Provision -Vm web01 (state giả), NIC NAT ngắt → PASS
  Bằng chứng: evidence/T010/<ts>/lab-netcheck-selftest.txt

.EXAMPLE
  .\tests\host\lab-netcheck-selftest.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\..\scripts\host\LabCommon.psm1') -Force
Initialize-LabConsole

$labEnv = Read-LabEnv
$repo = Get-LabRepoRoot
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vmx = (Resolve-Path -LiteralPath (Get-LabVmxPath -LabEnv $labEnv -Vm 'wazuh01')).Path
$nc = Join-Path $PSScriptRoot 'lab-netcheck.ps1'
$stateFile = Join-Path $repo '.lab-state\provision.json'
if (Test-Path $stateFile) { throw "Đang có cửa sổ provisioning thật ($stateFile) — không chạy self-test." }
$running = @(Get-RunningVmxPaths -Vmrun $vmrun)
if (@($running | Where-Object { $_ -and ($_ -ine $vmx) }).Count -gt 0) { throw 'Có VM khác đang chạy.' }
if (-not (Test-VmRunning -RunningPaths $running -VmxPath $vmx)) { throw 'wazuh01 chưa chạy.' }

$ts = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmm')
$ev = Join-Path $repo "evidence\T010\$ts"
New-Item -ItemType Directory -Force -Path $ev | Out-Null
$out = Join-Path $ev 'lab-netcheck-selftest.txt'
Set-LabUtf8File -Path $out -Text "### lab-netcheck self-test $ts (phạm vi -Vms wazuh01)`n"
$fails = 0
$tmpVmx = $null

function Set-Nic([bool]$on) {
    $a = if ($on) { 'connectNamedDevice' } else { 'disconnectNamedDevice' }
    Invoke-Vmrun -Vmrun $vmrun -Arguments @($a, $vmx, 'ethernet1') -AllowFail | Out-Null
    Start-Sleep -Seconds 4
}
function Test-Case([string]$id, [string]$desc, [int]$wantExit, [string[]]$wantPass, [string[]]$wantFail, [hashtable]$ncArgs) {
    $o = & $nc @ncArgs 6>&1 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ok = ($code -eq $wantExit)
    $why = @()
    if (-not $ok) { $why += "exit=$code (muốn $wantExit)" }
    foreach ($p in $wantPass) { if ($o -notmatch ('(?m)^' + [regex]::Escape($p) + '\s+PASS')) { $ok = $false; $why += "thiếu PASS $p" } }
    foreach ($f in $wantFail) { if ($o -notmatch ('(?m)^' + [regex]::Escape($f) + '\s+FAIL')) { $ok = $false; $why += "thiếu FAIL $f" } }
    $res = if ($ok) { 'ĐẠT' } else { "KHÔNG ĐẠT ($($why -join '; '))" }
    if (-not $ok) { $script:fails++ }
    Write-Host ("[{0}] {1} → {2}" -f $id, $desc, $res) -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' })
    Add-LabUtf8Line -Path $out -Text ("`n=== [{0}] {1} → {2} (exit {3})`n{4}" -f $id, $desc, $res, $code, ($o.Trim()))
}

try {
    Set-Nic $true
    Test-Case 'A' 'NIC NAT cắm, Run' 0 @('nat-state-readable:wazuh01/ethernet1', 'vmx-startConnected-false:wazuh01/ethernet1', 'wazuh01/ethernet1-connected') @() @{ Mode = 'Run'; Vms = @('wazuh01') }

    Set-Nic $false
    Test-Case 'B' 'NIC NAT ngắt, Run' 1 @('nat-state-readable:wazuh01/ethernet1') @('wazuh01/ethernet1-connected') @{ Mode = 'Run'; Vms = @('wazuh01') }

    Test-Case 'C' 'NIC NAT ngắt nhưng SSH tới đích sai → không đọc được carrier, coi là kết nối' 1 @('wazuh01/ethernet1-connected') @('nat-state-readable:wazuh01/ethernet1') @{ Mode = 'Run'; Vms = @('wazuh01'); EnvOverride = @{ WAZUH_SSH_TARGET = 'nguyen@10.10.40.250' } }

    # D (sửa 2026-11-30): VM không phải kênh (web01) với NIC NAT startConnected=TRUE → FAIL
    $webVmx = Get-LabVmxPath -LabEnv $labEnv -Vm 'web01'
    $tmpWeb = Join-Path $env:TEMP "selftest-web01-$ts.vmx"
    Copy-Item -LiteralPath $webVmx -Destination $tmpWeb
    Set-VmxSetting -Path $tmpWeb -Key 'ethernet1.startConnected' -Value 'TRUE'
    Test-Case 'D' 'web01 .vmx (bản sao) startConnected=TRUE' 1 @() @('vmx-startConnected-false:web01/ethernet1') @{ Mode = 'Run'; Vms = @('web01'); EnvOverride = @{ VMX_WEB01 = $tmpWeb } }
    Remove-Item -LiteralPath $tmpWeb -Force -ErrorAction SilentlyContinue

    # D2 (2026-11-30): wazuh01/ethernet1 startConnected=TRUE là ngoại lệ có chủ đích → mục này PASS
    # (NIC đang ngắt từ ca B nên ethernet1-connected vẫn FAIL → exit 1)
    $tmpVmx = Join-Path $env:TEMP "selftest-wazuh01-$ts.vmx"
    Copy-Item -LiteralPath $vmx -Destination $tmpVmx
    Set-VmxSetting -Path $tmpVmx -Key 'ethernet1.startConnected' -Value 'TRUE'
    Test-Case 'D2' 'wazuh01 .vmx (bản sao) startConnected=TRUE = ngoại lệ' 1 @('vmx-startConnected-false:wazuh01/ethernet1') @('wazuh01/ethernet1-connected') @{ Mode = 'Run'; Vms = @('wazuh01'); EnvOverride = @{ VMX_WAZUH01 = $tmpVmx } }

    New-Item -ItemType Directory -Force -Path (Split-Path $stateFile) | Out-Null
    Set-LabUtf8File -Path $stateFile -Text ('{"vm":"web01","opened_utc":"' + (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') + '","selftest":true}')
    Set-Nic $true
    Test-Case 'E' 'Provision -Vm web01, NIC NAT wazuh01 cắm' 1 @('provision-window-matches') @('wazuh01/ethernet1-disconnected') @{ Mode = 'Provision'; Vm = 'web01'; Vms = @('wazuh01') }
    Set-Nic $false
    Test-Case 'F' 'Provision -Vm web01, NIC NAT wazuh01 ngắt' 0 @('provision-window-matches', 'wazuh01/ethernet1-disconnected') @() @{ Mode = 'Provision'; Vm = 'web01'; Vms = @('wazuh01') }
}
finally {
    if (Test-Path $stateFile) { Remove-Item -Force $stateFile }
    if ($tmpVmx -and (Test-Path $tmpVmx)) { Remove-Item -Force $tmpVmx }
    Set-Nic $false
    $c = Get-LabNicCarrier -LabEnv $labEnv -Vm 'wazuh01'
    Add-LabUtf8Line -Path $out -Text "`n### Kết thúc: NIC NAT ngắt — $($c.Detail); .vmx startConnected=$((Read-VmxFile -Path $vmx)['ethernet1.startconnected'])"
}
$sum = if ($fails -eq 0) { 'TẤT CẢ ĐẠT (6/6)' } else { "$fails ca KHÔNG ĐẠT" }
Add-LabUtf8Line -Path $out -Text "### KẾT QUẢ: $sum"
Write-Host "`nlab-netcheck self-test: $sum — $out"
if ($fails -gt 0) { exit 1 }
