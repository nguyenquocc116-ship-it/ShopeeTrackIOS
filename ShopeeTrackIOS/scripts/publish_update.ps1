param(
  [string]$Notes = "Cap nhat tinh nang & sua loi moi nhat"
)

$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

Write-Host "[1/3] Tang version & dong bo Info.plist / AppVersion.swift / project.pbxproj..."
python "$Root\scripts\bump_version.py" --notes $Notes
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "[2/3] Chay bo kiem thu tu dong..."
node "$Root\server\test_suite.mjs"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if (Get-Command git -ErrorAction SilentlyContinue) {
  if (Test-Path "$Root\.git") {
    Write-Host "[3/3] Day len GitHub de Actions tu build & phat hanh IPA moi..."
    git add -A
    git commit -m $Notes
    git push
  } else {
    Write-Host "[3/3] Chua khoi tao git repo trong $Root. Hay git init & push de GitHub Actions tu build .ipa."
  }
} else {
  Write-Host "[3/3] May chua cai git CLI. Da cap nhat version.json & ma nguon local thanh cong."
}
