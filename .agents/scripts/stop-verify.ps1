param()

$ErrorActionPreference = 'Stop'
$raw = [Console]::In.ReadToEnd()
if ([string]::IsNullOrWhiteSpace($raw)) {
  Write-Output '{"decision":"allow"}'
  exit 0
}

try {
  $payload = $raw | ConvertFrom-Json
} catch {
  Write-Output '{"decision":"allow"}'
  exit 0
}

$safeConv = ([string]$payload.conversationId -replace '[^a-zA-Z0-9_-]', '_')
if ([string]::IsNullOrWhiteSpace($safeConv)) { $safeConv = 'default' }
$statePath = Join-Path ([IO.Path]::GetTempPath()) "alt-hook-state-$safeConv.json"

# Prevent infinite continuation loops per hooks.md contract, and clear temp state on non-normal exits.
if ($payload.continuationActive -eq $true) {
  Write-Output '{"decision":"allow"}'
  exit 0
}
if ([string]$payload.terminationReason -ne 'NO_TOOL_CALL') {
  if (Test-Path $statePath) {
    Remove-Item $statePath -Force -ErrorAction SilentlyContinue
  }
  Write-Output '{"decision":"allow"}'
  exit 0
}

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$dirtyDb = & git -C "$repoRoot" status --porcelain -- lib/infrastructure/database/app_database.dart 2>$null
$srcDb = Join-Path $repoRoot 'lib\infrastructure\database\app_database.dart'
$genDb = Join-Path $repoRoot 'lib\infrastructure\database\app_database.g.dart'
if (-not [string]::IsNullOrWhiteSpace($dirtyDb) -and (Test-Path $srcDb) -and (Test-Path $genDb)) {
  if ((Get-Item $srcDb).LastWriteTimeUtc -gt (Get-Item $genDb).LastWriteTimeUtc.AddSeconds(2)) {
    $out = @{
      decision = 'continue'
      reason   = 'app_database.dart has uncommitted edits newer than app_database.g.dart. Run dart run build_runner build --delete-conflicting-outputs and verify tests before stopping.'
    } | ConvertTo-Json -Compress
    Write-Output $out
    exit 0
  }
}

if (Test-Path $statePath) {
  try {
    $stateObj = Get-Content $statePath -Raw | ConvertFrom-Json
    Remove-Item $statePath -Force -ErrorAction SilentlyContinue
    if ($stateObj.files) {
      $list = @($stateObj.files.PSObject.Properties | ForEach-Object { [string]$_.Value })
      if ($list.Count -gt 0) {
        $joined = ($list -join '; ')
        $out = @{
          decision = 'continue'
          reason   = "Pending code verification reminders detected by post-edit check: $joined. Run dart format and flutter analyze --fatal-infos --fatal-warnings lib test."
        } | ConvertTo-Json -Compress
        Write-Output $out
        exit 0
      }
    }
  } catch {}
}

Write-Output '{"decision":"allow"}'
