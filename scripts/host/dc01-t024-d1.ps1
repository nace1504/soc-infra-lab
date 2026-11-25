<#
.SYNOPSIS
  T024 nghiệm thu D1 cho dc01: vmrun CopyFileFromHostToGuest một file thử, so SHA-256 host ↔ guest, đo lệch giờ UTC.

.DESCRIPTION
  Chủ dự án chạy trên PowerShell của mình (dc01 đang chạy, VMware Tools đã lên). Mật khẩu lấy bằng Get-Credential:
  không vào lịch sử lệnh, không in ra, không ghi file. Lưu ý: vmrun chỉ nhận mật khẩu qua đối số -gp nên mật khẩu có
  mặt trong dòng lệnh của tiến trình vmrun trong vài giây (chỉ thấy được trên chính host) — chấp nhận cho lab.
  Các bước:
    1. Tạo file thử trên host (%TEMP%\t024-copy-test.txt), tính SHA-256.
    2. CopyFileFromHostToGuest → C:\Users\Administrator\t024-copy-test.txt.
    3. runProgramInGuest powershell: tính SHA-256 trong guest + ghi [DateTime]::UtcNow → C:\Users\Administrator\t024-result.txt;
       ghi giờ UTC của host ngay trước/sau lệnh (khoảng chặn).
    4. CopyFileFromGuestToHost file kết quả, so hash, tính lệch giờ = guest − trung điểm [trước, sau] (sai số ≤ nửa khoảng).
    5. Ghi evidence/T024/<ts>/copy-test.txt (không có mật khẩu). Dọn file thử trong guest.

.EXAMPLE
  .\scripts\host\dc01-t024-d1.ps1
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force
Initialize-LabConsole
$labEnv = Read-LabEnv
$vmrun = Get-LabVmrunPath -LabEnv $labEnv
$vmx = (Resolve-Path -LiteralPath (Get-LabVmxPath -LabEnv $labEnv -Vm 'dc01')).Path

$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$ts = (Get-Date).ToUniversalTime().ToString('yyyyMMdd-HHmm')
$evDir = Join-Path $repo "evidence\T024\$ts"
New-Item -ItemType Directory -Force $evDir | Out-Null
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$m) { $log.Add($m); Write-Host $m }

$cred = Get-Credential -UserName 'Administrator' -Message 'dc01 Administrator (WIN_ADMIN_PASSWORD)'
$gu = $cred.UserName; $gp = $cred.GetNetworkCredential().Password
function Invoke-Guest([string[]]$GuestArgs) {
    $out = & $vmrun -T ws -gu $gu -gp $gp @GuestArgs 2>&1
    $code = $LASTEXITCODE
    $txt = ($out | Out-String).Trim()
    # Không bao giờ in đối số (chứa mật khẩu) — chỉ in tên lệnh + exit code + output của vmrun
    Write-Log ("vmrun {0} → exit {1} {2}" -f $GuestArgs[0], $code, $txt)
    if ($code -ne 0) { throw "vmrun $($GuestArgs[0]) thất bại (exit $code)" }
    if ($txt -match 'non-zero exit code') { throw "vmrun $($GuestArgs[0]): chương trình trong guest thoát lỗi ($txt)" }
}

$hostFile = Join-Path $env:TEMP 't024-copy-test.txt'
$guestFile = 'C:\Users\Administrator\t024-copy-test.txt'
$guestRes = 'C:\Users\Administrator\t024-result.txt'
$hostRes = Join-Path $env:TEMP 't024-result.txt'

