<#
.SYNOPSIS
  T009 (SP2): tailscaled khi KHÔNG có DNS hệ thống ra ngoài (restart, kill -9, reboot) + tắt logtail
  (TS_NO_LOGS_NO_SUPPORT) + MagicDNS cho wazuh01 — người dùng nhập mật khẩu sudo MỘT lần.

.DESCRIPTION
  1. Kiểm: chỉ wazuh01 chạy; bộ lọc egress đã áp (egress-check C01/C07/C08 PASS) — cắm NIC NAT ở đây KHÔNG phải
     cửa sổ provisioning.
  2. Phân giải log.tailscale.com TRÊN HOST (thông tin công khai) → dải /24 để đếm gói (VM không có DNS ra ngoài).
  3. Staging + cắm NIC NAT → phiên sudo: bootstrap-opt.sh → tests/wazuh01/t009-probe.sh (DNS ngoài bị chặn,
     mốc logtail 120 s, cài drop-in 20-soc-nologs, 3× restart + 2× kill -9 đo thời gian online + đếm gói logtail,
     MagicDNS, egress-check 18/18).
  4. Reboot (vmrun reset soft — NIC NAT giữ trạng thái cắm, T008) → t009-postboot.sh (BatchMode, sudo -n egress-check).
  5. LUÔN ngắt NIC NAT, xác nhận carrier=0 qua SSH (SP5). Bằng chứng: evidence/SPIKE-SP2/<ts>/ (che IP công khai).

.EXAMPLE
  .\scripts\host\wazuh01-t009.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole

$labEnv = Read-LabEnv
$repo = Get-LabRepoRoot
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vmx = (Resolve-Path -LiteralPath (Get-LabVmxPath -LabEnv $labEnv -Vm 'wazuh01')).Path
$ssh = Get-LabSshArgs -LabEnv $labEnv
$nic = 'ethernet1'

$running = @(Get-RunningVmxPaths -Vmrun $vmrun)
if (@($running | Where-Object { $_ -and ($_ -ine $vmx) }).Count -gt 0) { throw 'Có VM khác đang chạy.' }
if (-not (Test-VmRunning -RunningPaths $running -VmxPath $vmx)) { throw 'wazuh01 chưa chạy.' }
$pre = Invoke-LabSsh -Ssh $ssh -Command 'sudo -n /opt/soc-lab/tests/wazuh01/egress-check.sh'
foreach ($c in @('C01-ufw-active', 'C07-nat-drop', 'C08-tailscaled-chain')) {
    if ($pre -notmatch "(?m)^PASS $c") { throw "Bộ lọc egress chưa đạt ($c) — không cắm NIC NAT. Chạy lại T008." }
}

$ts = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmm')
$ev = Join-Path $repo "evidence\SPIKE-SP2\$ts"
New-Item -ItemType Directory -Force -Path $ev | Out-Null
$log = Join-Path $ev 'host-run.txt'
function W([string]$t) { $l = ((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) + ' ' + $t; Write-Host $l; Add-LabUtf8Line -Path $log -Text $l }
function Hide([string]$p) {
    if (-not (Test-Path $p)) { return }
    $t = [IO.File]::ReadAllText($p)
    $t = [regex]::Replace($t, '(\d{1,3}\.){3}\d{1,3}:\d+ \(stun\)', '<public-ip>:<port> (stun)')
    $t = [regex]::Replace($t, '(v4a|v6a)=[^ ,\r\n]+', '$1=<masked>')
    $t = [regex]::Replace($t, 'MAC=[0-9a-f:]+', 'MAC=<masked>')
    Set-LabUtf8File -Path $p -Text $t
}
function Get-Remote([string]$remote, [string]$name) {
    $dst = Join-Path $ev $name
    & scp @($ssh.Args) "$($ssh.Target):$remote" $dst 2>&1 | Out-Null
    Hide $dst
}

# --- 2. dải IP của log.tailscale.com (phân giải trên host, nhiều lần) ---
$ips = @()
for ($i = 0; $i -lt 4; $i++) {
    $ips += @(Resolve-DnsName -Name 'log.tailscale.com' -Type A -DnsOnly -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress } | ForEach-Object { $_.IPAddress })
    Start-Sleep -Milliseconds 500
}
$ips = @($ips | Sort-Object -Unique)
if ($ips.Count -eq 0) { throw 'Không phân giải được log.tailscale.com trên host.' }
$nets = @($ips | ForEach-Object { ($_ -replace '\.\d+$', '.0') + '/24' } | Sort-Object -Unique)
$logNet = $nets[0]
W "log.tailscale.com (host DNS): $($ips -join ', ') → đếm dải $logNet$(if ($nets.Count -gt 1) { " (CẢNH BÁO: nhiều dải: $($nets -join ', '); chỉ đếm dải đầu)" })"

