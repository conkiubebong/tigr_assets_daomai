# tigr-assets-daomai tests.
#   powershell -ExecutionPolicy Bypass -File tests\run_tests.ps1 [-Daomai PATH] [-DaoMaiUI PATH]
#
# The daomaiui kit is a read-only dependency; pass its parent directory with
# -DaoMaiUI (default E:\github\tigr-DaoMaiUI).
param(
    [string]$Daomai = "e:\github\Tigr\work\release\v0.2.4\payload\daomai.exe",
    [string]$DaoMaiUI = "E:\github\tigr-DaoMaiUI"
)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here
$out = Join-Path ([IO.Path]::GetTempPath()) "tigr-assets-daomai-tests"
New-Item -ItemType Directory -Force $out | Out-Null
$exe = Join-Path $out "test_assets.exe"
& $Daomai build (Join-Path $here "test_assets.tg") -o $exe --path $root --path $DaoMaiUI --strict
if ($LASTEXITCODE -ne 0) { Write-Host "RESULT: FAIL (build)"; exit 1 }
Push-Location $out
try { & $exe } finally { Pop-Location }
if ($LASTEXITCODE -ne 0) { Write-Host "RESULT: FAIL (run)"; exit 1 }
Write-Host "contact sheet: $(Join-Path $out 'assets_contact_sheet.ppm')"
Write-Host "RESULT: PASS"
