$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot

$dartPackages = @('packages\sim_core', 'packages\cli_framework', 'packages\vendor_cisco')
foreach ($rel in $dartPackages) {
  $dir = Join-Path $RepoRoot $rel
  if (Test-Path (Join-Path $dir 'pubspec.yaml')) {
    Write-Host "==> Checking $rel" -ForegroundColor Cyan
    Push-Location $dir
    try {
      dart analyze
      if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
      dart test
      if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } finally {
      Pop-Location
    }
  }
}

$appDir = Join-Path $RepoRoot 'apps\android_packet_tracer'
if (Test-Path (Join-Path $appDir 'pubspec.yaml')) {
  Write-Host "==> Checking apps\android_packet_tracer" -ForegroundColor Cyan
  Push-Location $appDir
  try {
    flutter analyze
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    flutter test
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  } finally {
    Pop-Location
  }
}

Write-Host "==> ALL CHECKS PASSED" -ForegroundColor Green
exit 0
