# tigr_assets_daomai tests.
#   powershell -ExecutionPolicy Bypass -File tests\run_tests.ps1 [-Daomai PATH] [-DaoMaiUI PATH]
#
# The daomaiui kit is a read-only dependency; pass its parent directory with
# -DaoMaiUI (default E:\github\tigr_daomaiui).
param(
    [string]$Daomai = $(if ($env:DAOMAI) { $env:DAOMAI } else { 'daomai' }),
    [string]$DaoMaiUI = "E:\github\tigr_daomaiui"
)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$sibling = Join-Path (Split-Path -Parent $root) 'tigr_daomaiui'
if (-not $PSBoundParameters.ContainsKey('DaoMaiUI') -and (Test-Path $sibling)) { $DaoMaiUI = $sibling }
$out = Join-Path ([IO.Path]::GetTempPath()) "tigr_assets_daomai-tests"
New-Item -ItemType Directory -Force $out | Out-Null
$exe = Join-Path $out "test_assets.exe"
& $Daomai build (Join-Path $here "test_assets.tg") -o $exe --path $root --path $DaoMaiUI --strict
if ($LASTEXITCODE -ne 0) { Write-Host "RESULT: FAIL (build)"; exit 1 }
Push-Location $out
try { & $exe } finally { Pop-Location }
if ($LASTEXITCODE -ne 0) { Write-Host "RESULT: FAIL (run)"; exit 1 }
Write-Host "contact sheet: $(Join-Path $out 'assets_contact_sheet.ppm')"
Write-Host "RESULT: PASS"
