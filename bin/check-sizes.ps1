# Size check, run by bin\launch.ps1 at every /orch launch (ORCHESTRATOR.md section 6).
# Prints one line per file that is over its budget and per NOW block that is too long, or "sizes ok". Read-only.
# Budgets live HERE and in ORCHESTRATOR.md section 6 - change both together.
# It only REPORTS. Trimming runs on the user's word, never in the launch turn.
$root = Split-Path -Parent $PSScriptRoot
$over = @()
$long = @()

function Test-Budget([string]$path, [int]$capKB) {
  if (Test-Path $path) {
    $kb = [math]::Round((Get-Item $path).Length / 1KB, 1)
    if ($kb -gt $capKB) {
      $rel = $path.Substring($root.Length + 1)
      $script:over += "OVER  $rel  $kb KB (cap $capKB KB)"
    }
  }
}

# The NOW block (ORCHESTRATOR.md section 1): the bullets straight under "## NOW" at the top of a PLAN.md.
# It says where the goal stands; when sessions append to it, it turns into a log. Flag it early.
function Test-Now([string]$plan, [int]$capKB) {
  if (-not (Test-Path $plan)) { return }
  $in = $false; $bytes = 0
  foreach ($l in [System.IO.File]::ReadAllLines($plan, [System.Text.Encoding]::UTF8)) {
    if ($l -match '^## NOW\b') { $in = $true; continue }
    if (-not $in) { continue }
    if ($l -match '^## ') { break }
    if ($l.Trim() -eq '') { if ($bytes -gt 0) { break } else { continue } }
    $bytes += [System.Text.Encoding]::UTF8.GetByteCount($l) + 2
  }
  $kb = [math]::Round($bytes / 1KB, 1)
  if ($kb -gt $capKB) {
    $rel = $plan.Substring($root.Length + 1)
    $script:long += "LONG  $rel  NOW block $kb KB (cap $capKB KB)"
  }
}

Test-Budget (Join-Path $root 'context.md')     5   # core, read at every launch
Test-Budget (Join-Path $root 'context-runbook.md') 15   # machine + services, read on demand
Test-Budget (Join-Path $root 'BACKBURNER.md') 10
Test-Budget (Join-Path $root 'goal-index.md')  8
Test-Budget (Join-Path $root 'DATES.md')       6
Test-Budget (Join-Path $root 'INBOX.md')       6

Get-ChildItem (Join-Path $root 'goals') -Directory -ErrorAction SilentlyContinue | ForEach-Object {
  Test-Budget (Join-Path $_.FullName 'KNOWLEDGE.md') 15
  Test-Budget (Join-Path $_.FullName 'PLAN.md')      15
  Test-Now    (Join-Path $_.FullName 'PLAN.md')       3
  Test-Budget (Join-Path $_.FullName 'BACKBURNER.md') 10
  Test-Budget (Join-Path $_.FullName 'LOG.md')       40   # backstop: rotate-logs.ps1 trims at 30
  # Areas of any kind (clients/, episodes/, products/ ...): goals/<id>/<kind>/<name>/NOTES.md (+ LOG.md)
  Get-ChildItem $_.FullName -Recurse -Depth 2 -Filter 'NOTES.md' -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notlike '*\archive\*' } | ForEach-Object {
      Test-Budget $_.FullName 8
      Test-Budget (Join-Path $_.DirectoryName 'LOG.md') 40
    }
}

if ($over.Count -eq 0 -and $long.Count -eq 0) { 'sizes ok' } else {
  $over
  if ($over.Count) { "-> $($over.Count) file(s) over budget: name them in ONE line of the status and carry on. Do NOT trim in the launch turn or in the middle of the user's work: trimming runs only on the user's word (ORCHESTRATOR.md section 6)." }
  $long
  if ($long.Count) { "-> NOW block too long: REWRITE it at the next fold, not in the launch turn (it says where things stand; done things leave it; detail goes to an open item with a pointer)." }
}
