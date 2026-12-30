param(
    [string]$Version = "",
    [string]$MinSupportedVersion = "",
    [string]$RepoSlug = $env:GITHUB_REPOSITORY,
    [string]$IsccPath = "",
    [switch]$SkipTests,
    [switch]$SkipWindows,
    [switch]$SkipAndroid
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot

if ([string]::IsNullOrWhiteSpace($Version)) {
    $Pubspec = Get-Content (Join-Path $ProjectRoot "pubspec.yaml") -Raw
    if ($Pubspec -match '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)') {
        $Version = $Matches[1]
    } else {
        throw "Could not parse version from pubspec.yaml"
    }
}

Write-Host "==> Classico Pro v4 Release Build ($Version)" -ForegroundColor Cyan

# Optional non-secret build defines via process env (never echo values).
$DartDefines = @("--dart-define=APP_VERSION=$Version")
if ($env:SUPABASE_URL) { $DartDefines += "--dart-define=SUPABASE_URL=$env:SUPABASE_URL" }
if ($env:SUPABASE_ANON_KEY) { $DartDefines += "--dart-define=SUPABASE_ANON_KEY=$env:SUPABASE_ANON_KEY" }
if ($env:UPDATE_MANIFEST_URL) {
    $DartDefines += "--dart-define=UPDATE_MANIFEST_URL=$env:UPDATE_MANIFEST_URL"
} elseif (-not [string]::IsNullOrWhiteSpace($RepoSlug)) {
    $DartDefines += "--dart-define=UPDATE_MANIFEST_URL=https://github.com/$RepoSlug/releases/latest/download/latest.json"
}

Write-Host "==> Running line-limit check & static analysis..."
dart run tool/check_line_limits.dart
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

flutter analyze
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if (-not $SkipTests) {
    Write-Host "==> Running test suite..."
    flutter test --timeout 60s
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

$DistDir = Join-Path $ProjectRoot "dist"
New-Item -ItemType Directory -Force -Path $DistDir | Out-Null

$Manifest = [ordered]@{
    version               = $Version
    min_supported_version = if ([string]::IsNullOrWhiteSpace($MinSupportedVersion)) { $null } else { $MinSupportedVersion }
    published_at          = (Get-Date).ToUniversalTime().ToString("o")
    notes                 = "Classico Pro v$Version"
    windows               = $null
    android               = [ordered]@{}
}

$ReleaseBaseUrl = "https://github.com/$RepoSlug/releases/download/v$Version"

if (-not $SkipWindows) {
    Write-Host "==> Building Windows release (obfuscated)..."
    New-Item -ItemType Directory -Force -Path (Join-Path $ProjectRoot "debug-info\windows") | Out-Null
    flutter build windows --release --obfuscate --split-debug-info=debug-info/windows @DartDefines
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    $Iscc = $IsccPath
    if ([string]::IsNullOrWhiteSpace($Iscc)) {
        $Iscc = (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
    }
    if ([string]::IsNullOrWhiteSpace($Iscc)) {
        $Candidate = Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"
        if (Test-Path $Candidate) { $Iscc = $Candidate }
    }
    if (-not $Iscc) {
        throw "Inno Setup 6 (ISCC.exe) not found."
    }

    Write-Host "==> Compiling Inno Setup installer..."
    & $Iscc "/DMyAppVersion=$Version" (Join-Path $ProjectRoot "scripts\classico_pro.iss")
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    $SetupExe = Join-Path $ProjectRoot "Output\Classico-Pro-Setup-$Version.exe"
    if (Test-Path $SetupExe) {
        $DestExe = Join-Path $DistDir "Classico-Pro-Setup-$Version.exe"
        Copy-Item $SetupExe $DestExe -Force
        $Hash = (Get-FileHash $DestExe -Algorithm SHA256).Hash.ToLower()
        $Size = (Get-Item $DestExe).Length
        $Manifest.windows = [ordered]@{
            file_name  = "Classico-Pro-Setup-$Version.exe"
            url        = "$ReleaseBaseUrl/Classico-Pro-Setup-$Version.exe"
            sha256     = $Hash
            size_bytes = $Size
        }
    }
}

if (-not $SkipAndroid) {
    Write-Host "==> Building Android APKs (--split-per-abi, obfuscated)..."
    New-Item -ItemType Directory -Force -Path (Join-Path $ProjectRoot "debug-info\android") | Out-Null
    flutter build apk --release --split-per-abi --obfuscate --split-debug-info=debug-info/android @DartDefines
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    $AbiMap = @{
        "arm64-v8a"   = "app-arm64-v8a-release.apk"
        "armeabi-v7a" = "app-armeabi-v7a-release.apk"
        "x86_64"      = "app-x86_64-release.apk"
    }
    foreach ($Abi in $AbiMap.Keys) {
        $SrcApk = Join-Path $ProjectRoot "build\app\outputs\flutter-apk\$($AbiMap[$Abi])"
        if (Test-Path $SrcApk) {
            $OutName = "Classico-Pro-$Version-$Abi.apk"
            $DestApk = Join-Path $DistDir $OutName
            Copy-Item $SrcApk $DestApk -Force
            $Hash = (Get-FileHash $DestApk -Algorithm SHA256).Hash.ToLower()
            $Size = (Get-Item $DestApk).Length
            $Manifest.android[$Abi] = [ordered]@{
                file_name  = $OutName
                url        = "$ReleaseBaseUrl/$OutName"
                sha256     = $Hash
                size_bytes = $Size
            }
        }
    }
}

$ManifestPath = Join-Path $DistDir "latest.json"
$ManifestJson = $Manifest | ConvertTo-Json -Depth 6
# Write UTF-8 WITHOUT BOM so Dart/JS JSON parsers never throw FormatException on Windows PowerShell 5.1!
[System.IO.File]::WriteAllText($ManifestPath, $ManifestJson, [System.Text.UTF8Encoding]::new($false))
Write-Host "==> Done! Artifacts & latest.json written to $DistDir" -ForegroundColor Green
