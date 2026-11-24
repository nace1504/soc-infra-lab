# LabCommon.psm1 — hàm dùng chung cho lab-up.ps1, lab-provision.ps1, lab-netcheck.ps1
# Tương thích Windows PowerShell 5.1. Không chứa bí mật; mọi đường dẫn/địa chỉ đọc từ .env.

Set-StrictMode -Version 2.0

$script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:StateDir = Join-Path $script:RepoRoot '.lab-state'
$script:ProvisionStateFile = Join-Path $script:StateDir 'provision.json'

# Tên VM trong lab và NIC dùng cho VMnet NAT trên từng VM.
# wazuh01/ethernet1 = NIC kênh tích hợp (Tailscale); các VM Linux khác có ethernet1 chỉ để provisioning.
$script:LabVms = @('fw01', 'wazuh01', 'web01', 'dc01', 'kali01')
$script:ChannelVm = 'wazuh01'
$script:ChannelNic = 'ethernet1'
$script:RamLimitMb = 12288

$script:LabProfiles = @{
    'web'         = @('fw01', 'wazuh01', 'web01', 'kali01')
    'ad'          = @('fw01', 'wazuh01', 'dc01', 'kali01')
    'integration' = @('fw01', 'wazuh01', 'web01', 'kali01')
}
# kali01/ethernet0 đổi VMnet theo profile (WAN-sim hoặc Internal — research R-10)
$script:KaliVnet = @{ 'web' = 'VMnet2'; 'ad' = 'VMnet4'; 'integration' = 'VMnet2' }

function Get-LabRepoRoot { return $script:RepoRoot }
function Get-LabProfileVms { param([string]$ProfileName) return $script:LabProfiles[$ProfileName] }
function Get-LabKaliVnet { param([string]$ProfileName) return $script:KaliVnet[$ProfileName] }
function Get-LabChannelVm { return $script:ChannelVm }
function Get-LabChannelNic { return $script:ChannelNic }
function Get-LabRamLimitMb { return $script:RamLimitMb }
function Get-LabVmNames { return $script:LabVms }

function Read-LabEnv {
    <# Đọc .env (KEY=VALUE, bỏ dòng trống và #). Thiếu .env thì dừng. #>
    $envFile = Join-Path $script:RepoRoot '.env'
    if (-not (Test-Path $envFile)) {
        throw ".env không tồn tại. Sao chép .env.example thành .env và điền giá trị."
    }
    $map = @{}
    foreach ($line in Get-Content -Path $envFile -Encoding UTF8) {
        $t = $line.Trim()
        if ($t -eq '' -or $t.StartsWith('#')) { continue }
        $idx = $t.IndexOf('=')
        if ($idx -lt 1) { continue }
        $k = $t.Substring(0, $idx).Trim()
        $v = $t.Substring($idx + 1).Trim().Trim('"')
        $map[$k] = $v
    }
    return $map
}

function Get-LabVmrunPath {
    param([hashtable]$LabEnv)
    if ($LabEnv.ContainsKey('VMRUN') -and $LabEnv['VMRUN']) { $p = $LabEnv['VMRUN'] }
    else { $p = 'C:\Program Files (x86)\VMware\VMware Workstation\vmrun.exe' }
    if (-not (Test-Path $p)) { throw "Không tìm thấy vmrun tại '$p' (đặt VMRUN trong .env)." }
    return $p
}

