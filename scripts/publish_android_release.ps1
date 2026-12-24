<#
.SYNOPSIS
  Builds a signed Android Release APK, computes SHA-256, and publishes an
  in-app update release to GitHub Releases CDN + Supabase `public.app_releases`.
#>
param(
  [Parameter(Mandatory = $true)][string]$VersionName,
  [Parameter(Mandatory = $true)][int]$VersionCode,
  [string]$ReleaseNotes = "New update available.",
  [switch]$Mandatory
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Set-Location $RepoRoot

Write-Host "1/4 Building signed Release APK v$VersionName+$VersionCode..." -ForegroundColor Cyan
flutter build apk --release -t lib/main_mobile.dart --build-name=$VersionName --build-number=$VersionCode
if ($LASTEXITCODE -ne 0) { throw "APK build failed." }

$ApkPath = Join-Path $RepoRoot "build\app\outputs\flutter-apk\app-release.apk"
$Sha256 = (Get-FileHash -Path $ApkPath -Algorithm SHA256).Hash.ToLower()
$SizeBytes = (Get-Item $ApkPath).Length
$Tag = "v$VersionName"
$ApkUrl = "https://github.com/mdtamim1/SKS-MANAGEMENT/releases/download/$Tag/app-release.apk"

Write-Host "2/4 Built APK: $SizeBytes bytes | SHA256: $Sha256" -ForegroundColor Green

if (Get-Command gh -ErrorAction SilentlyContinue) {
  Write-Host "3/4 Uploading APK to GitHub Release $Tag..." -ForegroundColor Cyan
  gh release create $Tag $ApkPath --title "SKS MANAGEMENT $Tag" --notes $ReleaseNotes
  if ($LASTEXITCODE -ne 0) {
    gh release upload $Tag $ApkPath --clobber
    if ($LASTEXITCODE -ne 0) { throw "GitHub Release upload failed." }
  }
} else {
  Write-Host "3/4 GitHub CLI ('gh') not found — upload $ApkPath manually to GitHub Release $Tag ($ApkUrl)" -ForegroundColor Yellow
}

$ServiceKey = $env:SUPABASE_SERVICE_ROLE_KEY
if ([string]::IsNullOrWhiteSpace($ServiceKey) -and (Get-Command supabase -ErrorAction SilentlyContinue)) {
  try {
    $rawKeys = cmd /c "supabase projects api-keys --remote=pbltpitciznkiyzlxxll --reveal --output json 2>NUL"
    if ($LASTEXITCODE -eq 0 -and $rawKeys) {
      $parsedKeys = ($rawKeys -join "`n") | ConvertFrom-Json
      $ServiceKey = ($parsedKeys | Where-Object { $_.name -eq 'service_role' -or $_.type -eq 'secret' } | Select-Object -First 1).api_key
    }
  } catch { }
}
if ([string]::IsNullOrWhiteSpace($ServiceKey)) {
  Write-Host "4/4 SUPABASE_SERVICE_ROLE_KEY not set in env. Run SQL via Supabase RPC ul_publish_app_release:" -ForegroundColor Yellow
  Write-Host "    VersionName: $VersionName | VersionCode: $VersionCode | URL: $ApkUrl | SHA256: $Sha256 | Size: $SizeBytes"
} else {
  $Body = @{
    platform        = "android"
    version_code    = $VersionCode
    version_name    = $VersionName
    apk_url         = $ApkUrl
    sha256          = $Sha256
    file_size_bytes = $SizeBytes
    release_notes   = $ReleaseNotes
    is_mandatory    = [bool]$Mandatory
    is_active       = $true
  } | ConvertTo-Json
  Invoke-RestMethod -Uri "https://pbltpitciznkiyzlxxll.supabase.co/rest/v1/app_releases?on_conflict=platform,version_code" `
    -Method Post `
    -Headers @{
      apikey        = $ServiceKey
      Authorization = "Bearer $ServiceKey"
      Prefer        = "resolution=merge-duplicates"
    } `
    -ContentType "application/json" `
    -Body $Body | Out-Null
  Write-Host "4/4 Registered $Tag in Supabase app_releases!" -ForegroundColor Green
}
