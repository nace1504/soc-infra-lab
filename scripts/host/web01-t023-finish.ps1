<#
.SYNOPSIS
  T023 bước 10: tắt SSH mật khẩu trên web01 + bật link ens33 (không địa chỉ) — nhập mật khẩu sudo MỘT lần.
  Phiên sudo CHỜ một phiên SSH MỚI bằng khoá (job nền) xác nhận rồi mới giữ cấu hình; không có → tự hoàn tác.
  Sau đó kiểm từ host: đăng nhập mật khẩu bị từ chối, carrier ens33 qua SSH. Bằng chứng: evidence/T023/<ts>/.
.EXAMPLE
  .\scripts\host\web01-t023-finish.ps1
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole

$labEnv = Read-LabEnv
$ssh = Get-LabVmSsh -LabEnv $labEnv -Vm 'web01'
if ($null -eq $ssh) { throw 'Thiếu SSH_TARGET_WEB01 trong .env.' }
$repo = Get-LabRepoRoot
$ts = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmm')
$ev = Join-Path $repo "evidence\T023\$ts"
New-Item -ItemType Directory -Force -Path $ev | Out-Null
$log = Join-Path $ev 'finish.txt'
function W([string]$t) { $l = ((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) + ' ' + $t; Write-Host $l; Add-LabUtf8Line -Path $log -Text $l }

& scp @($ssh.Args) -q (Join-Path $repo 'scripts\web01\t023-finish.sh') "$($ssh.Target):t023-finish.sh"
if ($LASTEXITCODE -ne 0) { throw 'scp thất bại.' }
W "đã chép t023-finish.sh lên $($ssh.Target)"

$job = Start-Job -ArgumentList $ssh.Args, $ssh.Target -ScriptBlock {
    param($a, $t)
    $d = (Get-Date).AddSeconds(600)
    while ((Get-Date) -lt $d) { & ssh @a $t 'test -e /run/soc-t023.ready' 2>$null; if ($LASTEXITCODE -eq 0) { break }; Start-Sleep 2 }
    $o = & ssh @a $t 'touch /tmp/soc-t023-ok && echo NEW_SESSION_KEY_OK' 2>&1
    return ($o | Out-String).Trim()
}
Write-Host "`n>>> Nhập mật khẩu sudo của web01 khi được hỏi (một lần). <<<`n" -ForegroundColor Yellow
$iArgs = @($ssh.Args | ForEach-Object { if ($_ -eq 'BatchMode=yes') { 'BatchMode=no' } else { $_ } })
# Không pipe output ssh -t trong PowerShell (giữ TTY cho mật khẩu sudo); log ghi bằng tee trong VM rồi kéo về
& ssh @iArgs -t $ssh.Target 'set -o pipefail; sudo bash ~/t023-finish.sh 2>&1 | tee ~/t023-finish.log; rc=$?; rm -f ~/t023-finish.sh; exit $rc'
$code = $LASTEXITCODE
$jr = Receive-Job $job -Wait -AutoRemoveJob
Add-LabUtf8Line -Path $log -Text ((Invoke-LabSsh -Ssh $ssh -Command 'cat ~/t023-finish.log && rm -f ~/t023-finish.log') -replace '\r', '')
W "phiên mới (job): $jr"
W "t023-finish exit=$code"

# Kiểm từ host: mật khẩu bị từ chối (chỉ còn publickey), khoá vẫn vào được, carrier ens33
# Lần thử này CỐ Ý thất bại: ssh in "Permission denied (publickey)" ra stderr. PS 5.1 bọc stderr của exe khi 2>&1
# thành NativeCommandError (dòng đỏ) — tạm Continue + đổi ErrorRecord thành chuỗi; chấm điểm theo EXIT CODE.
$eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
$pw = & ssh -o BatchMode=yes -o PubkeyAuthentication=no -o PreferredAuthentications=password,keyboard-interactive -o StrictHostKeyChecking=yes -o ConnectTimeout=10 $ssh.Target 'true' 2>&1 | ForEach-Object { "$_" }
$pwCode = $LASTEXITCODE
$ErrorActionPreference = $eap
$pwText = (($pw | Out-String).Trim()) -replace '\s+', ' '
# 255 = ssh không xác thực được; "(publickey)" = server chỉ còn mời phương thức khoá (mật khẩu đã tắt)
$pwPass = ($pwCode -eq 255) -and ($pwText -match 'Permission denied \(publickey\)')
W ("{0} từ chối đăng nhập không khoá: exit={1} (kỳ vọng 255), server chỉ mời publickey={2} — '{3}'" -f $(if ($pwPass) { 'PASS' } else { 'FAIL' }), $pwCode, ($pwText -match '\(publickey\)'), $pwText)
if (-not $pwPass) { $code = 1 }
W "SSH bằng khoá: $(Invoke-LabSsh -Ssh $ssh -Command 'echo KEY_OK $(hostname)')"
W "carrier: $((Get-LabNicCarrier -LabEnv $labEnv -Vm 'web01').Detail)"
Write-Host "`nXong. Bằng chứng: $log" -ForegroundColor Green
if ($code -ne 0) { exit 1 }
