<#
.SYNOPSIS
  T017: đồng bộ configs/scripts/tests của wazuh01 từ repo vào /opt/soc-lab (qua bootstrap-opt.sh, root:root) và sinh
  /opt/soc-lab/.env.wazuh01 (chỉ khoá không bí mật, quyền 600). -Apply (T013/T014): áp luôn harden-egress.sh --apply
  với dead-man 240 s, kiểm idempotent, egress-check, rồi thử cổng từ host.

.DESCRIPTION
  1. Kiểm: wazuh01 đang chạy; ngắt NIC NAT (ethernet1) trong suốt quá trình — KHÔNG cắm lại (T015 làm riêng).
  2. Staging (configs/wazuh01-os, configs/wazuh nếu có, scripts/wazuh01, tests/wazuh01 + .env.wazuh01) → scp
     ~/soc-lab-staging (chmod 700, .env 600).
  3. Phiên SSH tương tác — người dùng nhập mật khẩu sudo MỘT lần:
       không -Apply: sudo bootstrap-opt.sh + kiểm quyền
       -Apply      : tests/wazuh01/t013-run.sh (bootstrap → apply #1 có dead-man → apply #2 → so iptables-save →
                     egress-check → ufw status → chờ dead-man)
  4. -Apply, job nền: khi apply #1 đã gài dead-man VÀ áp xong (apply.done mới hơn deadman.armed) → mở SSH MỚI chỉ bằng
     khoá, touch /tmp/soc-lab-deadman-ok (chứng minh còn vào được sau ufw + sshd chỉ-khoá). Không xác nhận → sau 240 s
     wazuh01 tự hoàn tác (ufw disable, gỡ 10-soc-listen/10-soc-nopass).
  5. -Apply, từ host: SSH không khoá phải bị từ chối; thử TCP tới 10.10.40.10 để thấy khác biệt ALLOW-không-dịch-vụ
     (RST, "refused") và không-được-phép (DROP, "timeout"). Bằng chứng: evidence/T013-T014/<ts>/.

.EXAMPLE
  .\scripts\host\sync-to-wazuh01.ps1            # chỉ đồng bộ (T017)
  .\scripts\host\sync-to-wazuh01.ps1 -Apply     # đồng bộ + áp + kiểm (T013/T014)
#>
[CmdletBinding()]
param([switch]$Apply)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole

$labEnv = Read-LabEnv
$repo = Get-LabRepoRoot
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vmx = (Resolve-Path -LiteralPath (Get-LabVmxPath -LabEnv $labEnv -Vm 'wazuh01')).Path
$ssh = Get-LabSshArgs -LabEnv $labEnv
$keys = @('WAZUH_MGMT_IFACE', 'WAZUH_NAT_IFACE', 'WAZUH_NAT_IP', 'NAT_VMNET_CIDR', 'NAT_VMNET_GW', 'SOAR_WEBHOOK_PORT')
foreach ($k in $keys) { if (-not $labEnv[$k]) { throw "Thiếu $k trong .env." } }
$natIf = $labEnv['WAZUH_NAT_IFACE']
$wazuhIp = ($ssh.Target -split '@')[1]

if (-not (Test-VmRunning -RunningPaths @(Get-RunningVmxPaths -Vmrun $vmrun) -VmxPath $vmx)) { throw 'wazuh01 chưa chạy.' }

