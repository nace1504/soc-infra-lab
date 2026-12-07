<#
.SYNOPSIS
  T005: mở cửa sổ provisioning cho wazuh01 (kết nối NIC NAT), chạy cài + join Tailscale qua SSH tương tác,
  rồi LUÔN ngắt NIC NAT và xác nhận carrier down qua SSH trên NIC1 (không dùng vmrun readVariable — SP5).

.DESCRIPTION
  - Từ chối nếu có VM khác đang chạy (wazuh01 phải là VM duy nhất trên VMnet8).
  - Auth key đọc từ .env (TS_WAZUH_AUTHKEY), đưa sang VM qua biến môi trường LC_TSKEY (sshd: AcceptEnv LC_*);
    KHÔNG in, KHÔNG ghi ra đĩa, KHÔNG nằm trên dòng lệnh. Trong VM: printf "$LC_TSKEY" | sudo tailscale-join.sh.
  - Bạn nhập mật khẩu sudo của user quản trị một lần (bootstrap-opt.sh cài lại /opt/soc-lab có tailscale-join.sh).
  - Ghi giờ mở/đóng (UTC) vào docs/01-ky-thuat/snapshots/wazuh01.md và evidence/T005/<ts>/window.txt.

.EXAMPLE
  .\scripts\host\wazuh01-tailscale-window.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole   # giải mã output ssh.exe/vmrun bằng UTF-8 (PS 5.1)

$labEnv = Read-LabEnv
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vmx = (Resolve-Path -LiteralPath (Get-LabVmxPath -LabEnv $labEnv -Vm 'wazuh01')).Path
$ssh = Get-LabSshArgs -LabEnv $labEnv
$natIf = $labEnv['WAZUH_NAT_IFACE']
if (-not $natIf) { throw 'Thiếu WAZUH_NAT_IFACE trong .env.' }
$key = $labEnv['TS_WAZUH_AUTHKEY']
if (-not $key -or -not $key.StartsWith('tskey-auth-')) { throw 'TS_WAZUH_AUTHKEY trống hoặc sai dạng (giá trị không in ra).' }

$running = @(Get-RunningVmxPaths -Vmrun $vmrun)
$others = @($running | Where-Object { $_ -and ($_ -ine $vmx) })
if ($others.Count -gt 0) { throw "Có VM khác đang chạy: $($others -join ', ') — tắt trước khi mở cửa sổ." }
if (-not (Test-VmRunning -RunningPaths $running -VmxPath $vmx)) { throw 'wazuh01 chưa chạy.' }

$ts = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmm')
$evDir = Join-Path (Get-LabRepoRoot) "evidence\T005\$ts"
New-Item -ItemType Directory -Force -Path $evDir | Out-Null
$log = Join-Path $evDir 'window.txt'
function Write-Win([string]$t) {
    $line = ((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) + ' ' + $t
    Write-Host $line
    Add-LabUtf8Line -Path $log -Text $line
}
function Get-Carrier {
    $r = & ssh @($ssh.Args) $ssh.Target "cat /sys/class/net/$natIf/carrier; ip -br link show $natIf | sed -E 's/([0-9a-f]{2}:){5}[0-9a-f]{2}/XX:XX:XX:XX:XX:XX/'" 2>&1
    return ($r | Out-String).Trim()
}

# Không dùng dấu " trong lệnh remote (PowerShell 5.1 làm hỏng " lồng khi truyền cho ssh.exe). Khoá không có khoảng trắng.
$remote = 'set -e; sudo bash ~/soc-lab-staging/scripts/wazuh01/bootstrap-opt.sh >/dev/null && echo BOOTSTRAP OK; ' +
          'printf %s $LC_TSKEY | sudo /opt/soc-lab/scripts/wazuh01/tailscale-join.sh; unset LC_TSKEY'
$exitCode = -1
try {
    Write-Win "OPEN  provisioning window wazuh01/ethernet1 (T005: cài + join Tailscale)"
    Add-SnapshotNote -Vm 'wazuh01' -Text 'MỞ cửa sổ provisioning (ethernet1 kết nối) — T005 cài/join Tailscale'
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('connectNamedDevice', $vmx, 'ethernet1') | Out-Null
    $deadline = (Get-Date).AddSeconds(30)
    do { Start-Sleep -Seconds 2; $c = Get-Carrier } until ($c.StartsWith('1') -or (Get-Date) -gt $deadline)
    Write-Win "carrier sau connect: $($c -replace "`r?`n", ' | ')"
    if (-not $c.StartsWith('1')) { throw "$natIf không lên carrier." }

    Write-Host "`n>>> Nhập mật khẩu sudo của $($ssh.Target.Split('@')[0]) khi được hỏi. <<<`n" -ForegroundColor Yellow
    $env:LC_TSKEY = $key
    # Phiên tương tác (cần tty cho mật khẩu sudo): giữ mọi tham số SSH chung, chỉ đổi BatchMode
    $iArgs = @($ssh.Args | ForEach-Object { if ($_ -eq 'BatchMode=yes') { 'BatchMode=no' } else { $_ } })
    & ssh @iArgs -o SendEnv=LC_TSKEY -t $ssh.Target $remote
    $exitCode = $LASTEXITCODE
    Write-Win "join exit=$exitCode"
}
finally {
    Remove-Item Env:\LC_TSKEY -ErrorAction SilentlyContinue
    $key = $null
    Invoke-Vmrun -Vmrun $vmrun -Arguments @('disconnectNamedDevice', $vmx, 'ethernet1') -AllowFail | Out-Null
    Start-Sleep -Seconds 4
    $c = Get-Carrier
    Write-Win "CLOSE provisioning window — carrier sau disconnect (SSH qua NIC1): $($c -replace "`r?`n", ' | ')"
    Add-SnapshotNote -Vm 'wazuh01' -Text "ĐÓNG cửa sổ provisioning (ethernet1 ngắt; carrier=$(($c -split "`r?`n")[0]) qua SSH) — T005 join exit=$exitCode"
    if (-not $c.StartsWith('0')) { Write-Host "CẢNH BÁO: $natIf chưa mất carrier — kiểm tay ngay!" -ForegroundColor Red }
}
if ($exitCode -ne 0) { throw "Cài/join Tailscale lỗi (exit $exitCode). NIC NAT đã ngắt. Xem output phía trên." }
Write-Host "Xong. Bằng chứng: $evDir (window.txt). Báo Claude để thu t005-verify.txt và kiểm tiếp." -ForegroundColor Green