function Get-LabSshArgs {
    <#
      Tham số ssh/scp tới wazuh01 (không gồm đích): BatchMode, khoá riêng từ WAZUH_SSH_KEY (IdentitiesOnly),
      StrictHostKeyChecking=yes (host key phải có sẵn trong known_hosts — xem quickstart §0 khi dựng lại VM).
      Trả về @{ Target = 'user@host'; Args = @(...) }.
    #>
    param([hashtable]$LabEnv)
    if (-not $LabEnv.ContainsKey('WAZUH_SSH_TARGET') -or -not $LabEnv['WAZUH_SSH_TARGET']) {
        throw 'Thiếu WAZUH_SSH_TARGET trong .env (vd. nguyen@10.10.40.10).'
    }
    $target = $LabEnv['WAZUH_SSH_TARGET']
    if ($target -notmatch '^[a-z_][a-z0-9_-]{0,31}@[A-Za-z0-9.-]+$') { throw "WAZUH_SSH_TARGET không hợp lệ: '$target'" }
    $sshArgs = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=yes')
    if ($LabEnv.ContainsKey('WAZUH_SSH_KEY') -and $LabEnv['WAZUH_SSH_KEY']) {
        $key = [Environment]::ExpandEnvironmentVariables($LabEnv['WAZUH_SSH_KEY'])
        if (-not (Test-Path $key)) { throw "Không tìm thấy khoá SSH '$key' (WAZUH_SSH_KEY trong .env)." }
        $sshArgs += @('-i', $key, '-o', 'IdentitiesOnly=yes')
    }
    return @{ Target = $target; Args = $sshArgs }
}

function Get-LabVmxPath {
    <# Đường dẫn .vmx: biến VMX_<VM> trong .env, mặc định <VM_DIR>\<vm>\<vm>.vmx #>
    param([hashtable]$LabEnv, [string]$Vm)
    $key = 'VMX_' + $Vm.ToUpper()
    if ($LabEnv.ContainsKey($key) -and $LabEnv[$key]) { return $LabEnv[$key] }
    if (-not $LabEnv.ContainsKey('VM_DIR') -or -not $LabEnv['VM_DIR']) { throw "Thiếu VM_DIR trong .env." }
    return (Join-Path (Join-Path $LabEnv['VM_DIR'] $Vm) ($Vm + '.vmx'))
}

function Read-VmxFile {
    <# Trả về hashtable key → value (lower-case key) của file .vmx #>
    param([string]$Path)
    if (-not (Test-Path $Path)) { throw "Không tìm thấy $Path" }
    $map = @{}
    foreach ($line in Get-Content -Path $Path) {
        if ($line -match '^\s*([^=#\s]+)\s*=\s*"(.*)"\s*$') {
            $map[$Matches[1].ToLower()] = $Matches[2]
        }
    }
    return $map
}

function Set-VmxSetting {
    <# Ghi/ghi đè một key trong .vmx (VM phải đang tắt) #>
    param([string]$Path, [string]$Key, [string]$Value)
    $lines = @(Get-Content -Path $Path)
    $pattern = '^\s*' + [regex]::Escape($Key) + '\s*='
    $found = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match $pattern) { $lines[$i] = "$Key = `"$Value`""; $found = $true }
    }
    if (-not $found) { $lines += "$Key = `"$Value`"" }
    Set-Content -Path $Path -Value $lines -Encoding ASCII
}

function Get-VmxNics {
    <# Liệt kê NIC có mặt trong .vmx với kiểu kết nối và VMnet #>
    param([hashtable]$Vmx)
    $result = @()
    foreach ($k in $Vmx.Keys) {
        if ($k -match '^(ethernet\d+)\.present$' -and $Vmx[$k].ToUpper() -eq 'TRUE') {
            $nic = $Matches[1]
            $type = ''
            $vnet = ''
            $start = 'TRUE'
            if ($Vmx.ContainsKey("$nic.connectiontype")) { $type = $Vmx["$nic.connectiontype"].ToLower() }
            if ($Vmx.ContainsKey("$nic.vnet")) { $vnet = $Vmx["$nic.vnet"] }
            if ($Vmx.ContainsKey("$nic.startconnected")) { $start = $Vmx["$nic.startconnected"].ToUpper() }
            $isNat = ($type -eq 'nat') -or ($type -eq 'custom' -and $vnet -ieq 'VMnet8')
            $result += [pscustomobject]@{
                Nic = $nic; ConnectionType = $type; Vnet = $vnet
                StartConnected = ($start -eq 'TRUE'); IsNat = $isNat; IsBridged = ($type -eq 'bridged')
            }
        }
    }
    return $result
}

