param()

$ErrorActionPreference = 'Stop'
$raw = [Console]::In.ReadToEnd()
if ([string]::IsNullOrWhiteSpace($raw)) {
  Write-Output '{"decision":"allow"}'
  exit 0
}

try {
  $payload = $raw | ConvertFrom-Json
  $cmd = [string]($payload.toolCall.args.CommandLine)
} catch {
  Write-Output '{"decision":"allow"}'
  exit 0
}

if ([string]::IsNullOrWhiteSpace($cmd)) {
  Write-Output '{"decision":"allow"}'
  exit 0
}

# Match git commands even when preceded by global flags (-C <dir>, -c k=v, --no-pager, etc.)
$gitPrefix = '(?i)\bgit(?:\s+(?:-C\s+(?:"[^"]+"|\S+)|-c\s+(?:"[^"]+"|\S+)|--git-dir(?:=|\s+)(?:"[^"]+"|\S+)|--work-tree(?:=|\s+)(?:"[^"]+"|\S+)|--no-pager|-p|--paginate|--bare))*\s+'

$destructiveGitPatterns = @(
  "${gitPrefix}push\b[^\r\n;|&]*(--force\b|-f\b|--force-with-lease\b|--delete\b|\s\+[^\s]+)",
  "${gitPrefix}reset\s+--hard\b",
  "${gitPrefix}clean\b[^\r\n;|&]*-[^\r\n;|&]*f",
  "${gitPrefix}tag\s+(-d|--delete|-f|--force)\b",
  "${gitPrefix}branch\s+-D\b",
  "${gitPrefix}(filter-branch|rebase)\b",
  "${gitPrefix}checkout\s+--\b",
  "${gitPrefix}restore\s+(--worktree\b|--source\b)"
)

foreach ($pattern in $destructiveGitPatterns) {
  if ($cmd -match $pattern) {
    $out = @{
      decision = 'deny'
      reason   = 'Blocked destructive Git operation by .agents/hooks.json safety gate.'
    } | ConvertTo-Json -Compress
    Write-Output $out
    exit 0
  }
}

$archiveWritePattern = '(?i)(Remove-Item|rm\s|del\s|erase\s|Out-File|Set-Content|Add-Content|Move-Item|Rename-Item|Copy-Item|Expand-Archive|Compress-Archive|>)\s*[^\r\n]*dist[\\/](phase\d+_archive|SHA256SUMS\.txt|WEB_SHA256SUMS\.txt|[^\\/\r\n]+\.zip)'
if ($cmd -match $archiveWritePattern) {
  $out = @{
    decision = 'deny'
    reason   = 'Blocked command modifying protected release archives, ZIP artifacts, or checksums in dist/.'
  } | ConvertTo-Json -Compress
  Write-Output $out
  exit 0
}

$authorizedMutationPatterns = @(
  "${gitPrefix}commit\b",
  "${gitPrefix}push\b",
  "${gitPrefix}tag\s+(?!-v\b|-l\b|--list\b)",
  '(?i)\bgh(\.cmd)?\s+pr\s+(merge|close)\b',
  '(?i)\bgh(\.cmd)?\s+release\s+(create|delete|upload)\b'
)

foreach ($pattern in $authorizedMutationPatterns) {
  if ($cmd -match $pattern) {
    $out = @{
      decision = 'force_ask'
      reason   = 'Git commit/push/tag or GitHub PR/Release mutation requires explicit user authorization.'
    } | ConvertTo-Json -Compress
    Write-Output $out
    exit 0
  }
}

Write-Output '{"decision":"allow"}'
