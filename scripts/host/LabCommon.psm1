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
# kali01 dual-homed (2026-11-30, thay việc đổi ethernet0.vnet theo profile — research R-10): NIC cố định ở mọi profile.
# ethernet1 = NAT (cửa sổ provisioning, startConnected=FALSE) nên card Internal là ethernet2.
$script:KaliNics = [ordered]@{ 'ethernet0' = 'VMnet2'; 'ethernet2' = 'VMnet4' }

function Get-LabRepoRoot { return $script:RepoRoot }
function Get-LabProfileVms { param([string]$ProfileName) return $script:LabProfiles[$ProfileName] }
function Get-LabKaliNics { return $script:KaliNics }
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

# SP5 (T010, 2026-11-24): `vmrun readVariable runtimeConfig <nic>.startConnected` chỉ trả giá trị .vmx TĨNH, không
# đổi theo connect/disconnectNamedDevice (biến <nic>.connected luôn rỗng) → KHÔNG dùng vmrun để biết NIC có kết nối.
# Nguồn sự thật cho VM đang chạy = carrier trong guest, đọc qua SSH trên NIC mgmt (docs/01-ky-thuat/spikes/SP5-vmrun-nic.md).

function Get-LabVmSsh {
    <#
      Tham số SSH tới một VM: wazuh01 dùng WAZUH_SSH_TARGET/WAZUH_SSH_KEY; VM khác dùng SSH_TARGET_<VM> và
      SSH_KEY_<VM> (mặc định WAZUH_SSH_KEY). Trả $null nếu .env chưa khai báo đích SSH cho VM đó.
    #>
    param([hashtable]$LabEnv, [string]$Vm)
    if ($Vm -eq $script:ChannelVm) { return (Get-LabSshArgs -LabEnv $LabEnv) }
    $u = $Vm.ToUpper()
    if (-not $LabEnv["SSH_TARGET_$u"]) { return $null }
    $e = @{ 'WAZUH_SSH_TARGET' = $LabEnv["SSH_TARGET_$u"] }
    $key = if ($LabEnv["SSH_KEY_$u"]) { $LabEnv["SSH_KEY_$u"] } else { $LabEnv['WAZUH_SSH_KEY'] }
    if ($key) { $e['WAZUH_SSH_KEY'] = $key }
    return (Get-LabSshArgs -LabEnv $e)
}

function Set-LabKaliInternal {
    <#
      Bật/tắt card Internal của kali01 (NM connection lab-vmnet4 trên eth2, VMnet4) — idempotent (2026-11-30).
      Chỉ profile 'ad' bật; profile khác tắt để gói kali → 10.10.30.0/24 đi qua fw01 (S6). lab-vmnet4 có
      autoconnect=no nên sau boot luôn down. Trong guest: /etc/sudoers.d/soc-lab-nmcli cho phép ĐÚNG 2 lệnh
      `nmcli connection up|down lab-vmnet4` không mật khẩu (sudo -n). Chờ SSH tối đa $WaitSeconds giây.
      Trả chuỗi trạng thái cuối; throw nếu không đạt trạng thái mong muốn.
    #>
    param([hashtable]$LabEnv, [ValidateSet('up', 'down')][string]$State, [int]$WaitSeconds = 180)
    $ssh = Get-LabVmSsh -LabEnv $LabEnv -Vm 'kali01'
    if ($null -eq $ssh) { throw 'Thiếu SSH_TARGET_KALI01 trong .env.' }
    $want = if ($State -eq 'up') { 'yes' } else { 'no' }
    # Không dùng dấu " trong lệnh từ xa: PS 5.1 bỏ " lồng khi truyền đối số cho ssh.exe (shell kali = zsh).
    $tpl = 'act() { nmcli -t -f NAME connection show --active | grep -qx lab-vmnet4 && echo yes || echo no; }; ' +
           'if [ $(act) != WANT ]; then sudo -n /usr/bin/nmcli connection STATE lab-vmnet4 >/dev/null || exit 3; fi; ' +
           'echo lab-vmnet4 active=$(act); ip route get 10.10.30.10 | head -1'
    $cmd = $tpl.Replace('WANT', $want).Replace('STATE', $State)
    $deadline = (Get-Date).AddSeconds($WaitSeconds)
    $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'   # stderr của ssh.exe không được làm dừng (PS 5.1)
    try {
        do {
            & ssh @($ssh.Args) -o ConnectTimeout=8 $ssh.Target 'true' 2>$null
            if ($LASTEXITCODE -eq 0) { break }
            Start-Sleep -Seconds 10
        } while ((Get-Date) -lt $deadline)
        $out = (& ssh @($ssh.Args) $ssh.Target $cmd 2>&1 | Out-String).Trim()
    } finally { $ErrorActionPreference = $eap }
    if ($LASTEXITCODE -ne 0 -or $out -notmatch "active=$want") { throw "kali01 lab-vmnet4 không về trạng thái '$State' (exit $LASTEXITCODE): $out" }
    return $out
}

