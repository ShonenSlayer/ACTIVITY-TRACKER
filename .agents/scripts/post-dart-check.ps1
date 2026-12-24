param()

$ErrorActionPreference = 'Stop'
$raw = [Console]::In.ReadToEnd()
if ([string]::IsNullOrWhiteSpace($raw)) {
  Write-Output '{}'
  exit 0
}

try {
  $payload = $raw | ConvertFrom-Json
  $targetPath = [string]($payload.toolCall.args.Path)
  $convId = [string]($payload.conversationId)
  $cwd = [string]($payload.cwd)
} catch {
  Write-Output '{}'
  exit 0
}

if ([string]::IsNullOrWhiteSpace($targetPath)) {
  Write-Output '{}'
  exit 0
}

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$resolvedPath = if ([IO.Path]::IsPathRooted($targetPath)) {
  $targetPath
} elseif (-not [string]::IsNullOrWhiteSpace($cwd)) {
  Join-Path $cwd $targetPath
} else {
  Join-Path $repoRoot $targetPath
}

$norm = $resolvedPath.Replace('\', '/')
if ($norm -notmatch '(^|/)(lib|test)/.+\.dart$' -or $norm -match '\.g\.dart$') {
  Write-Output '{}'
  exit 0
}

$safeConv = ($convId -replace '[^a-zA-Z0-9_-]', '_')
if ([string]::IsNullOrWhiteSpace($safeConv)) { $safeConv = 'default' }
$statePath = Join-Path ([IO.Path]::GetTempPath()) "alt-hook-state-$safeConv.json"

$fileWarnings = @{}
if (Test-Path $statePath) {
  try {
    $existing = Get-Content $statePath -Raw | ConvertFrom-Json
    if ($existing.files) {
      foreach ($prop in $existing.files.PSObject.Properties) {
        $fileWarnings[$prop.Name] = [string]$prop.Value
      }
    }
  } catch {}
}

$warning = $null
if (Test-Path $resolvedPath) {
  $null = & dart format --output=none --set-exit-if-changed "$resolvedPath" 2>&1
  if ($LASTEXITCODE -ne 0) {
    $warning = "Unformatted Dart file: $norm"
  }
}

if ($norm -match 'lib/infrastructure/database/app_database\.dart$') {
  $dirtyDb = & git -C "$repoRoot" status --porcelain -- lib/infrastructure/database/app_database.dart 2>$null
  $srcDb = Join-Path $repoRoot 'lib\infrastructure\database\app_database.dart'
  $genDb = Join-Path $repoRoot 'lib\infrastructure\database\app_database.g.dart'
  if (-not [string]::IsNullOrWhiteSpace($dirtyDb) -and (Test-Path $srcDb) -and (Test-Path $genDb)) {
    if ((Get-Item $srcDb).LastWriteTimeUtc -gt (Get-Item $genDb).LastWriteTimeUtc.AddSeconds(2)) {
      $dbNote = 'app_database.dart has uncommitted edits newer than app_database.g.dart — run build_runner.'
      $warning = if ($warning) { "$warning; $dbNote" } else { $dbNote }
    }
  }
}

if ($warning) {
  $fileWarnings[$norm] = $warning
} else {
  $null = $fileWarnings.Remove($norm)
}

if ($fileWarnings.Count -gt 0) {
  @{
    updatedAtUtc = (Get-Date).ToUniversalTime().ToString('o')
    files        = $fileWarnings
  } | ConvertTo-Json -Compress | Set-Content -Path $statePath -Encoding UTF8
} elseif (Test-Path $statePath) {
  Remove-Item $statePath -Force -ErrorAction SilentlyContinue
}

Write-Output '{}'
