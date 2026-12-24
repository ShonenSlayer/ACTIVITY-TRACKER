param()

$ErrorActionPreference = 'Stop'
$raw = [Console]::In.ReadToEnd()
if ([string]::IsNullOrWhiteSpace($raw)) {
  Write-Output '{"decision":"allow"}'
  exit 0
}

try {
  $payload = $raw | ConvertFrom-Json
  $targetPath = [string]($payload.toolCall.args.Path)
} catch {
  Write-Output '{"decision":"allow"}'
  exit 0
}

$normalized = $targetPath.Replace('\', '/')
if ($normalized -match '(^|/)dist/(phase\d+_archive(/|$)|SHA256SUMS\.txt$|WEB_SHA256SUMS\.txt$|[^/]+\.zip$)') {
  $out = @{
    decision = 'deny'
    reason   = 'Protected release archive or distribution artifact under dist/ cannot be overwritten.'
  } | ConvertTo-Json -Compress
  Write-Output $out
  exit 0
}

Write-Output '{"decision":"allow"}'