function Invoke-Vmrun {
    param([string]$Vmrun, [string[]]$Arguments, [switch]$AllowFail)
    $out = & $Vmrun -T ws @Arguments 2>&1
    $code = $LASTEXITCODE
    if ($code -ne 0 -and -not $AllowFail) {
        throw "vmrun $($Arguments -join ' ') thất bại (exit $code): $out"
    }
    return [pscustomobject]@{ ExitCode = $code; Output = ($out | Out-String).Trim() }
}

function Get-RunningVmxPaths {
    param([string]$Vmrun)
    $r = Invoke-Vmrun -Vmrun $Vmrun -Arguments @('list')
    $paths = @()
    foreach ($line in ($r.Output -split "`r?`n")) {
        if ($line -match '\.vmx\s*$') { $paths += (Resolve-Path -LiteralPath $line.Trim() -ErrorAction SilentlyContinue).Path }
    }
    return $paths
}

function Test-VmRunning {
    param([string[]]$RunningPaths, [string]$VmxPath)
    $full = (Resolve-Path -LiteralPath $VmxPath).Path
    foreach ($p in $RunningPaths) { if ($p -ieq $full) { return $true } }
    return $false
}

function Get-NicRuntimeConnected {
    <#
      Trạng thái kết nối lúc chạy của một NIC. connect/disconnectNamedDevice cập nhật biến runtime
      "<nic>.startConnected" — cần xác minh trên bản VMware đang dùng (research R-20). Trả $null nếu không đọc được.
    #>
    param([string]$Vmrun, [string]$VmxPath, [string]$Nic)
    $r = Invoke-Vmrun -Vmrun $Vmrun -Arguments @('readVariable', $VmxPath, 'runtimeConfig', "$Nic.startConnected") -AllowFail
    if ($r.ExitCode -ne 0 -or $r.Output -eq '') { return $null }
    return ($r.Output.Trim().ToUpper() -eq 'TRUE')
}

function Get-ProvisionState {
    if (-not (Test-Path $script:ProvisionStateFile)) { return $null }
    return (Get-Content -Path $script:ProvisionStateFile -Raw -Encoding UTF8 | ConvertFrom-Json)
}

function Set-ProvisionState {
    param([string]$Vm)
    if (-not (Test-Path $script:StateDir)) { New-Item -ItemType Directory -Path $script:StateDir | Out-Null }
    $obj = [pscustomobject]@{ vm = $Vm; opened_utc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
    $obj | ConvertTo-Json | Set-Content -Path $script:ProvisionStateFile -Encoding UTF8
    return $obj
}

function Clear-ProvisionState {
    if (Test-Path $script:ProvisionStateFile) { Remove-Item -Path $script:ProvisionStateFile -Confirm:$false }
}

$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Initialize-LabConsole {
    <#
      PowerShell 5.1 giải mã stdout của exe ngoài (ssh.exe, vmrun) bằng [Console]::OutputEncoding (mặc định code
      page OEM, vd. 437) → tiếng Việt UTF-8 từ VM thành mojibake ("ΓÇö"). Gọi ở đầu mọi script host đọc output ssh.
    #>
    [Console]::OutputEncoding = $script:Utf8NoBom
    $global:OutputEncoding = $script:Utf8NoBom
}

function ConvertTo-LabLf {
    param([string]$Text)
    return ($Text -replace "`r`n", "`n")
}

function Set-LabUtf8File {
    <# Ghi file UTF-8 KHÔNG BOM, xuống dòng LF (Set-Content -Encoding UTF8 của PS 5.1 thêm BOM + CRLF) #>
    param([string]$Path, [string]$Text)
    [IO.File]::WriteAllText($Path, (ConvertTo-LabLf $Text), $script:Utf8NoBom)
}

function Add-LabUtf8Line {
    <# Nối một dòng vào file, UTF-8 không BOM, LF #>
    param([string]$Path, [string]$Text)
    [IO.File]::AppendAllText($Path, (ConvertTo-LabLf $Text) + "`n", $script:Utf8NoBom)
}

function Invoke-LabSsh {
    <# Chạy lệnh trên wazuh01 qua SSH BatchMode (không tty); trả text đã Trim, $LASTEXITCODE giữ nguyên #>
    param([hashtable]$Ssh, [string]$Command)
    $o = & ssh @($Ssh.Args) $Ssh.Target $Command 2>&1
    return (($o | Out-String).Trim())
}

function Wait-LabSsh {
    <# Chờ SSH vào được (sau boot); trả $true/$false #>
    param([hashtable]$Ssh, [int]$TimeoutSec = 300)
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        & ssh @($Ssh.Args) $Ssh.Target 'true' 2>$null
        if ($LASTEXITCODE -eq 0) { return $true }
        Start-Sleep -Seconds 5
    }
    return $false
}

