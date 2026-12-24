<#
.SYNOPSIS
  Locally builds signed Split-ABI Android Release APKs, uploads assets to
  GitHub Releases CDN, and registers per-ABI rows in Supabase `app_releases`.
#>
param(
  [Parameter(Mandatory = $true)][string]$VersionName,
  [Parameter(Mandatory = $true)][int]$VersionCode,
  [string]$ReleaseNotes = "New update available.",
  [switch]$OptionalUpdate
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Set-Location $RepoRoot
$IsMandatory = -not $OptionalUpdate.IsPresent

Write-Host "1/4 Building signed Split-ABI Release APKs v$VersionName+$VersionCode..." -ForegroundColor Cyan
flutter build apk --release --split-per-abi -t lib/main_mobile.dart --build-name=$VersionName --build-number=$VersionCode
if ($LASTEXITCODE -ne 0) { throw "APK build failed." }

$Abis = @("arm64-v8a", "armeabi-v7a", "x86_64")
$ApkDir = Join-Path $RepoRoot "build\app\outputs\flutter-apk"
$DistDir = Join-Path $RepoRoot "build\release_dist_v$VersionCode"
New-Item -ItemType Directory -Force -Path $DistDir | Out-Null

$ReleaseAssets = @()
$Records = @()
$Tag = "v$VersionName"

foreach ($abi in $Abis) {
  $src = Join-Path $ApkDir "app-$abi-release.apk"
  if (-not (Test-Path $src)) { throw "Missing split APK: $src" }
  $assetName = "sks-management-$Tag-$abi.apk"
  $dst = Join-Path $DistDir $assetName
  Copy-Item -Force $src $dst
  $sha = (Get-FileHash -Path $dst -Algorithm SHA256).Hash.ToLower()
  $size = (Get-Item $dst).Length
  $url = "https://github.com/mdtamim1/SKS-MANAGEMENT/releases/download/$Tag/$assetName"
  $ReleaseAssets += $dst
  $Records += @{
    platform        = "android"
    abi             = $abi
    version_code    = $VersionCode
    version_name    = $VersionName
    apk_url         = $url
    sha256          = $sha
    file_size_bytes = $size
    release_notes   = $ReleaseNotes
    is_mandatory    = $IsMandatory
    is_active       = $true
  }
}

Write-Host "2/4 Built 3 split APKs cleanly." -ForegroundColor Green

if (Get-Command gh -ErrorAction SilentlyContinue) {
  Write-Host "3/4 Uploading APKs to GitHub Release $Tag..." -ForegroundColor Cyan
  gh release create $Tag @ReleaseAssets --title "SKS MANAGEMENT $Tag" --notes $ReleaseNotes
  if ($LASTEXITCODE -ne 0) {
    gh release upload $Tag @ReleaseAssets --clobber
    if ($LASTEXITCODE -ne 0) { throw "GitHub Release upload failed." }
  }
} else {
  Write-Host "3/4 GitHub CLI ('gh') not found — upload files in $DistDir to GitHub Release $Tag" -ForegroundColor Yellow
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
  Write-Host "4/4 SUPABASE_SERVICE_ROLE_KEY not found. Register split APKs via Supabase app_releases." -ForegroundColor Yellow
} else {
  foreach ($rec in $Records) {
    $headers = @{
      'User-Agent' = 'SKS-PS-Updater/1.0'
      apikey       = $ServiceKey
      Prefer       = "resolution=merge-duplicates"
    }
    if (-not $ServiceKey.StartsWith("sb_secret_")) {
      $headers.Authorization = "Bearer $ServiceKey"
    }
    Invoke-RestMethod -Uri "https://pbltpitciznkiyzlxxll.supabase.co/rest/v1/app_releases?on_conflict=platform,abi,version_code" `
      -Method Post `
      -Headers $headers `
      -ContentType "application/json" `
      -Body ($rec | ConvertTo-Json) | Out-Null
  }
  Write-Host "4/4 Registered $Tag ($($Records.Count) ABIs, mandatory=$IsMandatory) in Supabase app_releases!" -ForegroundColor Green
}
