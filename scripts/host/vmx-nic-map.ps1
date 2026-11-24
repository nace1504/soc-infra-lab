<#
.SYNOPSIS
  In bảng NIC của một VM từ .vmx (ethernetN → VMnet → loại card → MAC → khe PCI) và (tuỳ chọn) đặt MAC TĨNH theo VMnet
  để đối chiếu chắc chắn với tên NIC trong guest (vd. em0..em3 trên console OPNsense). T022.

.DESCRIPTION
  -SetStaticMac (VM phải TẮT): ethernetN.addressType = "static", ethernetN.address = 00:50:56:0A:<VM>:<VMnet>
    (dải MAC tĩnh VMware 00:50:56:00:00:00–00:50:56:3F:FF:FF). Byte <VM>: fw01=01, wazuh01=02, web01=03, dc01=04, kali01=05;
    byte cuối = số VMnet (02..05, 08 cho NAT). Vd. fw01/VMnet5 = 00:50:56:0A:01:05. Lab cô lập, MAC không phải bí mật;
    bằng chứng vẫn che MAC theo quy ước chung.
  -ExpectVnets "VMnet2,VMnet3,VMnet4,VMnet5": FAIL nếu ethernet0..N không đúng thứ tự VMnet này.
  -NicType e1000|vmxnet3 (cùng -SetStaticMac): đặt ethernetN.virtualDev cho mọi NIC (e1000 → em(4), vmxnet3 → vmx(4)).

.EXAMPLE
  .\scripts\host\vmx-nic-map.ps1 -Vm fw01 -ExpectVnets VMnet2,VMnet3,VMnet4,VMnet5
  .\scripts\host\vmx-nic-map.ps1 -Vm fw01 -ExpectVnets VMnet2,VMnet3,VMnet4,VMnet5 -SetStaticMac -NicType e1000
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('fw01', 'wazuh01', 'web01', 'dc01', 'kali01')][string]$Vm,
    [string[]]$ExpectVnets,
    [switch]$SetStaticMac,
    [ValidateSet('e1000', 'vmxnet3')][string]$NicType
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole
$labEnv = Read-LabEnv
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vmxPath = (Resolve-Path -LiteralPath (Get-LabVmxPath -LabEnv $labEnv -Vm $Vm)).Path
$vmByte = @{ fw01 = '01'; wazuh01 = '02'; web01 = '03'; dc01 = '04'; kali01 = '05' }[$Vm]

function Get-NicRows {
    $v = Read-VmxFile -Path $vmxPath
    $rows = @()
    for ($i = 0; $i -lt 10; $i++) {
        $n = "ethernet$i"
        if (-not $v.ContainsKey("$n.present") -or $v["$n.present"].ToUpper() -ne 'TRUE') { continue }
        $type = $v["$n.connectiontype"]; $vnet = $v["$n.vnet"]
        if ($type -eq 'nat') { $vnet = 'VMnet8 (nat)' }
        $at = if ($v.ContainsKey("$n.addresstype")) { $v["$n.addresstype"] } else { 'generated' }
        $mac = if ($at -eq 'static') { $v["$n.address"] } elseif ($v.ContainsKey("$n.generatedaddress")) { $v["$n.generatedaddress"] } else { '(chưa sinh — bật VM một lần)' }
        $rows += [pscustomobject]@{
            NIC = $n; ConnType = $type; VMnet = $vnet
            Dev = $(if ($v.ContainsKey("$n.virtualdev")) { $v["$n.virtualdev"] } else { '(mặc định theo guestOS)' })
            AddrType = $at; MAC = $mac; PciSlot = $v["$n.pcislotnumber"]
            StartConnected = $(if ($v.ContainsKey("$n.startconnected")) { $v["$n.startconnected"] } else { 'TRUE (mặc định)' })
        }
    }
    return $rows
}

$v = Read-VmxFile -Path $vmxPath
Write-Host "VM $Vm — $vmxPath"
Write-Host ("guestOS = {0}; rtc.diffFromUTC = {1}" -f $v['guestos'], $(if ($v.ContainsKey('rtc.difffromutc')) { $v['rtc.difffromutc'] } else { '(chưa đặt)' }))

if ($SetStaticMac) {
    if (Test-VmRunning -RunningPaths @(Get-RunningVmxPaths -Vmrun $vmrun) -VmxPath $vmxPath) { throw "$Vm đang chạy — tắt VM trước khi sửa .vmx." }
    $bak = $vmxPath + '.bak-' + (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmmss-fff')
    Copy-Item -LiteralPath $vmxPath -Destination $bak
    foreach ($r in Get-NicRows) {
        $num = if ($r.VMnet -match '^VMnet(\d+)') { [int]$Matches[1] } else { throw "$($r.NIC): không xác định được VMnet ($($r.VMnet))" }
        $mac = ('00:50:56:0A:{0}:{1:X2}' -f $vmByte, $num)
        Set-VmxSetting -Path $vmxPath -Key "$($r.NIC).addressType" -Value 'static'
        Set-VmxSetting -Path $vmxPath -Key "$($r.NIC).address" -Value $mac
        if ($NicType) { Set-VmxSetting -Path $vmxPath -Key "$($r.NIC).virtualDev" -Value $NicType }
    }
    Write-Host "Đã đặt MAC tĩnh$(if ($NicType) { " + virtualDev=$NicType" }) (backup: $bak)" -ForegroundColor Green
}

$rows = @(Get-NicRows)
$rows | Format-Table -AutoSize | Out-String -Width 220 | Write-Host
$fail = 0
if ($ExpectVnets) {
    $exp = @($ExpectVnets | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
    for ($i = 0; $i -lt $exp.Count; $i++) {
        $r = $rows | Where-Object { $_.NIC -eq "ethernet$i" }
        if (-not $r) { Write-Host "FAIL ethernet${i}: không có (kỳ vọng $($exp[$i]))" -ForegroundColor Red; $fail++; continue }
        # Token "NAT" = connectionType nat (VMnet8 mặc định); còn lại = custom + đúng VMnetN
        $okNic = if ($exp[$i] -ieq 'NAT') { $r.ConnType -eq 'nat' } else { $r.ConnType -eq 'custom' -and $r.VMnet -eq $exp[$i] }
        if (-not $okNic) { Write-Host "FAIL ethernet${i}: $($r.ConnType)/$($r.VMnet) (kỳ vọng $(if ($exp[$i] -ieq 'NAT') { 'nat' } else { "custom/$($exp[$i])" }))" -ForegroundColor Red; $fail++ }
        else { Write-Host "PASS ethernet$i = $($exp[$i])" -ForegroundColor Green }
    }
    if ($rows.Count -ne $exp.Count) { Write-Host "FAIL: có $($rows.Count) NIC, kỳ vọng $($exp.Count) (không NIC NAT/bridged thừa)" -ForegroundColor Red; $fail++ }
}
if ($fail -gt 0) { exit 1 }
