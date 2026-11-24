<#
.SYNOPSIS
  T010 (SP5): vmrun có đọc được trạng thái NIC khi VM chạy không? + power cycle với startConnected FALSE/TRUE
  + quan sát bộ đếm Q1/Q2 ≥ 5 phút + đo thời lượng cửa sổ egress sau AccuracySec=1s.

.DESCRIPTION
  Nguồn sự thật cho trạng thái NIC = carrier trong guest đọc qua SSH trên NIC mgmt (/sys/class/net/<NAT>/carrier),
  KHÔNG phải vmrun. Mỗi phép đo ghi cả hai để so.
  0. (sudo, nhập mật khẩu MỘT lần) bootstrap-opt.sh — cài harden-egress mới (AccuracySec=1s, --status in bộ đếm) +
     sudoers (NOPASSWD --status) — rồi đo cửa sổ 1 phút tự đóng (NIC NAT vẫn NGẮT trong lúc đo).
  1. VM đang chạy: 3 vòng connectNamedDevice / disconnectNamedDevice → readVariable (vài tên biến) vs carrier.
  2. Power cycle, .vmx startConnected=FALSE, NIC đang CẮM trước khi tắt → stop soft → start → carrier (kỳ vọng 0).
  3. Power cycle, .vmx startConnected=TRUE → carrier (kỳ vọng 1) → giữ NIC NAT bật ≥ 5 phút (bộ lọc đã áp) →
     bộ đếm Q1/Q2 (sudo -n harden-egress.sh --status) + phân loại [UFW EGRESS BLOCK] + egress-check.
  4. Khôi phục startConnected=FALSE (power cycle) → carrier 0. finally: luôn ngắt NIC NAT, đảm bảo .vmx = FALSE.
  Bằng chứng: evidence/SPIKE-SP5/<ts>/. Thời gian ~15–20 phút (3 lần tắt/bật VM).

.EXAMPLE
  .\scripts\host\wazuh01-t010.ps1
#>
[CmdletBinding()]
param([int]$ObserveSeconds = 330)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole

$labEnv = Read-LabEnv
$repo = Get-LabRepoRoot
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vmx = (Resolve-Path -LiteralPath (Get-LabVmxPath -LabEnv $labEnv -Vm 'wazuh01')).Path
$ssh = Get-LabSshArgs -LabEnv $labEnv
$natIf = $labEnv['WAZUH_NAT_IFACE']
$nic = 'ethernet1'

$running = @(Get-RunningVmxPaths -Vmrun $vmrun)
$others = @($running | Where-Object { $_ -and ($_ -ine $vmx) })
if ($others.Count -gt 0) { throw "Có VM khác đang chạy: $($others -join ', ')." }
if (-not (Test-VmRunning -RunningPaths $running -VmxPath $vmx)) { throw 'wazuh01 chưa chạy.' }
if ((Read-VmxFile -Path $vmx)["$nic.startconnected"] -ne 'FALSE') { throw "$nic.startConnected trong .vmx không phải FALSE — kiểm tay trước." }