function Publish-Wazuh01Staging {
    <#
      Đưa configs/wazuh01-os, scripts/wazuh01, tests/wazuh01 + .env.wazuh01 (sinh từ .env, CHỈ khoá không bí mật)
      lên ~/soc-lab-staging của user quản trị (để bootstrap-opt.sh cài vào /opt/soc-lab root:root).
    #>
    param([hashtable]$LabEnv, [hashtable]$Ssh, [string]$Tag)
    $keys = @('WAZUH_MGMT_IFACE', 'WAZUH_NAT_IFACE', 'WAZUH_NAT_IP', 'NAT_VMNET_CIDR', 'NAT_VMNET_GW', 'SOAR_WEBHOOK_PORT')
    foreach ($k in $keys) { if (-not $LabEnv[$k]) { throw "Thiếu $k trong .env." } }
    $stage = Join-Path $env:TEMP "soc-lab-stage-$Tag"
    if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
    New-Item -ItemType Directory -Force -Path $stage | Out-Null
    foreach ($d in @('configs\wazuh01-os', 'scripts\wazuh01', 'tests\wazuh01')) {
        $dst = Join-Path $stage $d
        New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
        Copy-Item -Recurse -Force (Join-Path $script:RepoRoot $d) $dst
    }
    $lines = @("# .env.wazuh01 — sinh từ .env (chỉ khoá không bí mật) $Tag")
    foreach ($k in $keys) { $lines += "$k=$($LabEnv[$k])" }
    $lines += "WAZUH_ADMIN_USER=$($Ssh.Target.Split('@')[0])"
    Set-LabUtf8File -Path (Join-Path $stage '.env.wazuh01') -Text (($lines -join "`n") + "`n")
    Invoke-LabSsh -Ssh $Ssh -Command 'rm -rf ~/soc-lab-staging' | Out-Null
    & scp @($Ssh.Args) -r -q $stage "$($Ssh.Target):soc-lab-staging"
    if ($LASTEXITCODE -ne 0) { throw 'scp staging thất bại.' }
    Invoke-LabSsh -Ssh $Ssh -Command 'chmod 700 ~/soc-lab-staging && chmod 600 ~/soc-lab-staging/.env.wazuh01' | Out-Null
    Remove-Item -Recurse -Force $stage
}

function Add-SnapshotNote {
    <# Ghi một dòng vào docs/snapshots/<vm>.md (constitution II: snapshot notes) #>
    param([string]$Vm, [string]$Text)
    $dir = Join-Path $script:RepoRoot 'docs\snapshots'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $file = Join-Path $dir ($Vm + '.md')
    if (-not (Test-Path $file)) { Set-LabUtf8File -Path $file -Text "# Snapshot notes: $Vm`n" }
    $ts = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm') + ' UTC'
    Add-LabUtf8Line -Path $file -Text "- $ts — $Text"
}

Export-ModuleMember -Function *
