<#
.SYNOPSIS
  Fail-closed Windows x64 Authenticode signing & Inno Setup packaging helper.

.DESCRIPTION
  Does NOT generate fake or self-signed certificates and fails closed when
  signing credentials are missing unless -AllowUnsigned is passed explicitly.
  Never logs certificates, private keys, or secrets.
#>
[CmdletBinding()]
param(
  [string]$AppVersion = '1.0.0',
  [string]$ReleaseDir = '',
  [string]$OutputDir = '',
  [switch]$BuildInstaller,
  [switch]$AllowUnsigned,
  [string]$CertSha1 = $env:ALT_CODESIGN_CERT_SHA1,
  [string]$TimestampUrl = 'https://timestamp.digicert.com'
)

$ErrorActionPreference = 'Stop'
if ($AppVersion -notmatch '^\d+\.\d+\.\d+$') {
  throw "Fail-closed: -AppVersion must match Major.Minor.Patch (e.g. 1.0.0); got '$AppVersion'."
}
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ([string]::IsNullOrWhiteSpace($ReleaseDir)) {
  $ReleaseDir = Join-Path $RepoRoot 'build\windows\x64\runner\Release'
}
if ([string]::IsNullOrWhiteSpace($OutputDir)) {
  $OutputDir = Join-Path $RepoRoot 'dist'
}

$MainExe = Join-Path $ReleaseDir 'activity_learning_tracker.exe'
if (-not (Test-Path $MainExe)) {
  throw "Windows release binary not found at: $MainExe"
}

$SigningEnabled = -not [string]::IsNullOrWhiteSpace($CertSha1)
if (-not $SigningEnabled -and -not $AllowUnsigned) {
  throw 'Fail-closed: No Authenticode certificate thumbprint supplied (ALT_CODESIGN_CERT_SHA1 / -CertSha1). Re-run with -AllowUnsigned strictly for explicitly labeled unsigned builds.'
}

if ($SigningEnabled) {
  if ($CertSha1 -notmatch '^[0-9a-fA-F]{40}$') {
    throw 'Fail-closed: -CertSha1 must be a valid 40-hex SHA-1 certificate thumbprint.'
  }
}

function Find-SignTool {
  $cmd = Get-Command signtool -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  $kitRoot = 'C:\Program Files (x86)\Windows Kits\10\bin'
  if (Test-Path $kitRoot) {
    $found = Get-ChildItem -Path $kitRoot -Recurse -Filter 'signtool.exe' -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -match '\\x64\\signtool\.exe$' } |
      Sort-Object FullName -Descending |
      Select-Object -First 1
    if ($found) { return $found.FullName }
  }
  return $null
}

function Find-Iscc {
  $cmd = Get-Command iscc -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  foreach ($candidate in @(
    'C:\Program Files (x86)\Inno Setup 6\ISCC.exe',
    'C:\Program Files\Inno Setup 6\ISCC.exe',
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
  )) {
    if (Test-Path $candidate) { return $candidate }
  }
  return $null
}

function Invoke-SignAndVerify {
  param(
    [string]$SignToolExe,
    [string]$FilePath
  )
  & $SignToolExe sign /fd SHA256 /tr $TimestampUrl /td SHA256 /sha1 $CertSha1 $FilePath | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "Authenticode signing failed for $FilePath ($LASTEXITCODE)"
  }
  & $SignToolExe verify /pa /v $FilePath | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "Authenticode verification failed for $FilePath ($LASTEXITCODE)"
  }
}

function Get-Sha256Hex {
  param([string]$FilePath)
  if ([string]::IsNullOrWhiteSpace($FilePath) -or -not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
    throw "Fail-closed: File not found for SHA-256 hashing: $FilePath"
  }
  $sha = $null
  $stream = $null
  try {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $stream = [System.IO.File]::OpenRead($FilePath)
    $bytes = $sha.ComputeHash($stream)
    return ([System.BitConverter]::ToString($bytes) -replace '-', '').ToLowerInvariant()
  } finally {
    if ($null -ne $stream) { $stream.Dispose() }
    if ($null -ne $sha) { $sha.Dispose() }
  }
}

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
$SignToolExe = $null
if ($SigningEnabled) {
  $SignToolExe = Find-SignTool
  if (-not $SignToolExe) {
    throw 'Fail-closed: signtool.exe not found under Windows Kits 10.'
  }
  # Bottom-up PE signing: DLLs before main executable.
  $Dlls = Get-ChildItem -Path $ReleaseDir -Recurse -File -Filter '*.dll' | Sort-Object FullName
  foreach ($dll in $Dlls) {
    Invoke-SignAndVerify -SignToolExe $SignToolExe -FilePath $dll.FullName
  }
  Invoke-SignAndVerify -SignToolExe $SignToolExe -FilePath $MainExe
}

$InstallerPath = $null
if ($BuildInstaller) {
  $IsccExe = Find-Iscc
  if (-not $IsccExe) {
    throw 'Inno Setup compiler (ISCC.exe) is not installed. Install officially from https://jrsoftware.org/isdl.php (or `choco install innosetup` on CI).'
  }
  $IssFile = Join-Path $PSScriptRoot 'windows_installer.iss'
  $ArgsList = @("/DMyAppVersion=$AppVersion", "/O$OutputDir")
  if ($SigningEnabled) {
    $SignSpec = 'alt_signtool=$q' + $SignToolExe + '$q sign /fd SHA256 /tr ' + $TimestampUrl + ' /td SHA256 /sha1 ' + $CertSha1 + ' $f'
    $ArgsList += "/S$SignSpec"
    $ArgsList += '/DSignToolName=alt_signtool'
  }
  $ArgsList += $IssFile
  & $IsccExe @ArgsList
  if ($LASTEXITCODE -ne 0) {
    throw "ISCC compilation failed with exit code $LASTEXITCODE"
  }
  $ExpectedInstaller = Join-Path $OutputDir "activity_learning_tracker-v$AppVersion-windows-x64-setup.exe"
  if (-not (Test-Path $ExpectedInstaller)) {
    throw "Expected installer not found at $ExpectedInstaller"
  }
  if ($SigningEnabled) {
    Invoke-SignAndVerify -SignToolExe $SignToolExe -FilePath $ExpectedInstaller
  }
  $InstallerPath = $ExpectedInstaller
}

$StatusLine = if ($SigningEnabled) { 'SIGNING_STATUS=SIGNED' } else { 'SIGNING_STATUS=UNSIGNED (NotSigned - SmartScreen prompt expected)' }
$Attestation = @($StatusLine, "VERSION=$AppVersion")
if ($InstallerPath) {
  $Hash = Get-Sha256Hex -FilePath $InstallerPath
  $Attestation += "$Hash  $([System.IO.Path]::GetFileName($InstallerPath))"
}
$MainHash = Get-Sha256Hex -FilePath $MainExe
$Attestation += "$MainHash  activity_learning_tracker.exe"
Set-Content -Path (Join-Path $OutputDir 'WINDOWS_SIGNING_ATTESTATION.txt') -Value $Attestation -Encoding UTF8

Write-Output $StatusLine
if ($InstallerPath) {
  Write-Output "INSTALLER=$InstallerPath"
}
