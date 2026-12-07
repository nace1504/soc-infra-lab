<#
.SYNOPSIS
  T008 (SP1): áp bộ lọc egress trên wazuh01 và chạy test plan — người dùng chỉ nhập mật khẩu sudo MỘT lần.

.DESCRIPTION
  1. Kiểm: chỉ wazuh01 chạy, snapshot 03-tailscale-joined tồn tại (điểm rollback). NIC NAT (ethernet1) NGẮT.
  2. Đưa cây staging (configs/wazuh01-os, scripts/wazuh01, tests/wazuh01 + .env.wazuh01 sinh từ .env, chỉ khoá
     không bí mật) lên ~/soc-lab-staging.
  3. Phiên SSH tương tác (nhập mật khẩu sudo): bootstrap-opt.sh → harden-egress.sh --apply (gài dead-man 240 s)
     → t008-probe.sh (chờ bước 4 rồi chạy test).
  4. Song song (job nền): khi dead-man đã gài → mở kết nối SSH MỚI tạo /tmp/soc-lab-deadman-ok (chứng minh SSH
     còn vào được sau ufw + sshd ListenAddress) → MỚI kết nối NIC NAT (bộ lọc đã có hiệu lực).
  5. Reboot (vmrun reset soft) → kết nối lại NIC NAT → t008-postboot.sh (BatchMode, sudo -n egress-check).
  6. LUÔN ngắt NIC NAT ở cuối, xác nhận carrier=0 qua SSH trên NIC mgmt; lưu bằng chứng vào evidence/T008/<ts>/.
  Rollback: revertToSnapshot 03-tailscale-joined (xem docs/01-ky-thuat/spikes/SP1-cgroup-egress.md §4).

.EXAMPLE
  .\scripts\host\wazuh01-t008.ps1
  .\scripts\host\wazuh01-t008.ps1 -Recheck   # sau khi sửa lỗi: apply lại + tests/wazuh01/egress-recheck.sh, không reboot
