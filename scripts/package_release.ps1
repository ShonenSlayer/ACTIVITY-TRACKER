param(
  [ValidateSet('all', 'windows', 'web')]
  [string]$Target = 'all',
  [switch]$SkipBuild,
  [string]$Version = '1.0.0+1',
  [string]$FlutterExe = $(if (Test-Path 'C:\development\flutter\bin\flutter.bat') { 'C:\development\flutter\bin\flutter.bat' } else { 'flutter' })
)

$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $RepoRoot

$DistDir = Join-Path $RepoRoot 'dist'
New-Item -ItemType Directory -Path $DistDir -Force | Out-Null

function Invoke-StageWindows {
  if (-not $SkipBuild) {
    & $FlutterExe --suppress-analytics build windows --release --no-pub
    if ($LASTEXITCODE -ne 0) { throw "Windows release build failed ($LASTEXITCODE)" }
  }

  $ReleaseDir = Join-Path $RepoRoot 'build\windows\x64\runner\Release'
  if (-not (Test-Path (Join-Path $ReleaseDir 'activity_learning_tracker.exe'))) {
    throw "Missing build output at $ReleaseDir"
  }

  $StageDir = Join-Path $DistDir 'windows-x64-stage'
  if (Test-Path $StageDir) { Remove-Item -Recurse -Force $StageDir }
  New-Item -ItemType Directory -Path $StageDir -Force | Out-Null

  Copy-Item -Path (Join-Path $ReleaseDir '*') -Destination $StageDir -Recurse -Force
  foreach ($doc in @('LICENSE', 'THIRD_PARTY_NOTICES.md', 'RELEASE_NOTES.md')) {
    $src = Join-Path $RepoRoot $doc
    if (Test-Path $src) { Copy-Item $src -Destination $StageDir -Force }
  }
  $userGuide = Join-Path $RepoRoot 'docs\user\USER_GUIDE.md'
  if (Test-Path $userGuide) { Copy-Item $userGuide -Destination $StageDir -Force }

  $ZipPath = Join-Path $DistDir "activity_learning_tracker-v$Version-windows-x64-portable.zip"
  if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }
  Compress-Archive -Path (Join-Path $StageDir '*') -DestinationPath $ZipPath -CompressionLevel Optimal
  Remove-Item -Recurse -Force $StageDir
  return $ZipPath
}

function Invoke-StageWeb {
  if (-not $SkipBuild) {
    & $FlutterExe --suppress-analytics build web --release --no-pub
    if ($LASTEXITCODE -ne 0) { throw "Web release build failed ($LASTEXITCODE)" }
  }

  $WebDir = Join-Path $RepoRoot 'build\web'
  if (-not (Test-Path (Join-Path $WebDir 'index.html'))) {
    throw "Missing build output at $WebDir"
  }

  $StageDir = Join-Path $DistDir 'web-pwa-stage'
  if (Test-Path $StageDir) { Remove-Item -Recurse -Force $StageDir }
  New-Item -ItemType Directory -Path $StageDir -Force | Out-Null

  Copy-Item -Path (Join-Path $WebDir '*') -Destination $StageDir -Recurse -Force
  foreach ($doc in @('LICENSE', 'THIRD_PARTY_NOTICES.md', 'RELEASE_NOTES.md')) {
    $src = Join-Path $RepoRoot $doc
    if (Test-Path $src) { Copy-Item $src -Destination $StageDir -Force }
  }

  $ZipPath = Join-Path $DistDir "activity_learning_tracker-v$Version-web-pwa.zip"
  if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }
  Compress-Archive -Path (Join-Path $StageDir '*') -DestinationPath $ZipPath -CompressionLevel Optimal
  Remove-Item -Recurse -Force $StageDir
  return $ZipPath
}

$Created = @()
if ($Target -eq 'all' -or $Target -eq 'windows') {
  $Created += Invoke-StageWindows
}
if ($Target -eq 'all' -or $Target -eq 'web') {
  $Created += Invoke-StageWeb
}

$HashLines = @()
Get-ChildItem -Path $DistDir -File -Filter '*.zip' | Sort-Object Name | ForEach-Object {
  $h = (Get-FileHash -Path $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
  $HashLines += "$h  $($_.Name)"
}
$SumFile = Join-Path $DistDir 'SHA256SUMS.txt'
Set-Content -Path $SumFile -Value $HashLines -Encoding UTF8

Write-Output "Packaged artifacts in ${DistDir}:"
$HashLines | ForEach-Object { Write-Output $_ }