function Get-LabVmNatIface {
    <# Tên NIC NAT TRONG guest: wazuh01 = WAZUH_NAT_IFACE; VM khác = NAT_IFACE_<VM>. $null nếu chưa khai báo. #>
    param([hashtable]$LabEnv, [string]$Vm)
    if ($Vm -eq $script:ChannelVm) { return $LabEnv['WAZUH_NAT_IFACE'] }
    return $LabEnv["NAT_IFACE_$($Vm.ToUpper())"]
}

function Get-LabNicCarrier {
    <#
      Carrier của NIC NAT trong guest qua SSH (BatchMode, timeout 10 s).
      Trả @{ Carrier = $true|$false|$null; Detail = '...' } — $null = KHÔNG xác định (thiếu cấu hình, SSH lỗi,
      NIC không tồn tại / admin-down); người gọi phải coi $null là "đang kết nối" (an toàn).
    #>
    param([hashtable]$LabEnv, [string]$Vm)
    $iface = Get-LabVmNatIface -LabEnv $LabEnv -Vm $Vm
    if (-not $iface) { return @{ Carrier = $null; Detail = "thiếu NAT_IFACE_$($Vm.ToUpper()) trong .env" } }
    if ($iface -notmatch '^[a-zA-Z0-9_.-]{1,15}$') { return @{ Carrier = $null; Detail = "tên NIC không hợp lệ: $iface" } }
    try { $ssh = Get-LabVmSsh -LabEnv $LabEnv -Vm $Vm } catch { return @{ Carrier = $null; Detail = "cấu hình SSH lỗi: $($_.Exception.Message)" } }
    if ($null -eq $ssh) { return @{ Carrier = $null; Detail = "thiếu SSH_TARGET_$($Vm.ToUpper()) trong .env" } }
    $o = & ssh @($ssh.Args) $ssh.Target "cat /sys/class/net/$iface/carrier" 2>&1
    $code = $LASTEXITCODE
    $t = (($o | Out-String).Trim())
    if ($code -eq 0 -and $t -eq '1') { return @{ Carrier = $true; Detail = "carrier $iface=1 (SSH $($ssh.Target))" } }
    if ($code -eq 0 -and $t -eq '0') { return @{ Carrier = $false; Detail = "carrier $iface=0 (SSH $($ssh.Target))" } }
    return @{ Carrier = $null; Detail = "không đọc được carrier $iface qua SSH (exit $code): $($t -replace '\s+', ' ')" }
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
    <#
      Chờ SSH vào được (sau boot); trả $true/$false. Bounded: tối đa $TimeoutSec giây.
      PS 5.1 + $ErrorActionPreference=Stop ở script gọi: stderr của ssh.exe (kể cả 2>$null) thành lỗi DỪNG → vòng chờ
      thoát ở lần timeout đầu. Tạm 'Continue' quanh ssh, đánh giá bằng exit code (cùng cách sửa c5330c0, 2026-12-01).
      -Label: in một dòng mỗi lần thử lại (log cho lab-up).
    #>
    param([hashtable]$Ssh, [int]$TimeoutSec = 300, [string]$Label)
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        $n = 0
        while ((Get-Date) -lt $deadline) {
            $n++
            & ssh @($Ssh.Args) -o ConnectTimeout=8 $Ssh.Target 'true' 2>$null
            if ($LASTEXITCODE -eq 0) {
                if ($Label) { Write-Host "SSH $Label sẵn sàng (lần thử $n)" }
                return $true
            }
            if ($Label) { Write-Host "chờ SSH $Label… (lần thử $n, exit $LASTEXITCODE)" }
            Start-Sleep -Seconds 5
        }
        return $false
    } finally { $ErrorActionPreference = $eap }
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
    <# Ghi một dòng vào docs/01-ky-thuat/snapshots/<vm>.md (constitution II: snapshot notes) #>
    param([string]$Vm, [string]$Text)
    $dir = Join-Path $script:RepoRoot 'docs\snapshots'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $file = Join-Path $dir ($Vm + '.md')
    if (-not (Test-Path $file)) { Set-LabUtf8File -Path $file -Text "# Snapshot notes: $Vm`n" }
    $ts = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm') + ' UTC'
    Add-LabUtf8Line -Path $file -Text "- $ts — $Text"
}

Export-ModuleMember -Function *
