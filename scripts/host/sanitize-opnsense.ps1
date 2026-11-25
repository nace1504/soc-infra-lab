<#
.SYNOPSIS
  Che bí mật trong config.xml export của OPNsense (fw01) để đưa vào repo (T029).

.DESCRIPTION
  Đọc bản backup (ngoài repo, vd. D:\VMs\soc-lab\backups\fw01\config-*.xml), ghi bản đã che ra
  configs/opnsense/config.sanitized.xml. Giá trị bị thay bằng "REDACTED"; KHÔNG in giá trị gốc ra màn hình.
  Quy tắc (theo tên thẻ, không phân biệt hoa/thường):
    1. Mọi thẻ khớp password|privatekey|apikey|secret → REDACTED (kể cả thẻ rỗng — để kiểm nghiệm thu T029 chỉ thấy
       REDACTED trên mọi dòng khớp mẫu này).
    2. Thẻ CÓ giá trị khớp ^prv$ (khoá riêng cert, base64) | ^key$ | psk | presharedkey | otp_seed | authorizedkeys |
       community | token | ^hash$ → REDACTED.
  Sau khi ghi, tự kiểm (exit 1 nếu FAIL): (a) mọi dòng khớp 'password|privatekey|apikey|secret' chỉ có REDACTED;
  (b) không còn hash bcrypt ($2y$/$2b$), "PRIVATE KEY", "ssh-ed25519"/"ssh-rsa"; (c) mọi <prv> = REDACTED.
  Bản đã che KHÔNG dùng để khôi phục fw01 (dùng bản backup gốc ngoài repo).

.EXAMPLE
  .\scripts\host\sanitize-opnsense.ps1 -InputPath D:\VMs\soc-lab\backups\fw01\config-after-step11-20261125-175052.xml
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$InputPath,
    [string]$OutputPath
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if (-not $OutputPath) { $OutputPath = Join-Path $repo 'configs\opnsense\config.sanitized.xml' }
$in = (Resolve-Path -LiteralPath $InputPath).Path
if ($in.StartsWith($repo, [StringComparison]::OrdinalIgnoreCase)) { throw "Bản gốc phải nằm NGOÀI repo ($in)." }

$always = '(?i)password|privatekey|apikey|secret'
$ifValue = '(?i)^prv$|^key$|psk|presharedkey|otp_seed|authorizedkeys|community|token|^hash$'

$xml = New-Object System.Xml.XmlDocument
$xml.PreserveWhitespace = $true
$xml.Load($in)
$counts = @{}
foreach ($n in $xml.SelectNodes('//*')) {
    $name = $n.LocalName
    $hasElemChild = $false
    foreach ($c in $n.ChildNodes) { if ($c.NodeType -eq [System.Xml.XmlNodeType]::Element) { $hasElemChild = $true; break } }
    if ($hasElemChild) { continue }                       # chỉ che thẻ lá
    $val = $n.InnerText
    $hit = ($name -match $always) -or (($name -match $ifValue) -and $val.Trim().Length -gt 0)
    if ($hit) {
        $n.InnerText = 'REDACTED'
        $k = "$($n.ParentNode.LocalName)/$name"; $counts[$k] = 1 + [int]$counts[$k]
    }
}
$dir = Split-Path $OutputPath -Parent
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
$settings = New-Object System.Xml.XmlWriterSettings
$settings.Encoding = New-Object System.Text.UTF8Encoding($false)
$w = [System.Xml.XmlWriter]::Create($OutputPath, $settings); $xml.Save($w); $w.Close()

Write-Host "Nguồn : $in"
Write-Host "Đích  : $OutputPath"
Write-Host 'Đã che (cha/thẻ → số lần):'
$counts.GetEnumerator() | Sort-Object Name | ForEach-Object { Write-Host ('  {0,-45} {1}' -f $_.Name, $_.Value) }

# --- Tự kiểm ---
$fail = 0
$lines = Select-String -LiteralPath $OutputPath -Pattern 'password|privatekey|apikey|secret'
foreach ($l in $lines) {
    $vals = [regex]::Matches($l.Line, '>([^<]*)<') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_.Trim() }
    if ($vals | Where-Object { $_ -ne 'REDACTED' }) { Write-Host "FAIL dòng $($l.LineNumber): còn giá trị không phải REDACTED" -ForegroundColor Red; $fail++ }
}
foreach ($p in '\$2[aby]\$', 'PRIVATE KEY', 'ssh-ed25519', 'ssh-rsa') {
    $m = @(Select-String -LiteralPath $OutputPath -Pattern $p)
    if ($m.Count) { Write-Host "FAIL: còn mẫu '$p' ($($m.Count) dòng)" -ForegroundColor Red; $fail++ }
}
$chk = New-Object System.Xml.XmlDocument; $chk.Load($OutputPath)
foreach ($n in $chk.SelectNodes('//prv')) { if ($n.InnerText -ne 'REDACTED') { Write-Host 'FAIL: <prv> chưa che' -ForegroundColor Red; $fail++ } }
Write-Host ("Dòng khớp 'password|privatekey|apikey|secret': {0} — tất cả REDACTED: {1}" -f $lines.Count, $(if ($fail) { 'KHÔNG' } else { 'CÓ' }))
if ($fail) { Write-Host "SANITIZE: FAIL ($fail)" -ForegroundColor Red; exit 1 }
Write-Host 'SANITIZE: PASS' -ForegroundColor Green
