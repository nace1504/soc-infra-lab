<#
.SYNOPSIS
  Render configs/tailscale/policy.hujson với INFRA_ADMIN_LOGIN và SOAR_WEBHOOK_PORT từ .env, in ra stdout.

.DESCRIPTION
  Dùng cho T004 (dán tay vào Admin console → Access controls) và sau này cho tailscale-policy-apply.ps1.
  Kết quả chỉ chứa email quản trị + số cổng, KHÔNG chứa token/auth key. Không ghi ra file trong repo.

.EXAMPLE
  .\scripts\host\tailscale-policy-render.ps1 | Set-Clipboard
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'LabCommon.psm1') -Force

$labEnv = Read-LabEnv
$policyPath = Join-Path (Get-LabRepoRoot) 'configs\tailscale\policy.hujson'

foreach ($k in @('INFRA_ADMIN_LOGIN', 'SOAR_WEBHOOK_PORT')) {
    if (-not $labEnv.ContainsKey($k) -or -not $labEnv[$k]) { throw "Thiếu $k trong .env." }
}
$login = $labEnv['INFRA_ADMIN_LOGIN']
if ($login -notmatch '^[^@\s"]+@[^@\s"]+$') { throw "INFRA_ADMIN_LOGIN không giống email/login Tailscale: '$login'" }
$port = 0
if (-not [int]::TryParse($labEnv['SOAR_WEBHOOK_PORT'], [ref]$port) -or $port -lt 1024 -or $port -gt 65535) {
    throw "SOAR_WEBHOOK_PORT phải là số 1024–65535: '$($labEnv['SOAR_WEBHOOK_PORT'])'"
}
# Các cổng này nằm trong danh sách deny/accept khác của khối tests → trùng sẽ làm tests mâu thuẫn
if (@(22, 443, 514, 1514, 1515, 9200, 55000) -contains $port) { throw "SOAR_WEBHOOK_PORT=$port trùng cổng đã dùng trong tests." }

$text = [IO.File]::ReadAllText($policyPath, [Text.Encoding]::UTF8)
$text = $text.Replace('${INFRA_ADMIN_LOGIN}', $login).Replace('${SOAR_WEBHOOK_PORT}', [string]$port)
if ($text -match '\$\{[A-Z_]+\}') { throw "Còn placeholder chưa thay: $($Matches[0])" }
Write-Output $text
