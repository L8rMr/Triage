# Signs files with the PFX certificate from the WIN_CERT_PFX_BASE64 / WIN_CERT_PASSWORD secrets (CI fallback when
# Azure Trusted Signing isn't set up). Usage: ./Windows/sign.ps1 <file> [<file> ...]
param([Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)][string[]]$Files)
$ErrorActionPreference = 'Stop'
if (-not $env:WIN_CERT_PFX_BASE64) { Write-Host "::notice::No WIN_CERT_PFX_BASE64: not signing."; exit 0 }
$signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" -ErrorAction SilentlyContinue |
  Sort-Object FullName -Descending | Select-Object -First 1
if (-not $signtool) { Write-Host "::error::signtool.exe not found"; exit 1 }
$pfx = Join-Path $env:RUNNER_TEMP "triage-sign.pfx"
[IO.File]::WriteAllBytes($pfx, [Convert]::FromBase64String($env:WIN_CERT_PFX_BASE64))
try {
  foreach ($f in $Files) {
    & $signtool.FullName sign /f $pfx /p $env:WIN_CERT_PASSWORD /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /d Triage $f
    if ($LASTEXITCODE -ne 0) { Write-Host "::error::signtool couldn't sign $f"; exit 1 }
  }
} finally { Remove-Item $pfx -Force -ErrorAction SilentlyContinue }