$ts = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmm')
$ev = Join-Path $repo "evidence\SPIKE-SP5\$ts"
New-Item -ItemType Directory -Force -Path $ev | Out-Null
$log = Join-Path $ev 'host-run.txt'
$tbl = Join-Path $ev 'nic-state-table.md'
function W([string]$t) { $l = ((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) + ' ' + $t; Write-Host $l; Add-LabUtf8Line -Path $log -Text $l }
Set-LabUtf8File -Path $tbl -Text ("| # | Bước | Thao tác trước đó | carrier $natIf (SSH, sự thật) | readVariable runtimeConfig $nic.startConnected | $nic.connected | $nic.present | .vmx startConnected |`n|---|---|---|---|---|---|---|---|`n")
$row = 0
function Read-Var([string]$name) {
    $o = & $vmrun -T ws readVariable $vmx runtimeConfig $name 2>&1
    $v = (($o | Out-String).Trim()); if ($LASTEXITCODE -ne 0) { $v = "ERR($LASTEXITCODE) $v" }; if (-not $v) { $v = '(rỗng)' }
    return $v
}
function Measure-Nic([string]$step, [string]$action) {
    Start-Sleep -Seconds 4
    $c = Invoke-LabSsh -Ssh $ssh -Command "cat /sys/class/net/$natIf/carrier"
    $sc = Read-Var "$nic.startConnected"; $cn = Read-Var "$nic.connected"; $pr = Read-Var "$nic.present"
    $vx = (Read-VmxFile -Path $vmx)["$nic.startconnected"]
    $script:row++
    Add-LabUtf8Line -Path $tbl -Text "| $($script:row) | $step | $action | $c | $sc | $cn | $pr | $vx |"
    W "[$step] $action → carrier=$c | readVariable startConnected=$sc connected=$cn present=$pr | vmx=$vx"
    return $c
}
function Set-NicStartConnected([string]$value) {
    # VM phải TẮT khi sửa .vmx
    if (Test-VmRunning -RunningPaths @(Get-RunningVmxPaths -Vmrun $vmrun) -VmxPath $vmx) { throw 'VM đang chạy — không sửa .vmx.' }
    Set-VmxSetting -Path $vmx -Key "$nic.startConnected" -Value $value
    W ".vmx $nic.startConnected = $value"
}
function Stop-Vm {
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('stop', $vmx, 'soft') | Out-Null
    $d = (Get-Date).AddSeconds(180)
    while ((Test-VmRunning -RunningPaths @(Get-RunningVmxPaths -Vmrun $vmrun) -VmxPath $vmx) -and (Get-Date) -lt $d) { Start-Sleep -Seconds 3 }
    if (Test-VmRunning -RunningPaths @(Get-RunningVmxPaths -Vmrun $vmrun) -VmxPath $vmx) { throw 'VM chưa tắt sau 180 s.' }
    W 'VM đã TẮT (stop soft)'
}
function Start-Vm {
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('start', $vmx, 'nogui') | Out-Null
    if (-not (Wait-LabSsh -Ssh $ssh -TimeoutSec 300)) { throw 'SSH không lên sau khi bật VM — dùng console VMware.' }
    W 'VM đã BẬT, SSH vào được'
}

try {
    # --- 0. bootstrap (sudo một lần) + đo cửa sổ 1 phút ---
    Publish-Wazuh01Staging -LabEnv $labEnv -Ssh $ssh -Tag $ts
    W 'STAGING xong'
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, $nic) -AllowFail | Out-Null
    W "NIC NAT ngắt trước bước 0: carrier=$(Invoke-LabSsh -Ssh $ssh -Command "cat /sys/class/net/$natIf/carrier")"
    Write-Host "`n>>> Nhập mật khẩu sudo của $($ssh.Target.Split('@')[0]) MỘT lần (bước 0). Các bước sau không cần. <<<`n" -ForegroundColor Yellow
    $iArgs = @($ssh.Args | ForEach-Object { if ($_ -eq 'BatchMode=yes') { 'BatchMode=no' } else { $_ } })
    $remote = 'set -e; sudo bash ~/soc-lab-staging/scripts/wazuh01/bootstrap-opt.sh >/dev/null && echo BOOTSTRAP OK; ' +
              'sudo -n /opt/soc-lab/scripts/wazuh01/harden-egress.sh --status >/dev/null && echo NOPASSWD-status OK; ' +
              'sudo /opt/soc-lab/scripts/wazuh01/harden-egress.sh --open-apt --minutes 1 --reason t010-accuracy; ' +
              'for i in $(seq 1 60); do test -e /run/soc-lab/egress-window.state || break; sleep 2; done; ' +
              'tail -n 2 /var/log/soc-lab/egress-window.log > ~/t010-window.txt; cat ~/t010-window.txt'
    & ssh @iArgs -t $ssh.Target $remote
    if ($LASTEXITCODE -ne 0) { throw "Bước 0 lỗi (exit $LASTEXITCODE)." }
    $win = Invoke-LabSsh -Ssh $ssh -Command 'cat ~/t010-window.txt'
    Set-LabUtf8File -Path (Join-Path $ev 'window-accuracy.txt') -Text ($win + "`n")
    W "Cửa sổ 1 phút (AccuracySec=1s): $($win -replace "`r?`n", ' | ')"

    # --- 1. VM chạy: 3 vòng connect/disconnect ---
    for ($r = 1; $r -le 3; $r++) {
        Invoke-Vmrun -Vmrun $vmrun -Arguments @('connectNamedDevice', $vmx, $nic) | Out-Null
        Measure-Nic "1.$r" 'connectNamedDevice' | Out-Null
        Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, $nic) | Out-Null
        Measure-Nic "1.$r" 'disconnectNamedDevice' | Out-Null
    }
    Add-SnapshotNote -Vm 'wazuh01' -Text 'T010: NIC NAT cắm/ngắt 3 vòng (bộ lọc egress đã áp)'

    # --- 2. power cycle, startConnected=FALSE, NIC đang cắm trước khi tắt ---
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('connectNamedDevice', $vmx, $nic) | Out-Null
    Measure-Nic '2' 'connect (trước power cycle, .vmx FALSE)' | Out-Null
    Stop-Vm
    Start-Vm
    Measure-Nic '2' 'stop soft → start (.vmx FALSE) — kỳ vọng carrier 0' | Out-Null

    # --- 3. power cycle, startConnected=TRUE + quan sát ≥ 5 phút ---
    Stop-Vm
    Set-NicStartConnected 'TRUE'
    Start-Vm
    $c3 = Measure-Nic '3' 'stop soft → start (.vmx TRUE) — kỳ vọng carrier 1'
    Add-SnapshotNote -Vm 'wazuh01' -Text "T010: bật VM với $nic.startConnected=TRUE (NIC NAT cắm lúc boot, bộ lọc đã áp) — quan sát Q1/Q2"
    $t3 = Invoke-LabSsh -Ssh $ssh -Command 'date +%s'
    W "Quan sát NIC NAT bật $ObserveSeconds s (không mở luật nào)…"
    Start-Sleep -Seconds $ObserveSeconds
    Measure-Nic '3' "sau $ObserveSeconds s quan sát" | Out-Null
    $st = Invoke-LabSsh -Ssh $ssh -Command 'sudo -n /opt/soc-lab/scripts/wazuh01/harden-egress.sh --status'
    $ec = Invoke-LabSsh -Ssh $ssh -Command 'sudo -n /opt/soc-lab/tests/wazuh01/egress-check.sh --require-online 60'
    $bl = Invoke-LabSsh -Ssh $ssh -Command 'bash /opt/soc-lab/tests/wazuh01/egress-block-summary.sh'
    $ts3 = Invoke-LabSsh -Ssh $ssh -Command "journalctl -u tailscaled -b --no-pager -o cat | grep -c 'UDP is blocked, trying ICMP'"
    $q = "### T010 bước 3 — NIC NAT bật từ boot ($nic.startConnected=TRUE), quan sát $ObserveSeconds s`n" +
         "`n--- harden-egress.sh --status (bộ đếm từ lần nạp lúc boot)`n$st`n" +
         "`n--- [UFW EGRESS BLOCK] từ boot, gom theo PROTO/cổng (LOG không ghi tiến trình)`n$bl`n" +
         "`n--- tailscaled journal: số lần 'UDP is blocked, trying ICMP' từ boot: $ts3`n" +
         "`n--- egress-check --require-online 60`n$ec`n"
    $qf = Join-Path $ev 'q-counters-observe.txt'
    Set-LabUtf8File -Path $qf -Text $q
    W "Bộ đếm + phân loại → q-counters-observe.txt"

    # --- 4. khôi phục startConnected=FALSE ---
    Stop-Vm
    Set-NicStartConnected 'FALSE'
    Start-Vm
    Measure-Nic '4' 'stop soft → start (.vmx FALSE, khôi phục) — kỳ vọng carrier 0' | Out-Null
}
finally {
    try {
        $isRun = Test-VmRunning -RunningPaths @(Get-RunningVmxPaths -Vmrun $vmrun) -VmxPath $vmx
        if ((Read-VmxFile -Path $vmx)["$nic.startconnected"] -ne 'FALSE') {
            W "finally: .vmx còn startConnected TRUE → khôi phục FALSE"
            if ($isRun) { Stop-Vm }
            Set-NicStartConnected 'FALSE'
            Start-Vm; $isRun = $true
        }
        if ($isRun) {
            Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, $nic) -AllowFail | Out-Null
            Start-Sleep -Seconds 3
            W "KẾT THÚC: NIC NAT ngắt, carrier=$(Invoke-LabSsh -Ssh $ssh -Command "cat /sys/class/net/$natIf/carrier") (SSH NIC mgmt); .vmx=$((Read-VmxFile -Path $vmx)["$nic.startconnected"])"
            Add-SnapshotNote -Vm 'wazuh01' -Text "T010: kết thúc — NIC NAT ngắt, $nic.startConnected=FALSE"
        }
    } catch { Write-Host "finally lỗi: $($_.Exception.Message) — KIỂM TAY .vmx và NIC NAT" -ForegroundColor Red }
}
Write-Host "`nXong. Bằng chứng: $ev — báo Claude để kết luận SP5." -ForegroundColor Green
Get-Content -Path $tbl -Encoding UTF8
