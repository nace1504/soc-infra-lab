<#
.SYNOPSIS
  T017: đồng bộ configs/scripts/tests của wazuh01 từ repo vào /opt/soc-lab (qua bootstrap-opt.sh, root:root) và sinh
  /opt/soc-lab/.env.wazuh01 (chỉ khoá không bí mật, quyền 600).
    (không cờ)  chỉ đồng bộ (T017)
    -Apply      đồng bộ + harden-egress.sh --apply (dead-man 240 s) + idempotent + egress-check + kiểm từ host (T013/T014)
    -Verify     đồng bộ (KHÔNG apply) + egress-check (sudo -n, NOPASSWD) + kiểm từ host — dùng sau khi chỉ sửa
                script kiểm/tài liệu, cấu hình firewall/sshd đang chạy giữ nguyên

.DESCRIPTION
  1. Kiểm: wazuh01 đang chạy; ngắt NIC NAT (ethernet1) suốt quá trình — KHÔNG cắm lại (T015 làm riêng).
  2. Staging (configs/wazuh01-os, configs/wazuh nếu có, scripts/wazuh01, tests/wazuh01 + .env.wazuh01) → scp
     ~/soc-lab-staging (700, .env 600, bỏ CR).
  3. Phiên SSH tương tác — nhập mật khẩu sudo MỘT lần:
       không cờ / -Verify : bootstrap-opt.sh + kiểm quyền
       -Apply             : tests/wazuh01/t013-run.sh; job nền xác nhận dead-man bằng SSH MỚI chỉ khoá
  4. -Apply/-Verify, từ host (Invoke-HostChecks): SSH không khoá phải bị từ chối (exit 255 + "Permission denied
     (publickey)"); thử TCP tới wazuh01: ALLOW-chưa-có-dịch-vụ = REFUSED (RST), không được phép = TIMEOUT (DROP).
  Mọi lệnh ngoài (ssh/scp/vmrun) chạy qua Invoke-Native: đánh giá bằng EXIT CODE; stderr chỉ là chữ, không làm dừng
  script (PS 5.1 + $ErrorActionPreference=Stop biến stderr của exe thành NativeCommandError — lỗi lần chạy 2026-11-25).
  Bằng chứng: evidence/T013-T014/<ts>/ (-Apply, -Verify) hoặc evidence/T017/<ts>/.

.EXAMPLE
  .\scripts\host\sync-to-wazuh01.ps1 -Verify
  .\scripts\host\sync-to-wazuh01.ps1 -Apply
#>
[CmdletBinding()]
param([switch]$Apply, [switch]$Verify, [string]$RunRoot, [switch]$Nat, [string]$SudoFromEnv)
if ((@($Apply, $Verify, [bool]$RunRoot) | Where-Object { $_ }).Count -gt 1) { throw 'Chọn MỘT trong -Apply, -Verify, -RunRoot.' }
if ($RunRoot -and $RunRoot -notmatch '^[a-z0-9-]+-run\.sh$') { throw "-RunRoot phải là tên file tests/wazuh01/<x>-run.sh (vd. t031-t033-run.sh)" }
if ($Nat -and -not $RunRoot) { throw '-Nat chỉ dùng với -RunRoot.' }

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
# Khoá tuỳ chọn (T031–T033): có trong .env thì đưa vào .env.wazuh01 (600 root trên wazuh01). Gồm MẬT KHẨU — staging xoá ở cuối.
$optKeys = @('WAZUH_TAILNET_IP', 'WAZUH_TAILNET_FQDN', 'INDEXER_ADMIN_USER', 'INDEXER_ADMIN_PASSWORD', 'INDEXER_KIBANASERVER_PASSWORD', 'WAZUH_API_PASSWORD', 'WAZUH_WUI_PASSWORD', 'WAZUH_INSTALLER_VERSION', 'SOAR_WEBHOOK_URL', 'SOAR_WEBHOOK_SECRET', 'SOAR_WEBHOOK_MOCK', 'SOAR_API_PASSWORD')
$natIf = $labEnv['WAZUH_NAT_IFACE']
$wazuhIp = ($ssh.Target -split '@')[1]

if (-not (Test-VmRunning -RunningPaths @(Get-RunningVmxPaths -Vmrun $vmrun) -VmxPath $vmx)) { throw 'wazuh01 chưa chạy.' }

$ts = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmm')
$mode = if ($Apply) { 'apply' } elseif ($Verify) { 'verify' } elseif ($RunRoot) { 'run' } else { 'sync' }
$evTask = switch ($mode) { 'sync' { 'T017' } 'run' { ($RunRoot -replace '-run\.sh$', '').ToUpper() } default { 'T013-T014' } }
$ev = Join-Path $repo ("evidence\$evTask\$ts" + $(if ($Verify) { '-verify' } else { '' }))
New-Item -ItemType Directory -Force -Path $ev | Out-Null
$log = Join-Path $ev 'host-run.txt'
$script:fails = 0
function Write-Run([string]$t) {
    $line = ((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) + ' ' + $t
    Write-Host $line; Add-LabUtf8Line -Path $log -Text $line
}
function Invoke-Native([string]$exe, [string[]]$argv) {
    # Chạy exe ngoài; trả Code + Out (stdout+stderr dạng chữ). Tạm hạ ErrorActionPreference để stderr không thành lỗi dừng.
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $o = & $exe @argv 2>&1 | ForEach-Object { "$_" }; $code = $LASTEXITCODE } finally { $ErrorActionPreference = $old }
    return [pscustomobject]@{ Code = $code; Out = (($o | Out-String).Trim()) }
}
function Invoke-Ssh([string]$cmd) { return (Invoke-Native 'ssh' (@($ssh.Args) + @($ssh.Target, $cmd))).Out }
function Test-Tcp([string]$ip, [int]$port, [int]$ms = 3000) {
    $c = New-Object System.Net.Sockets.TcpClient
    try {
        $t = $c.ConnectAsync($ip, $port)
        if (-not $t.Wait($ms)) { return 'TIMEOUT' }
        return 'OPEN'
    } catch {
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        if ($e -is [System.Net.Sockets.SocketException] -and "$($e.SocketErrorCode)" -eq 'ConnectionRefused') { return 'REFUSED' }
        return "LỖI: $($e.Message)"
    } finally { $c.Close() }
}
function Invoke-HostChecks {
    Write-Run '== Kiểm từ host 10.10.40.1'
    $r = Invoke-Native 'ssh' @('-o', 'BatchMode=yes', '-o', 'PubkeyAuthentication=no', '-o', 'PreferredAuthentications=password,keyboard-interactive',
                              '-o', 'ConnectTimeout=10', '-o', 'StrictHostKeyChecking=yes', $ssh.Target, 'true')
    $ok = ($r.Code -eq 255 -and $r.Out -match 'Permission denied \(publickey\)')
    Write-Run ("{0} SSH không khoá: exit {1}, '{2}' (kỳ vọng exit 255 + Permission denied (publickey))" -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $r.Code, $r.Out)
    if (-not $ok) { $script:fails++ }
    # ALLOW mà chưa có dịch vụ → RST = REFUSED; không được phép → DROP = TIMEOUT. Trước T013 ([M1]) mọi cổng là REFUSED.
    # Mảng cặp (cổng, kỳ vọng) — KHÔNG dùng [ordered]@{22=...}: OrderedDictionary với khoá số coi $d[22] là CHỈ SỐ vị trí
    # → $null → cột kỳ vọng trống, mọi dòng FAIL (lỗi lần -Verify 2026-11-25).
    # Sau T032 (Wazuh đã cài: /var/ossec có) thì 443/9200/55000 có dịch vụ → OPEN; trước đó REFUSED (ALLOW, không ai nghe)
    $svc = if ((Invoke-Native 'ssh' (@($ssh.Args) + @($ssh.Target, 'test -d /var/ossec'))).Code -eq 0) { 'OPEN' } else { 'REFUSED' }
    Write-Run "  Wazuh $(if ($svc -eq 'OPEN') { 'đã' } else { 'chưa' }) cài → 443/9200/55000 kỳ vọng $svc"
    $expect = @(@(22, 'OPEN'), @(443, $svc), @(9200, $svc), @(55000, $svc), @(514, 'TIMEOUT'), @(1514, 'TIMEOUT'), @(8080, 'TIMEOUT'))
    foreach ($e in $expect) {
        $p = [int]$e[0]; $want = [string]$e[1]
        $got = Test-Tcp $wazuhIp $p
        $ok = ($got -eq $want); if (-not $ok) { $script:fails++ }
        Write-Run ("{0} TCP {1}:{2,-5} → {3,-8} (kỳ vọng {4})" -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $wazuhIp, $p, $got, $want)
    }
    Write-Run '  ghi chú: 514/1514 chỉ mở cho fw01/web01/dc01 → từ host TIMEOUT'
    if ($svc -eq 'OPEN') {
        $r = Invoke-Native 'curl.exe' @('-sk', '-o', 'NUL', '-w', '%{http_code}', '-m', '15', "https://$wazuhIp/")
        $ok = ($r.Out -in @('200', '302')); if (-not $ok) { $script:fails++ }
        Write-Run ("{0} Dashboard https://{1}/ → HTTP {2} (kỳ vọng 200/302)" -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $wazuhIp, $r.Out)
    }
}

# --- 1. NIC NAT ngắt suốt quá trình ---
# Ghi trạng thái trước khi ngắt: từ 2026-11-27 ethernet1 tự nối khi bật (chế độ ổn định) → cuối script nối lại nếu lúc
# đầu đang nối (2026-11-28; trước đó script để NIC ngắt và phải nối tay bằng vmrun connectNamedDevice).
$natBefore = (Invoke-Ssh "cat /sys/class/net/$natIf/carrier").Trim()
$null = Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, 'ethernet1') -AllowFail
Start-Sleep -Seconds 2
Write-Run "MODE=$mode; NIC NAT ($natIf) carrier=$(Invoke-Ssh "cat /sys/class/net/$natIf/carrier") (kỳ vọng 0)"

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
foreach ($k in $optKeys) { if ($labEnv[$k]) { $envLines += "$k=$($labEnv[$k])" } }
$envLines += "WAZUH_ADMIN_USER=$(($ssh.Target -split '@')[0])"
# CA tin cậy của webhook HTTPS (2026-11-28): SOAR_WEBHOOK_CA = đường dẫn file PEM trên host (tuyệt đối hoặc tương đối
# repo) → staging configs/wazuh/soar-webhook-ca.pem (configure.sh cài vào /var/ossec/etc). *.pem bị .gitignore.
if ($labEnv['SOAR_WEBHOOK_CA']) {
    $caSrc = $labEnv['SOAR_WEBHOOK_CA']; if (-not [IO.Path]::IsPathRooted($caSrc)) { $caSrc = Join-Path $repo $caSrc }
    if (-not (Test-Path -LiteralPath $caSrc)) { throw "SOAR_WEBHOOK_CA trỏ tới file không có: $caSrc" }
    New-Item -ItemType Directory -Force -Path (Join-Path $stage 'configs\wazuh') | Out-Null
    Copy-Item -LiteralPath $caSrc (Join-Path $stage 'configs\wazuh\soar-webhook-ca.pem')
}
Set-LabUtf8File -Path (Join-Path $stage '.env.wazuh01') -Text (($envLines -join "`n") + "`n")
$null = Invoke-Ssh 'rm -rf ~/soc-lab-staging'
$r = Invoke-Native 'scp' (@($ssh.Args) + @('-r', '-q', $stage, "$($ssh.Target):soc-lab-staging"))
if ($r.Code -ne 0) { throw "scp staging thất bại (exit $($r.Code)): $($r.Out)" }
# Bỏ CR (checkout Windows có thể là CRLF): t013-run.sh chạy thẳng từ staging trước khi bootstrap-opt.sh kịp chuẩn hoá
$null = Invoke-Ssh "chmod 700 ~/soc-lab-staging && chmod 600 ~/soc-lab-staging/.env.wazuh01 && find ~/soc-lab-staging -type f \( -name '*.sh' -o -name '*.tmpl' -o -name '*.conf' \) -exec sed -i 's/\r`$//' {} +"
Remove-Item -Recurse -Force $stage
Write-Run 'STAGING xong (~/soc-lab-staging)'