$ts = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmm')
$ev = Join-Path $repo ("evidence\" + $(if ($Apply) { 'T013-T014' } else { 'T017' }) + "\$ts")
New-Item -ItemType Directory -Force -Path $ev | Out-Null
$log = Join-Path $ev 'host-run.txt'
function Write-Run([string]$t) {
    $line = ((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) + ' ' + $t
    Write-Host $line; Add-LabUtf8Line -Path $log -Text $line
}
function Invoke-Ssh([string]$cmd) { $o = & ssh @($ssh.Args) $ssh.Target $cmd 2>&1; return (($o | Out-String).Trim()) }
function Test-Tcp([string]$ip, [int]$port, [int]$ms = 3000) {
    $c = New-Object System.Net.Sockets.TcpClient
    try {
        $t = $c.ConnectAsync($ip, $port)
        if (-not $t.Wait($ms)) { return 'TIMEOUT (DROP)' }
        return 'OPEN'
    } catch {
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        if ($e -is [System.Net.Sockets.SocketException] -and $e.SocketErrorCode -eq 'ConnectionRefused') { return 'REFUSED (RST: được phép, chưa có dịch vụ)' }
        return "LỖI $($e.Message)"
    } finally { $c.Close() }
}

# --- 1. NIC NAT ngắt suốt quá trình ---
Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, 'ethernet1') -AllowFail | Out-Null
Start-Sleep -Seconds 2
Write-Run "NIC NAT ($natIf) carrier=$(Invoke-Ssh "cat /sys/class/net/$natIf/carrier") (kỳ vọng 0)"

# --- 2. Staging ---
$stage = Join-Path $env:TEMP "soc-lab-stage-$ts"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
foreach ($d in @('configs\wazuh01-os', 'configs\wazuh', 'scripts\wazuh01', 'tests\wazuh01')) {
    $src = Join-Path $repo $d
    if (-not (Test-Path $src)) { continue }
    $dst = Join-Path $stage $d
    New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
    Copy-Item -Recurse -Force $src $dst
}
$envLines = @("# .env.wazuh01 — sinh bởi sync-to-wazuh01.ps1 từ .env (chỉ khoá không bí mật) $ts")
foreach ($k in $keys) { $envLines += "$k=$($labEnv[$k])" }
$envLines += "WAZUH_ADMIN_USER=$(($ssh.Target -split '@')[0])"
Set-LabUtf8File -Path (Join-Path $stage '.env.wazuh01') -Text (($envLines -join "`n") + "`n")
Invoke-Ssh 'rm -rf ~/soc-lab-staging' | Out-Null
& scp @($ssh.Args) -r -q $stage "$($ssh.Target):soc-lab-staging"
if ($LASTEXITCODE -ne 0) { throw 'scp staging thất bại.' }
# Bỏ CR (checkout Windows có thể là CRLF): t013-run.sh chạy thẳng từ staging trước khi bootstrap-opt.sh kịp chuẩn hoá
Invoke-Ssh "chmod 700 ~/soc-lab-staging && chmod 600 ~/soc-lab-staging/.env.wazuh01 && find ~/soc-lab-staging -type f \( -name '*.sh' -o -name '*.tmpl' -o -name '*.conf' \) -exec sed -i 's/\r`$//' {} +" | Out-Null
Remove-Item -Recurse -Force $stage
Write-Run "STAGING xong (~/soc-lab-staging)"

$iArgs = @($ssh.Args | ForEach-Object { if ($_ -eq 'BatchMode=yes') { 'BatchMode=no' } else { $_ } })
$job = $null
try {
    if (-not $Apply) {
        Write-Host "`n>>> Nhập mật khẩu sudo khi được hỏi. <<<`n" -ForegroundColor Yellow
        & ssh @iArgs -t $ssh.Target 'sudo bash ~/soc-lab-staging/scripts/wazuh01/bootstrap-opt.sh >/dev/null && echo BOOTSTRAP OK && sudo stat -c "%A %U:%G %n" /opt/soc-lab/.env.wazuh01 && sudo find /opt/soc-lab \( -perm -g+w -o -perm -o+w -o ! -user root -o ! -group root \) -print | sed "s/^/PERM-BAD /"; echo PERM-CHECK xong'
        Write-Run "sync exit=$LASTEXITCODE"
        return
    }

    # --- 4. Job nền xác nhận dead-man bằng SSH MỚI (chỉ khoá, BatchMode) ---
    $job = Start-Job -ArgumentList $ssh.Args, $ssh.Target -ScriptBlock {
        param($sshArgs, $target)
        $cond = 'test -e /run/soc-lab/deadman.armed && test -e /run/soc-lab/apply.done && [ "$(stat -c %Y /run/soc-lab/apply.done)" -ge "$(cat /run/soc-lab/deadman.armed)" ]'
        $deadline = (Get-Date).AddSeconds(900)
        while ((Get-Date) -lt $deadline) {
            & ssh @sshArgs $target $cond 2>$null
            if ($LASTEXITCODE -eq 0) { break }
            Start-Sleep -Seconds 3
        }
        if ((Get-Date) -ge $deadline) { return 'JOB: hết giờ chờ apply.done sau khi gài dead-man' }
        $o = & ssh @sshArgs $target "touch /tmp/soc-lab-deadman-ok && ss -ltnH 'sport = :22' | awk '{print `$4}'" 2>&1
        if ($LASTEXITCODE -ne 0) { return "JOB: SSH MỚI (chỉ khoá) THẤT BẠI sau apply → dead-man sẽ hoàn tác. ($o)" }
        return "JOB: $((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) dead-man xác nhận bằng SSH MỚI chỉ khoá (sshd nghe: $(($o | Out-String).Trim()))"
    }

    # --- 3. Phiên tương tác ---
    Write-Run "APPLY: phiên SSH tương tác (t013-run.sh)"
    Write-Host "`n>>> Nhập mật khẩu sudo của $(($ssh.Target -split '@')[0]) MỘT lần. Toàn bộ ~6–8 phút (chờ dead-man 240 s). <<<`n" -ForegroundColor Yellow
    & ssh @iArgs -t $ssh.Target 'bash ~/soc-lab-staging/tests/wazuh01/t013-run.sh'
    $runExit = $LASTEXITCODE
    $jr = Receive-Job -Job $job -Wait -AutoRemoveJob; $job = $null
    Write-Run ($jr | Out-String).Trim()
    Write-Run "t013-run.sh exit=$runExit"
    & scp @($ssh.Args) -q "$($ssh.Target):soc-lab-run/*.txt" "$($ssh.Target):soc-lab-run/harden.log" $ev 2>&1 | Out-Null
    Remove-Item (Join-Path $ev 'ipt1.txt'), (Join-Path $ev 'ipt2.txt') -ErrorAction SilentlyContinue   # iptables-save đầy đủ: không cần trong repo

    # --- 5. Kiểm từ host ---
    $o = & ssh -o BatchMode=yes -o PubkeyAuthentication=no -o 'PreferredAuthentications=password,keyboard-interactive' -o ConnectTimeout=10 $ssh.Target true 2>&1
    Write-Run "SSH không khoá: $((($o | Out-String).Trim())) (kỳ vọng Permission denied (publickey))"
    Write-Run "Thử TCP từ host 10.10.40.1 → $wazuhIp (ALLOW mà chưa có dịch vụ = REFUSED; không được phép = TIMEOUT):"
    foreach ($p in @(22, 443, 9200, 55000, 514, 1514, 8080)) { Write-Run ("  :{0,-5} {1}" -f $p, (Test-Tcp $wazuhIp $p)) }
    Write-Run "  (514/1514 chỉ cho fw01/web01/dc01 → từ host phải TIMEOUT; trước T013 là REFUSED vì [M1] accept-all)"
}
finally {
    if ($job) { Stop-Job $job -ErrorAction SilentlyContinue; Remove-Job $job -Force -ErrorAction SilentlyContinue }
    Write-Run "NIC NAT cuối: carrier=$(Invoke-Ssh "cat /sys/class/net/$natIf/carrier") (vẫn ngắt; T015 cắm riêng)"
}
Write-Host "`nXong. Bằng chứng: $ev — báo Claude để phân tích." -ForegroundColor Green
Select-String -Path (Join-Path $ev '*.txt') -Pattern '^(FAIL C|### KẾT QUẢ|.*(PASS|FAIL):|.*KẾT THÚC)' -ErrorAction SilentlyContinue | ForEach-Object { $_.Line }
