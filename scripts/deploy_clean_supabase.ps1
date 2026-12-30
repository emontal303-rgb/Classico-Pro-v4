param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectRef,
    [switch]$SkipFunctions,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot

$CleanRef = $ProjectRef.Trim().ToLower()
$ForbiddenRefs = @(
    "tzhxoutkaaeluewrazri", # CountMarble production Supabase (FORBIDDEN!)
    "qhlxmdbvvqelgbyzpugt"  # Legacy Classico v3 Supabase (read-only export only!)
)

if ($CleanRef -notmatch '^[a-z0-9]{12,32}$') {
    throw "Invalid Supabase project ref format: '$ProjectRef'."
}
foreach ($Forbidden in $ForbiddenRefs) {
    if ($CleanRef -eq $Forbidden) {
        throw "ISOLATION_GUARD_BLOCKED: Refusing to link/deploy to forbidden project ref '$Forbidden'!"
    }
}

$SupabaseExe = (Get-Command supabase -ErrorAction SilentlyContinue).Source
if ([string]::IsNullOrWhiteSpace($SupabaseExe)) {
    $Candidate = Join-Path $env:LOCALAPPDATA "Programs\supabase\supabase.exe"
    if (Test-Path $Candidate) { $SupabaseExe = $Candidate }
}
if (-not $SupabaseExe) {
    throw "Supabase CLI not found. Install Supabase CLI first."
}

$MigrationFiles = Get-ChildItem (Join-Path $ProjectRoot "supabase\migrations") -Filter "*.sql" | Sort-Object Name
Write-Host "==> Verified safe target ref: $CleanRef ($($MigrationFiles.Count) migrations)" -ForegroundColor Cyan

if ($DryRun) {
    Write-Host "==> DRY RUN - would execute:" -ForegroundColor Yellow
    Write-Host "    supabase link --project-ref $CleanRef"
    Write-Host "    supabase db push"
    if (-not $SkipFunctions) {
        Write-Host "    supabase functions deploy device-exchange-token --no-verify-jwt"
        Write-Host "    supabase functions deploy portal-replace-serial --no-verify-jwt"
        Write-Host "    supabase functions deploy portal-admin --no-verify-jwt"
    }
    exit 0
}

Write-Host "==> Linking clean Classico Pro Supabase project..."
& $SupabaseExe link --project-ref $CleanRef
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Pushing clean greenfield migrations (0001..0007)..."
& $SupabaseExe db push
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if (-not $SkipFunctions) {
    $Functions = @("device-exchange-token", "portal-replace-serial", "portal-admin")
    foreach ($Fn in $Functions) {
        Write-Host "==> Deploying Edge Function: $Fn..."
        & $SupabaseExe functions deploy $Fn --no-verify-jwt
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
}

Write-Host "==> Done! Remember to set Edge Function secrets via 'supabase secrets set' (never in Git!):" -ForegroundColor Green
Write-Host "    CLASSICO_ED25519_PUBLIC_KEY_HEX, DEVICE_JWT_SECRET, PORTAL_ADMIN_SECRET"
