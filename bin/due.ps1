# Dated commitments, run by bin\launch.ps1 at every /orch launch (ORCHESTRATOR.md section 6). Read-only, no AI.
# Reads <root>\DATES.md lines of the form "- YYYY-MM-DD | area | what" and prints what is overdue
# and what falls in the next N days (default 7; 0 = due today only, used by `launch.ps1 -Goal`).
param([int]$Days = 7)
$root  = Split-Path -Parent $PSScriptRoot
$file  = Join-Path $root 'DATES.md'
if (-not (Test-Path $file)) { 'no DATES.md'; exit 0 }
$today = (Get-Date).Date
$rows  = foreach ($l in Get-Content $file -Encoding UTF8) {
  if ($l -match '^\s*-\s*(\d{4}-\d{2}-\d{2})\s*\|\s*([^|]+?)\s*\|\s*(.+)$') {
    [pscustomobject]@{ Date = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd', $null); Area = $Matches[2]; What = $Matches[3] }
  }
}
$late = @($rows | Where-Object { $_.Date -lt $today } | Sort-Object Date)
$soon = @($rows | Where-Object { $_.Date -ge $today -and $_.Date -le $today.AddDays($Days) } | Sort-Object Date)
if ($late.Count) { 'OVERDUE'; $late | ForEach-Object { "  {0:yyyy-MM-dd} ({1} d late) | {2} | {3}" -f $_.Date, ($today - $_.Date).Days, $_.Area, $_.What } }
if ($soon.Count) { if ($Days -eq 0) { 'DUE TODAY' } else { "NEXT $Days DAYS" }; $soon | ForEach-Object { "  {0:ddd yyyy-MM-dd} | {1} | {2}" -f $_.Date, $_.Area, $_.What } }
if (-not $late.Count -and -not $soon.Count) { if ($Days -eq 0) { 'nothing overdue or due today' } else { "nothing due in the next $Days days" } }
$next = $rows | Where-Object { $_.Date -gt $today.AddDays($Days) } | Sort-Object Date | Select-Object -First 1
if ($next) { "then: {0:yyyy-MM-dd} | {1} | {2}" -f $next.Date, $next.Area, $next.What }