$iArgs = @($ssh.Args | ForEach-Object { if ($_ -eq 'BatchMode=yes') { 'BatchMode=no' } else { $_ } })
$job = $null
try {
    if ($RunRoot) {
        # --- 3c. Chạy script ROOT trên wazuh01 (bootstrap nằm trong script đó), tuỳ chọn nối NIC NAT trước
        if ($Nat) {
            $null = Invoke-Vmrun -Vmrun $vmrun -Arguments @('connectNamedDevice', $vmx, 'ethernet1')
            Start-Sleep -Seconds 3
            Write-Run "NỐI NIC NAT: carrier=$(Invoke-Ssh "cat /sys/class/net/$natIf/carrier") (kỳ vọng 1)"
            Add-SnapshotNote -Vm 'wazuh01' -Text "$($RunRoot): NỐI ethernet1 (bộ lọc egress đã áp)"
        }
        if ($SudoFromEnv) {
            # Không người: mật khẩu sudo từ .env qua STDIN (sudo -S), không nằm trong tham số/log. Keepalive phát hiện mất kết nối.
            if (-not $labEnv[$SudoFromEnv]) { throw "Thiếu $SudoFromEnv trong .env" }
            Write-Run "PHIÊN SSH không tương tác (root, sudo -S từ $SudoFromEnv): $RunRoot"
            $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
            # Initialize-LabConsole đặt $OutputEncoding = UTF-8 CÓ BOM → pipe vào exe gửi EF BB BF trước mật khẩu (sudo từ chối)
            $oldEnc = $OutputEncoding; $OutputEncoding = New-Object System.Text.UTF8Encoding $false
            $labEnv[$SudoFromEnv] | & ssh @($ssh.Args) -o ServerAliveInterval=30 -o ServerAliveCountMax=6 $ssh.Target "bash ~/soc-lab-staging/tests/wazuh01/sudo-run.sh $RunRoot" 2>&1 | ForEach-Object { "$_" }
            $runExit = $LASTEXITCODE; $ErrorActionPreference = $old; $OutputEncoding = $oldEnc
        } else {
            Write-Run "PHIÊN SSH tương tác (root): $RunRoot"
            Write-Host "`n>>> Nhập mật khẩu sudo MỘT lần. <<<`n" -ForegroundColor Yellow
            & ssh @iArgs -t $ssh.Target "sudo bash ~/soc-lab-staging/tests/wazuh01/$RunRoot"
            $runExit = $LASTEXITCODE
        }
        Write-Run "$RunRoot exit=$runExit"
        if ($runExit -ne 0) { $script:fails++ }
        $null = Invoke-Native 'scp' (@($ssh.Args) + @('-q', "$($ssh.Target):soc-lab-run/*.txt", $ev))
        Invoke-HostChecks
        return
    }
    if (-not $Apply) {
        # --- 3. Đồng bộ (không apply): mọi việc phía wazuh01 trong t017-verify.sh, CÙNG một phiên ssh -t, sudo -v một lần.
        # Không dựa vào NOPASSWD (lần trước `sudo -n timeout … egress-check.sh` không khớp mục NOPASSWD vì lệnh là
        # `timeout`). Không đưa chuỗi có dấu " qua ssh (PS 5.1 làm mất → stat -c "%A %U:%G %n" hỏng).
        $remoteMode = if ($Verify) { 'verify' } else { 'sync' }
        Write-Run "PHIÊN SSH tương tác: t017-verify.sh $remoteMode"
        Write-Host "`n>>> Nhập mật khẩu sudo MỘT lần (sudo -v). <<<`n" -ForegroundColor Yellow
        & ssh @iArgs -t $ssh.Target "bash ~/soc-lab-staging/tests/wazuh01/t017-verify.sh $remoteMode"
        $runExit = $LASTEXITCODE
        Write-Run "t017-verify.sh $remoteMode exit=$runExit"
        if ($runExit -ne 0) { $script:fails++ }
        $null = Invoke-Native 'scp' (@($ssh.Args) + @('-q', "$($ssh.Target):soc-lab-run/*.txt", $ev))
        $ecFile = Join-Path $ev 'egress-check.txt'
        if ($Verify) {
            if (Test-Path $ecFile) {
                Get-Content $ecFile -Encoding UTF8 | Where-Object { $_ -match '^(FAIL|### KẾT QUẢ)|C16|C21' } | ForEach-Object { Write-Run "  $_" }
            } else { Write-Run 'FAIL không lấy được egress-check.txt'; $script:fails++ }
            Invoke-HostChecks
        }
        return
    }

    # --- 3b. Apply: job nền xác nhận dead-man bằng SSH MỚI (chỉ khoá, BatchMode) ---
    $job = Start-Job -ArgumentList $ssh.Args, $ssh.Target -ScriptBlock {
        param($sshArgs, $target)
        $ErrorActionPreference = 'Continue'
        $cond = 'test -e /run/soc-lab/deadman.armed && test -e /run/soc-lab/apply.done && [ "$(stat -c %Y /run/soc-lab/apply.done)" -ge "$(cat /run/soc-lab/deadman.armed)" ]'
        $deadline = (Get-Date).AddSeconds(900)
        while ((Get-Date) -lt $deadline) {
            & ssh @sshArgs $target $cond 2>$null
            if ($LASTEXITCODE -eq 0) { break }
            Start-Sleep -Seconds 3
        }
        if ((Get-Date) -ge $deadline) { return 'JOB: hết giờ chờ apply.done sau khi gài dead-man' }
        $o = & ssh @sshArgs $target "touch /tmp/soc-lab-deadman-ok && ss -ltnH 'sport = :22' | awk '{print `$4}'" 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) { return "JOB: SSH MỚI (chỉ khoá) THẤT BẠI sau apply → dead-man sẽ hoàn tác. ($o)" }
        return "JOB: $((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) dead-man xác nhận bằng SSH MỚI chỉ khoá (sshd nghe: $(($o | Out-String).Trim()))"
    }
    Write-Run 'APPLY: phiên SSH tương tác (t013-run.sh)'
    Write-Host "`n>>> Nhập mật khẩu sudo của $(($ssh.Target -split '@')[0]) MỘT lần. Toàn bộ ~6–8 phút (chờ dead-man 240 s). <<<`n" -ForegroundColor Yellow
    & ssh @iArgs -t $ssh.Target 'bash ~/soc-lab-staging/tests/wazuh01/t013-run.sh'
    $runExit = $LASTEXITCODE
    $jr = Receive-Job -Job $job -Wait -AutoRemoveJob; $job = $null
    Write-Run ($jr | Out-String).Trim()
    Write-Run "t013-run.sh exit=$runExit"
    if ($runExit -ne 0) { $script:fails++ }
    $null = Invoke-Native 'scp' (@($ssh.Args) + @('-q', "$($ssh.Target):soc-lab-run/*.txt", "$($ssh.Target):soc-lab-run/harden.log", $ev))
    Remove-Item (Join-Path $ev 'ipt1.txt'), (Join-Path $ev 'ipt2.txt') -ErrorAction SilentlyContinue
    Invoke-HostChecks
}
finally {
    if ($job) { Stop-Job $job -ErrorAction SilentlyContinue; Remove-Job $job -Force -ErrorAction SilentlyContinue }
    $null = Invoke-Ssh 'rm -f ~/soc-lab-staging/.env.wazuh01'   # có mật khẩu — không để lại trong home
    if ($Nat) {
        $null = Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, 'ethernet1') -AllowFail
        Start-Sleep -Seconds 3
        Add-SnapshotNote -Vm 'wazuh01' -Text "$($RunRoot): NGẮT ethernet1 (carrier=$(Invoke-Ssh "cat /sys/class/net/$natIf/carrier"))"
    }
    if ($natBefore -eq '1') {
        $null = Invoke-Vmrun -Vmrun $vmrun -Arguments @('connectNamedDevice', $vmx, 'ethernet1') -AllowFail
        Start-Sleep -Seconds 3
    }
    Write-Run "NIC NAT cuối: carrier=$(Invoke-Ssh "cat /sys/class/net/$natIf/carrier") (trước khi chạy: $natBefore — trả về như cũ)"
    Write-Run ("KẾT QUẢ {0}: {1}" -f $mode, $(if ($script:fails -eq 0) { 'PASS' } else { "FAIL ($($script:fails) mục)" }))
    Write-Host "Bằng chứng: $ev" -ForegroundColor Green
}