#>
[CmdletBinding()]
param(
    # Apply lại bản sửa rồi chạy egress-recheck.sh (ufw reload, cửa sổ tự đóng/đóng tay, quiet drop, 17/17) — không reboot
    [switch]$Recheck
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole   # giải mã output ssh.exe/vmrun bằng UTF-8 (PS 5.1)

$labEnv = Read-LabEnv
$repo = Get-LabRepoRoot
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vmx = (Resolve-Path -LiteralPath (Get-LabVmxPath -LabEnv $labEnv -Vm 'wazuh01')).Path
$ssh = Get-LabSshArgs -LabEnv $labEnv
$natIf = $labEnv['WAZUH_NAT_IFACE']

# --- 1. Kiểm trước ---
$running = @(Get-RunningVmxPaths -Vmrun $vmrun)
$others = @($running | Where-Object { $_ -and ($_ -ine $vmx) })
if ($others.Count -gt 0) { throw "Có VM khác đang chạy: $($others -join ', ')." }
if (-not (Test-VmRunning -RunningPaths $running -VmxPath $vmx)) { throw 'wazuh01 chưa chạy.' }
$snaps = (Invoke-Vmrun -Vmrun $vmrun -Arguments @('listSnapshots', $vmx)).Output
if ($snaps -notmatch '03-tailscale-joined') { throw 'Thiếu snapshot 03-tailscale-joined (điểm rollback).' }
foreach ($k in @('WAZUH_MGMT_IFACE', 'WAZUH_NAT_IFACE', 'WAZUH_NAT_IP', 'NAT_VMNET_CIDR', 'NAT_VMNET_GW', 'SOAR_WEBHOOK_PORT')) {
    if (-not $labEnv[$k]) { throw "Thiếu $k trong .env." }
}

$ts = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmm')
$ev = Join-Path $repo ("evidence\T008\$ts" + $(if ($Recheck) { '-recheck' } else { '' }))
$probeScript = if ($Recheck) { 'egress-recheck.sh' } else { 't008-probe.sh' }
$probeOut = if ($Recheck) { 'egress-recheck.txt' } else { 't008-probe.txt' }
New-Item -ItemType Directory -Force -Path $ev | Out-Null
$log = Join-Path $ev 'host-run.txt'
function Write-Run([string]$t) {
    $line = ((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) + ' ' + $t
    Write-Host $line; Add-LabUtf8Line -Path $log -Text $line
}
function Invoke-Ssh([string]$cmd) { $o = & ssh @($ssh.Args) $ssh.Target $cmd 2>&1; return (($o | Out-String).Trim()) }
function Get-Carrier { return (Invoke-Ssh "cat /sys/class/net/$natIf/carrier") }
function Hide-Sensitive([string]$p) {
    if (-not (Test-Path $p)) { return }
    $t = [IO.File]::ReadAllText($p)
    $t = [regex]::Replace($t, 'MAC=[0-9a-f:]+', 'MAC=<masked>')
    $t = [regex]::Replace($t, '([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}', 'XX:XX:XX:XX:XX:XX')
    $t = [regex]::Replace($t, '(v4a|v6a)=[^ ,\r\n]+', '$1=<masked>')
    Set-LabUtf8File -Path $p -Text $t
}
function Get-RemoteFile([string]$remote, [string]$name) {
    $dst = Join-Path $ev $name
    & scp @($ssh.Args) "$($ssh.Target):$remote" $dst 2>&1 | Out-Null
    Hide-Sensitive $dst
}

# --- 2. Staging ---
$stage = Join-Path $env:TEMP "soc-lab-stage-$ts"
New-Item -ItemType Directory -Force -Path $stage | Out-Null
foreach ($d in @('configs\wazuh01-os', 'scripts\wazuh01', 'tests\wazuh01')) {
    $dst = Join-Path $stage $d
    New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
    Copy-Item -Recurse -Force (Join-Path $repo $d) $dst
}
$envLines = @("# .env.wazuh01 — sinh bởi wazuh01-t008.ps1 từ .env (chỉ khoá không bí mật) $ts")
foreach ($k in @('WAZUH_MGMT_IFACE', 'WAZUH_NAT_IFACE', 'WAZUH_NAT_IP', 'NAT_VMNET_CIDR', 'NAT_VMNET_GW', 'SOAR_WEBHOOK_PORT')) { $envLines += "$k=$($labEnv[$k])" }
$envLines += "WAZUH_ADMIN_USER=$($ssh.Target.Split('@')[0])"
Set-LabUtf8File -Path (Join-Path $stage '.env.wazuh01') -Text (($envLines -join "`n") + "`n")
Invoke-Ssh 'rm -rf ~/soc-lab-staging' | Out-Null
& scp @($ssh.Args) -r -q $stage "$($ssh.Target):soc-lab-staging"
if ($LASTEXITCODE -ne 0) { throw 'scp staging thất bại.' }
Invoke-Ssh 'chmod 700 ~/soc-lab-staging && chmod 600 ~/soc-lab-staging/.env.wazuh01 && ls ~/soc-lab-staging' | Out-Null
Remove-Item -Recurse -Force $stage
Write-Run "STAGING xong (~/soc-lab-staging)"

$nicConnected = $false
$job = $null
try {
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, 'ethernet1') -AllowFail | Out-Null
    Start-Sleep -Seconds 2
    Write-Run "NIC NAT trước apply: carrier=$(Get-Carrier) (kỳ vọng 0)"

    # --- 4. Job nền: xác nhận dead-man bằng SSH MỚI rồi mới cắm NIC NAT ---
    $job = Start-Job -ArgumentList $vmrun, $vmx, $ssh.Args, $ssh.Target -ScriptBlock {
        param($vmrun, $vmx, $sshArgs, $target)
        $deadline = (Get-Date).AddSeconds(600)
        while ((Get-Date) -lt $deadline) {
            & ssh @sshArgs $target 'test -e /run/soc-lab/apply.done' 2>$null
            if ($LASTEXITCODE -eq 0) { break }
            Start-Sleep -Seconds 3
        }
        if ((Get-Date) -ge $deadline) { return 'JOB: hết giờ chờ apply.done (apply lỗi/chưa chạy?)' }
        $listen = & ssh @sshArgs $target "touch /tmp/soc-lab-deadman-ok && ss -ltnH 'sport = :22' | awk '{print `$4}'" 2>&1
        if ($LASTEXITCODE -ne 0) { return "JOB: SSH MỚI THẤT BẠI sau apply → KHÔNG cắm NIC; dead-man sẽ hoàn tác. ($listen)" }
        $t1 = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        & $vmrun -T ws connectNamedDevice $vmx ethernet1 | Out-Null
        $t2 = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        return "JOB: $t1 dead-man xác nhận bằng SSH mới (sshd nghe: $(($listen | Out-String).Trim() -replace '\s+', ' ')); $t2 NIC NAT KẾT NỐI (bộ lọc đã áp)"
    }

    # --- 3. Phiên tương tác ---
    Write-Run "APPLY + PROBE: phiên SSH tương tác (nhập mật khẩu sudo)"
    Write-Host "`n>>> Nhập mật khẩu sudo của $($ssh.Target.Split('@')[0]) khi được hỏi (một lần). Toàn bộ mất ~8–10 phút. <<<`n" -ForegroundColor Yellow
    $iArgs = @($ssh.Args | ForEach-Object { if ($_ -eq 'BatchMode=yes') { 'BatchMode=no' } else { $_ } })
    $remote = 'set -e; sudo bash ~/soc-lab-staging/scripts/wazuh01/bootstrap-opt.sh >/dev/null && echo BOOTSTRAP OK; ' +
              "sudo /opt/soc-lab/scripts/wazuh01/harden-egress.sh --apply; sudo /opt/soc-lab/tests/wazuh01/$probeScript"
    & ssh @iArgs -t $ssh.Target $remote
    $probeExit = $LASTEXITCODE
    $jr = Receive-Job -Job $job -Wait -AutoRemoveJob; $job = $null
    Write-Run ($jr | Out-String).Trim()
    if ($jr -match 'NIC NAT KẾT NỐI') { $nicConnected = $true; Add-SnapshotNote -Vm 'wazuh01' -Text "T008$(if ($Recheck) { ' recheck' }): NIC NAT kết nối SAU khi áp bộ lọc egress (không phải cửa sổ provisioning)" }
    Write-Run "apply+$probeScript exit=$probeExit"
    Get-RemoteFile $probeOut $probeOut
    if ($probeExit -ne 0 -or -not $nicConnected) { throw "Apply/probe chưa xong (exit $probeExit). Xem output phía trên và $ev." }

    if (-not $Recheck) {   # -Recheck: bỏ reboot; finally bên dưới vẫn ngắt NIC NAT + lấy log
    # --- 5. Reboot ---
    Write-Run "REBOOT wazuh01 (vmrun reset soft)"
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('reset', $vmx, 'soft') | Out-Null
    Start-Sleep -Seconds 20
    $up = $false
    for ($i = 0; $i -lt 60; $i++) { & ssh @($ssh.Args) $ssh.Target 'true' 2>$null; if ($LASTEXITCODE -eq 0) { $up = $true; break }; Start-Sleep -Seconds 5 }
    if (-not $up) { throw 'SSH không lên lại sau reboot — dùng console VMware (SP1 §4) hoặc revert 03-tailscale-joined.' }
    Write-Run "SSH lên lại sau reboot; NIC NAT carrier=$(Get-Carrier) (kỳ vọng 0: startConnected=FALSE)"
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('connectNamedDevice', $vmx, 'ethernet1') | Out-Null
    $nicConnected = $true
    Start-Sleep -Seconds 3
    Write-Run "NIC NAT KẾT NỐI sau reboot: carrier=$(Get-Carrier)"
    $pb = & ssh @($ssh.Args) $ssh.Target "bash /opt/soc-lab/tests/wazuh01/t008-postboot.sh $natIf" 2>&1
    $pbFile = Join-Path $ev 't008-postboot.txt'
    Set-LabUtf8File -Path $pbFile -Text ($pb | Out-String); Hide-Sensitive $pbFile
    Write-Run "postboot xong → t008-postboot.txt"
    }
}
finally {
    if ($job) { Stop-Job $job -ErrorAction SilentlyContinue; Remove-Job $job -Force -ErrorAction SilentlyContinue }
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, 'ethernet1') -AllowFail | Out-Null
    Start-Sleep -Seconds 3
    $c = Get-Carrier
    Write-Run "NIC NAT NGẮT (cuối T008): carrier=$c qua SSH trên NIC mgmt"
    if ($nicConnected) { Add-SnapshotNote -Vm 'wazuh01' -Text "T008: NIC NAT ngắt sau test (carrier=$c qua SSH)" }
    Get-RemoteFile '/var/log/soc-lab/harden.log' 'harden.log'
    Get-RemoteFile '/var/log/soc-lab/egress-window.log' 'egress-window.log'
    if ($c -ne '0') { Write-Host "CẢNH BÁO: NIC NAT chưa mất carrier — kiểm tay ngay!" -ForegroundColor Red }
}
Write-Host "`nXong. Bằng chứng: $ev  — báo Claude để phân tích." -ForegroundColor Green
Select-String -Path (Join-Path $ev '*.txt') -Pattern '^(FAIL C|### KẾT QUẢ)' | ForEach-Object { $_.Line }