try {
    Write-Log "# T024 D1 dc01 — $((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) — vmx $vmx"
    "T024 copy test $([guid]::NewGuid()) $((Get-Date).ToUniversalTime().ToString('o'))" | Set-Content -Path $hostFile -Encoding ascii -NoNewline
    $hHost = (Get-FileHash -Algorithm SHA256 $hostFile).Hash
    Write-Log "host  SHA256 $hHost  $hostFile"

    Invoke-Guest @('CopyFileFromHostToGuest', $vmx, $hostFile, $guestFile)

    # -EncodedCommand (UTF-16LE base64): PS 5.1 không escape dấu " khi truyền đối số cho exe native, và xuống dòng
    # trong -Command tách lệnh → lần chạy 20261125-1250 chỉ ghi được dòng giờ. Mã hoá tránh hẳn chuyện quoting.
    $guestScript = @"
`$ErrorActionPreference = 'Stop'
try {
    `$t = [DateTime]::UtcNow.ToString('o')
    `$h = (Get-FileHash -Algorithm SHA256 -LiteralPath '$guestFile').Hash
    @("HASH=`$h", "UTC=`$t") | Set-Content -Encoding ascii -LiteralPath '$guestRes'
} catch {
    @("ERR=`$(`$_.Exception.Message)") | Set-Content -Encoding ascii -LiteralPath '$guestRes'
}
"@
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($guestScript))
    $before = [DateTime]::UtcNow
    Invoke-Guest @('runProgramInGuest', $vmx, 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe', '-NoProfile', '-NonInteractive', '-EncodedCommand', $enc)
    $after = [DateTime]::UtcNow

    Remove-Item $hostRes -ErrorAction SilentlyContinue
    Invoke-Guest @('CopyFileFromGuestToHost', $vmx, $guestRes, $hostRes)
    if (-not (Test-Path $hostRes)) { throw "Không có file kết quả trên host sau CopyFileFromGuestToHost ($hostRes)" }
    $res = @(Get-Content $hostRes | Where-Object { $_ -and $_.Trim() })
    Write-Log ("file kết quả guest ({0} dòng): {1}" -f $res.Count, ($res -join ' | '))
    $errLine = $res | Where-Object { $_ -like 'ERR=*' } | Select-Object -First 1
    if ($errLine) { throw "Guest báo lỗi: $errLine" }
    $hLine = $res | Where-Object { $_ -match '^HASH=([0-9A-Fa-f]{64})$' } | Select-Object -First 1
    $tLine = $res | Where-Object { $_ -like 'UTC=*' } | Select-Object -First 1
    if (-not $hLine) { throw "File kết quả thiếu dòng HASH=<64 hex>" }
    if (-not $tLine) { throw "File kết quả thiếu dòng UTC=<ISO 8601>" }
    $hGuest = ($hLine -replace '^HASH=', '').ToUpper()
    $tGuest = [DateTime]::MinValue
    if (-not [DateTime]::TryParse(($tLine -replace '^UTC=', ''), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$tGuest)) {
        throw "Không đọc được giờ guest: $tLine"
    }
    $tGuest = $tGuest.ToUniversalTime()
    Write-Log "guest SHA256 $hGuest  $guestFile"
    Write-Log ("hash: {0}" -f $(if ($hGuest -eq $hHost) { 'PASS (khớp)' } else { 'FAIL (khác)' }))

    $mid = $before.AddTicks(($after - $before).Ticks / 2)
    $skew = ($tGuest - $mid).TotalSeconds; $err = ($after - $before).TotalSeconds / 2
    Write-Log ("giờ: host trước {0:o} | guest {1:o} | host sau {2:o}" -f $before, $tGuest, $after)
    Write-Log ("lệch guest − host = {0:+0.00;-0.00} s (± {1:0.00} s = nửa thời gian chạy vmrun) → {2}" -f $skew, $err, $(if ([math]::Abs($skew) + $err -le 2) { 'PASS (≤ 2 s)' } elseif ([math]::Abs($skew) - $err -gt 2) { 'FAIL (> 2 s)' } else { 'KHÔNG KẾT LUẬN (sai số đo quá lớn)' }))

    Invoke-Guest @('deleteFileInGuest', $vmx, $guestRes)
    Invoke-Guest @('deleteFileInGuest', $vmx, $guestFile)
    Remove-Item $hostRes -ErrorAction SilentlyContinue
}
catch {
    Write-Log "FAIL: $($_.Exception.Message)"
    Write-Log "(giữ file kết quả để chẩn đoán, nếu có: $hostRes — không chứa mật khẩu)"
    throw
}
finally {
    $gp = $null; $cred = $null
    $log | Out-File -Encoding utf8 (Join-Path $evDir 'copy-test.txt')
    Write-Host "Evidence: $(Join-Path $evDir 'copy-test.txt')"
}
