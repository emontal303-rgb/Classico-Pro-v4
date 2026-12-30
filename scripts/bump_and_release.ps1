param(
    [string]$Bump = "patch",
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot

$Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

# 1. Read current version from pubspec.yaml
$PubspecPath = Join-Path $ProjectRoot "pubspec.yaml"
$Pubspec = Get-Content $PubspecPath -Raw
if ($Pubspec -notmatch '(?m)^version:\s*([0-9]+)\.([0-9]+)\.([0-9]+)\+([0-9]+)') {
    throw "Could not parse version: X.Y.Z+B from pubspec.yaml"
}
$Maj = [int]$Matches[1]
$Min = [int]$Matches[2]
$Pat = [int]$Matches[3]
$Build = [int]$Matches[4]
$OldVer = "$Maj.$Min.$Pat"
$NewBuild = $Build + 1

switch -Regex ($Bump.Trim().ToLower()) {
    '^major$' { $Maj++; $Min = 0; $Pat = 0 }
    '^minor$' { $Min++; $Pat = 0 }
    '^patch$' { $Pat++ }
    '^[0-9]+\.[0-9]+\.[0-9]+$' {
        $parts = $Bump.Trim().Split('.')
        $Maj = [int]$parts[0]; $Min = [int]$parts[1]; $Pat = [int]$parts[2]
    }
    default { throw "Invalid bump argument '$Bump'. Use: patch | minor | major | X.Y.Z" }
}
$NewVer = "$Maj.$Min.$Pat"
$Tag = "v$NewVer"

Write-Host "==> Classico Pro Auto-Release: $OldVer+$Build -> $NewVer+$NewBuild ($Tag)" -ForegroundColor Cyan

# Ensure tag does not already exist
$ExistingTag = git tag --list $Tag
if (-not [string]::IsNullOrWhiteSpace($ExistingTag)) {
    throw "Git tag $Tag already exists! Pass a higher version."
}

if ($DryRun) {
    Write-Host "==> DRY RUN: Would update pubspec.yaml, app_config.dart, classico_pro.iss, commit, tag $Tag, and push." -ForegroundColor Yellow
    exit 0
}

# 2. Update pubspec.yaml
$NewPubspec = [regex]::Replace(
    $Pubspec,
    '(?m)^version:\s*[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+',
    "version: $NewVer+$NewBuild",
    1
)
[System.IO.File]::WriteAllText($PubspecPath, $NewPubspec, $Utf8NoBom)

# 3. Update lib/core/config/app_config.dart
$AppCfgPath = Join-Path $ProjectRoot "lib\core\config\app_config.dart"
$AppCfg = Get-Content $AppCfgPath -Raw
$NewAppCfg = [regex]::Replace(
    $AppCfg,
    "(defaultValue:\s*')([0-9]+\.[0-9]+\.[0-9]+)(')",
    "`${1}$NewVer`${3}",
    1
)
[System.IO.File]::WriteAllText($AppCfgPath, $NewAppCfg, $Utf8NoBom)

# 4. Update scripts/classico_pro.iss
$IssPath = Join-Path $ProjectRoot "scripts\classico_pro.iss"
$Iss = Get-Content $IssPath -Raw
$NewIss = [regex]::Replace(
    $Iss,
    '(#define\s+MyAppVersion\s+")([0-9]+\.[0-9]+\.[0-9]+)(")',
    "`${1}$NewVer`${3}",
    1
)
[System.IO.File]::WriteAllText($IssPath, $NewIss, $Utf8NoBom)

Write-Host "==> Version updated in pubspec.yaml, app_config.dart, classico_pro.iss" -ForegroundColor Green

# 5. Stage safely & guard against secret leaks
git add -A
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$Staged = git diff --cached --name-only
$Leak = $Staged | Where-Object {
    $_ -match '(^\.env$|/\.env$|keygen_portal|migration_exports|github-token|key\.properties|\.jks$|\.keystore$)'
}
if ($Leak) {
    git reset
    throw "ABORTED: Refusing to commit sensitive file(s): $($Leak -join ', ')"
}

# 6. Commit, tag, and push (triggers GitHub Actions release.yml!)
git commit -m "chore(release): $Tag"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

git tag -a $Tag -m "Classico Pro $Tag"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

git push origin main $Tag
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> SUCCESS! Pushed $Tag to GitHub. Release build started automatically!" -ForegroundColor Green