$nicOn = $false
try {
    Publish-Wazuh01Staging -LabEnv $labEnv -Ssh $ssh -Tag $ts
    W 'STAGING xong'
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('connectNamedDevice', $vmx, $nic) | Out-Null
    $nicOn = $true
    Start-Sleep -Seconds 3
    W "NIC NAT CẮM (bộ lọc egress đã áp): $((Get-LabNicCarrier -LabEnv $labEnv -Vm 'wazuh01').Detail)"
    Add-SnapshotNote -Vm 'wazuh01' -Text 'T009: NIC NAT cắm (bộ lọc egress đã áp) — đo SP2'

    Write-Host "`n>>> Nhập mật khẩu sudo của $($ssh.Target.Split('@')[0]) MỘT lần. Phần trong VM mất ~7 phút. <<<`n" -ForegroundColor Yellow
    $iArgs = @($ssh.Args | ForEach-Object { if ($_ -eq 'BatchMode=yes') { 'BatchMode=no' } else { $_ } })
    $remote = 'set -e; sudo bash ~/soc-lab-staging/scripts/wazuh01/bootstrap-opt.sh >/dev/null && echo BOOTSTRAP OK; ' +
              "sudo /opt/soc-lab/tests/wazuh01/t009-probe.sh $logNet"
    & ssh @iArgs -t $ssh.Target $remote
    $code = $LASTEXITCODE
    Get-Remote 't009-probe.txt' 't009-probe.txt'
    W "probe exit=$code → t009-probe.txt"
    if ($code -ne 0) { throw "Probe lỗi (exit $code)." }

    # --- 4. reboot ---
    W 'REBOOT (vmrun reset soft — NIC NAT giữ trạng thái cắm)'
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('reset', $vmx, 'soft') | Out-Null
    Start-Sleep -Seconds 15
    if (-not (Wait-LabSsh -Ssh $ssh -TimeoutSec 300)) { throw 'SSH không lên sau reboot — console VMware / revert 03-tailscale-joined.' }
    W "SSH lên lại; $((Get-LabNicCarrier -LabEnv $labEnv -Vm 'wazuh01').Detail)"
    $pb = Invoke-LabSsh -Ssh $ssh -Command "bash /opt/soc-lab/tests/wazuh01/t009-postboot.sh $logNet"
    $pbf = Join-Path $ev 't009-postboot.txt'
    Set-LabUtf8File -Path $pbf -Text ($pb + "`n"); Hide $pbf
    W 'postboot xong → t009-postboot.txt'
}
finally {
    if ($nicOn) {
        Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, $nic) -AllowFail | Out-Null
        Start-Sleep -Seconds 3
        $c = Get-LabNicCarrier -LabEnv $labEnv -Vm 'wazuh01'
        W "NIC NAT NGẮT (cuối T009): $($c.Detail)"
        Add-SnapshotNote -Vm 'wazuh01' -Text "T009: NIC NAT ngắt sau đo ($($c.Detail))"
        if ($c.Carrier -ne $false) { Write-Host 'CẢNH BÁO: chưa xác nhận NIC NAT đã ngắt — kiểm tay!' -ForegroundColor Red }
    }
    Get-Remote '/var/log/soc-lab/harden.log' 'harden.log'
}
Write-Host "`nXong. Bằng chứng: $ev — báo Claude để kết luận SP2." -ForegroundColor Green
Select-String -Path (Join-Path $ev '*.txt') -Pattern 'TÓM TẮT|gói tới|→ đo lúc|tổng số lần thấy|### KẾT QUẢ' | ForEach-Object { $_.Line }
