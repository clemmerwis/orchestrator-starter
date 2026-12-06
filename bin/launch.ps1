<#
.SYNOPSIS
  Everything /orch needs at launch that a script can do, in one call (ORCHESTRATOR.md section 2). No AI.
  Modes:
    (none)          /orch          full launch: rotate long logs (this form only), size check, dates (overdue
                                   + next 7 days), inbox count, every active goal's NOW lines, the open sessions.
    -Goal <words>   /orch <goal>   resolve ONE goal by its number (1 = G001), its code name, its name, its
                                   folder slug or an area's name ("markets"); print the files to open; then
                                   only what must not be walked past: files over budget, dates overdue or
                                   due today (+ the next one), inbox count. No match: says so and runs the
                                   full launch. Several: lists them.
                                   AREAS: an area is goals/<id>/<kind>/<name>/NOTES.md. "<goal> <area>"
                                   ("shop markets", "1 markets") resolves the goal by its first words and
                                   the area by the rest; the area's NOTES.md joins the files to open. A goal
                                   resolved without an area prints THE BOARD: one line per area (NOW date,
                                   asks waiting, sessions open, Stands).
    -Asks           with -Goal: also list every ask waiting on the user in the goal, area by area.
    -List           /orch gl       the goal list only: number and code name (the shorthands), name, NOW age,
                                   short Stands.
    -Resolve        (after a brief, or when a session moves) with -Goal: resolve and print the files to open,
                                   no launch chores.
    -Sessions       the session map alone: which orchestrator sessions are open, and where.
  FIRST RUN: when goal-index.md is missing (a fresh clone) the instance files are made from templates\ and
  the script says so; nothing is ever overwritten.
  THE SESSION MAP: live-sessions\<session>.json, one small file per open orchestrator session. The capture
  hook (bin\capture-reminder.ps1) stamps each turn; THIS script writes the scope whenever it resolves one for
  the session it runs in (Claude Code names the session in the environment: CLAUDE_CODE_SESSION_ID).
  Scope = 'all' (plain /orch), '<goal>' or '<goal>/<kind>/<name>'. "Open" = had a turn in the last 24 hours
  (Claude Code does not report a closed session); quiet over 2 hours = idle.
  LOG ROTATION runs only in the plain launch: it rewrites whole logs, and a goal or area launch may happen
  while other sessions append to them.
#>
param(
  [string]$Root = (Split-Path $PSScriptRoot -Parent),
  [string]$Goal = '',
  [switch]$List,
  [switch]$Resolve,
  [switch]$Asks,
  [switch]$Sessions
)
$ErrorActionPreference = 'Continue'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$today = (Get-Date).Date
$goalsDir = Join-Path $Root 'goals'

# One object per goal-index.md row: Id, Num and Code (the shorthands), Name, Status, Active, Dir.
# Columns: | ID | Goal | Status | Code | What it is |. Code '' = not asked yet, '-' = the user passed.
function Get-Goals {
  $index = Join-Path $Root 'goal-index.md'
  if (-not (Test-Path -LiteralPath $index)) { return }
  foreach ($l in [System.IO.File]::ReadAllLines($index, $utf8)) {
    if ($l -notmatch '^\|\s*(G\d+)\s*\|\s*([^|]+?)\s*\|\s*([^|]+?)\s*\|\s*([^|]*?)\s*\|') { continue }
    $id = $Matches[1]; $name = $Matches[2]; $status = $Matches[3]; $code = $Matches[4]
    $dir = Get-ChildItem -LiteralPath $goalsDir -Directory -Filter "$id-*" -ErrorAction SilentlyContinue | Select-Object -First 1
    [pscustomobject]@{ Id = $id; Num = [int]$id.Substring(1); Code = $code; Name = $name; Status = $status
                       Active = ($status -match '^\**active'); Dir = $dir }
  }
}

# The NOW block of a goal's PLAN.md: Stands, Waiting, Age (with staleness flags).
function Get-Now($g) {
  $r = [pscustomobject]@{ Stands = 'NO NOW BLOCK in PLAN.md - write one before trusting anything about this goal'; Waiting = ''; Age = '' }
  if (-not $g.Dir) { return $r }
  $plan = Join-Path $g.Dir.FullName 'PLAN.md'
  if (-not (Test-Path -LiteralPath $plan)) { return $r }
  $in = $false; $nowDate = $null
  foreach ($pl in [System.IO.File]::ReadAllLines($plan, $utf8)) {
    if ($pl -match '^## NOW\b') {
      $in = $true
      if ($pl -match '(\d{4}-\d{2}-\d{2})') { $nowDate = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd', $null) }
      continue
    }
    if ($in -and $pl -match '^## ') { break }
    if ($in -and $pl -match '^\s*-\s*\*\*Stands:\*\*\s*(.+)$') { $r.Stands = $Matches[1]; continue }
    if ($in -and $pl -match '^\s*-\s*\*\*Waiting on you:\*\*\s*(.+)$') { $r.Waiting = $Matches[1]; continue }
  }
  if ($nowDate) {
    $days = ($today - $nowDate).Days
    $r.Age = "NOW $($nowDate.ToString('yyyy-MM-dd'))"
    if ($days -gt 7) { $r.Age += " - $days DAYS OLD, verify before trusting" }
    # the goal's own files written after the NOW block was dated = the block may not have been updated.
    # Areas are left out: each has a NOW block of its own, and sessions write them all day.
    $newest = @('LOG.md', 'KNOWLEDGE.md') | ForEach-Object { Join-Path $g.Dir.FullName $_ } |
      Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Get-Item -LiteralPath $_ } |
      Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($newest -and $newest.LastWriteTime.Date -gt $nowDate) { $r.Age += " - files changed $($newest.LastWriteTime.ToString('MM-dd')) AFTER it, verify" }
  }
  $r
}

# ---- the session map: live-sessions\<session>.json. See the header.
$liveDir = Join-Path $Root 'live-sessions'
$mySession = [string]$env:CLAUDE_CODE_SESSION_ID
if ($mySession -notmatch '^[A-Za-z0-9-]{8,64}$') { $mySession = '' }

function Get-GoalLabel($g) { if ($g.Code -and $g.Code -ne '-') { $g.Code } else { $g.Id } }

# One object per open session: Id, Scope, Label, Mins (since its last turn), Idle. Files older than a day are dropped.
function Get-Sessions {
  if (-not (Test-Path -LiteralPath $liveDir)) { return }
  $now = Get-Date
  foreach ($f in @(Get-ChildItem -LiteralPath $liveDir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
    $o = $null
    try { $o = [System.IO.File]::ReadAllText($f.FullName, $utf8) | ConvertFrom-Json } catch { }
    $last = $f.LastWriteTime
    if ($o -and $o.last) { try { $last = [datetime]::ParseExact([string]$o.last, 's', $null) } catch { } }
    $mins = [int][Math]::Floor(($now - $last).TotalMinutes)
    if ($mins -lt 0) { $mins = 0 }
    if ($mins -gt 1440) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue; continue }
    $scope = ''; $label = '(not placed yet)'
    if ($o -and $o.scope) { $scope = [string]$o.scope; $label = $scope }
    if ($o -and $o.label) { $label = [string]$o.label }
    [pscustomobject]@{ Id = $f.BaseName; Scope = $scope; Label = $label; Mins = $mins; Idle = ($mins -gt 120) }
  }
}

function Show-Age([int]$m) {
  if ($m -lt 1) { 'now' } elseif ($m -lt 60) { "$m min" } else { '{0} h {1:00} min' -f [int][Math]::Floor($m / 60), ($m % 60) }
}

# The map: one line per scope, with how many sessions are in it and how long ago each had a turn.
function Show-Sessions([switch]$Always) {
  $all = @(Get-Sessions)
  if (-not $all.Count) { if ($Always) { 'no open orchestrator sessions on record' }; return }
  '--- open sessions (a turn in the last 24 h; * = this one; idle = quiet over 2 h; nothing here blocks anything)'
  foreach ($grp in @($all | Group-Object Label | Sort-Object Name)) {
    $ages = @($grp.Group | Sort-Object Mins | ForEach-Object {
      $t = Show-Age $_.Mins
      if ($_.Idle) { $t = "idle $t" }
      if ($mySession -and $_.Id -eq $mySession) { $t += '*' }
      $t
    })
    '  {0,-26} x{1} | last turn: {2}' -f $grp.Name, $grp.Count, ($ages -join ', ')
  }
}

# Record where THIS session is. Keeps the turn counts the hook writes; a new scope starts its own count.
function Set-Scope([string]$scope, [string]$label) {
  if (-not $mySession) { return }
  try {
    if (-not (Test-Path -LiteralPath $liveDir)) { [void](New-Item -ItemType Directory -Path $liveDir -Force) }
    $f = Join-Path $liveDir "$mySession.json"
    $now = Get-Date -Format s
    $o = $null
    if (Test-Path -LiteralPath $f) { try { $o = [System.IO.File]::ReadAllText($f, $utf8) | ConvertFrom-Json } catch { } }
    $rec = [ordered]@{ session = $mySession; scope = $scope; label = $label; opened = $now; last = $now; turns = 0; scopeTurns = 0; scopeSince = $now }
    if ($o) {
      if ($o.opened) { $rec.opened = [string]$o.opened }
      if ($o.last) { $rec.last = [string]$o.last }
      if ($o.turns) { $rec.turns = [int]$o.turns }
      if ([string]$o.scope -eq $scope -or -not $o.scope) {   # same place, or placed for the first time: the count goes on
        if ($o.scopeTurns) { $rec.scopeTurns = [int]$o.scopeTurns }
        if ($o.scopeSince) { $rec.scopeSince = [string]$o.scopeSince }
      }
    }
    [System.IO.File]::WriteAllText($f, ($rec | ConvertTo-Json -Compress), $utf8)
  } catch { }
}

# ---- areas: goals/<id>/<kind>/<name>/NOTES.md. One object per area: Kind, Name, Path ("kind/name"), Dir, Notes.
$notKinds = @('archive', 'plan', 'research')
function Get-Areas($g) {
  if (-not $g.Dir) { return }
  Get-ChildItem -LiteralPath $g.Dir.FullName -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notin $notKinds } | Sort-Object Name | ForEach-Object {
      $kind = $_
      Get-ChildItem -LiteralPath $kind.FullName -Directory -ErrorAction SilentlyContinue | Sort-Object Name |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'NOTES.md') } | ForEach-Object {
          [pscustomobject]@{ Kind = $kind.Name; Name = $_.Name; Path = "$($kind.Name)/$($_.Name)"; Dir = $_
                             Notes = (Join-Path $_.FullName 'NOTES.md') }
        }
    }
}

# The top of an area's NOTES.md: its NOW block (date, Stands) and its "## Waiting on you" list, one ask per
# top-level "- " line ("- nothing" = none).
function Get-AreaNow($a) {
  $r = [pscustomobject]@{ Stands = '(no NOW block at the top of its NOTES.md yet)'; Date = '----------'; Asks = @() }
  $mode = ''; $asks = New-Object System.Collections.Generic.List[string]
  foreach ($l in [System.IO.File]::ReadAllLines($a.Notes, $utf8)) {
    if ($l -match '^## NOW\b') { $mode = 'now'; if ($l -match '(\d{4}-\d{2}-\d{2})') { $r.Date = $Matches[1] }; continue }
    if ($l -match '^## Waiting on you\b') { $mode = 'asks'; continue }
    if ($l -match '^## ') { $mode = ''; continue }
    if ($mode -eq 'now' -and $l -match '^-\s*\*\*Stands:\*\*\s*(.+)$') { $r.Stands = $Matches[1]; continue }
    if ($mode -eq 'asks' -and $l -match '^-\s+(.+)$' -and $Matches[1] -notmatch '^(nothing|none)\b') { $asks.Add($Matches[1]) }
  }
  $r.Asks = $asks.ToArray()
  $r
}

# The board: one line per area.
function Show-Board($g) {
  $areas = @(Get-Areas $g)
  if (-not $areas.Count) { return }
  '--- areas (the board: NOW date | asks waiting on you | sessions open in it now | stands). One area: /orch <goal> <area>'
  $gl = Get-GoalLabel $g
  $live = @(Get-Sessions | Where-Object { -not $_.Idle })
  foreach ($a in $areas) {
    $n = Get-AreaNow $a
    $s = $n.Stands -replace '\*\*', ''
    if ($s.Length -gt 170) { $s = $s.Substring(0, 167) + '...' }
    $open = @($live | Where-Object { $_.Scope -eq "$gl/$($a.Path)" }).Count
    '  {0,-26} {1} | {2,2} waiting | {3} open | {4}' -f $a.Path, $n.Date, $n.Asks.Count, $open, $s
  }
}

# Every ask in the goal: the goal's own line, then each area's list.
function Show-Asks($g) {
  '--- waiting on you, whole goal'
  $n = Get-Now $g
  if ($n.Waiting -and $n.Waiting -notmatch '^nothing') { "  [goal] $($n.Waiting)" }
  foreach ($a in @(Get-Areas $g)) {
    foreach ($ask in (Get-AreaNow $a).Asks) { "  [$($a.Path)] $ask" }
  }
}

# Areas of ONE goal that fit a query: the area's name or "kind/name" contains it, or it names a kind
# ("outreach", "clients", "product") and that kind's areas are returned.
function Resolve-Area($g, [string]$q) {
  $ql = $q.Trim().ToLower()
  if (-not $ql) { return }
  $areas = @(Get-Areas $g)
  $hit = @($areas | Where-Object { $_.Name.ToLower() -eq $ql -or $_.Path.ToLower() -eq $ql })
  if ($hit.Count) { return $hit }
  $hit = @($areas | Where-Object { $_.Name.ToLower().Contains($ql) -or $_.Path.ToLower().Contains($ql) })
  if ($hit.Count) { return $hit }
  $words = @($ql -split '\W+' | Where-Object { $_.Length -ge 3 })
  if ($words.Count) {
    $hit = @($areas | Where-Object { $p = $_.Path.ToLower(); -not @($words | Where-Object { -not $p.Contains($_) }).Count })
    if ($hit.Count) { return $hit }
  }
  @($areas | Where-Object { $k = $_.Kind.ToLower(); $k -eq $ql -or $k.TrimEnd('s') -eq $ql.TrimEnd('s') })
}

function Get-InboxCount {
  $inbox = Join-Path $Root 'INBOX.md'
  if (Test-Path -LiteralPath $inbox) { @(Get-Content -LiteralPath $inbox -Encoding UTF8 | Where-Object { $_ -match '^- \[' }).Count } else { 0 }
}

function Show-Code($g) { if ($g.Code -and $g.Code -ne '-') { $g.Code } else { '' } }

function Show-List {
  $all = @(Get-Goals)
  'ACTIVE  (number or code name is the shorthand: /orch 1, /orch shop, /orch shop markets)'
  foreach ($g in @($all | Where-Object { $_.Active })) {
    $n = Get-Now $g
    $s = $n.Stands -replace '\*\*', ''
    if ($s.Length -gt 110) { $s = $s.Substring(0, 107) + '...' }
    '{0,4}  {1,-9} {2} | {3}' -f $g.Num, (Show-Code $g), $g.Name, $n.Age
    "                $s"
  }
  'PARKED'
  foreach ($g in @($all | Where-Object { -not $_.Active })) { '{0,4}  {1,-9} {2}' -f $g.Num, (Show-Code $g), $g.Name }
}

# Hits for a query: by number, by name or folder slug (whole phrase, or every word of 3+ letters),
# or by an area's folder name (goals/<id>/<kind>/<name>/NOTES.md). Several hits with exactly
# one active goal among them = that one.
function Resolve-Goal([string]$q) {
  $all = @(Get-Goals)
  $q = $q.Trim()
  if ($q -match '^[Gg]?0*(\d+)$') {
    $num = [int]$Matches[1]
    return @($all | Where-Object { $_.Num -eq $num } | ForEach-Object { [pscustomobject]@{ Goal = $_; Sub = $null } })
  }
  $byCode = @($all | Where-Object { $_.Code -and $_.Code -ne '-' -and $_.Code -ieq $q })
  if ($byCode.Count) { return @([pscustomobject]@{ Goal = $byCode[0]; Sub = $null }) }
  $ql = $q.ToLower()
  $words = @($ql -split '\W+' | Where-Object { $_.Length -ge 3 })
  $hits = @()
  foreach ($g in $all) {
    $slug = ''
    if ($g.Dir) { $slug = $g.Dir.Name.Substring($g.Id.Length).TrimStart('-').Replace('-', ' ') }
    $hay = ($g.Name + ' ' + $slug).ToLower()
    $missing = @($words | Where-Object { -not $hay.Contains($_) })
    if ($hay.Contains($ql) -or ($words.Count -and -not $missing.Count)) { $hits += [pscustomobject]@{ Goal = $g; Sub = $null }; continue }
    if ($g.Dir) {
      # an area's own name, alone ("markets"): the goal it belongs to, with that area
      $sub = @(Get-Areas $g | Where-Object { $_.Name.ToLower().Contains($ql) }) | Select-Object -First 1
      if ($sub) { $hits += [pscustomobject]@{ Goal = $g; Sub = $sub } }
    }
  }
  if ($hits.Count -gt 1) {
    $act = @($hits | Where-Object { $_.Goal.Active })
    if ($act.Count -eq 1) { $hits = $act }
  }
  $hits
}

function Invoke-Full([bool]$Rotate = $true) {
  if ($Rotate) {
    '--- logs'
    $r = @(& (Join-Path $PSScriptRoot 'rotate-logs.ps1') -Root $Root)
    if ($r.Count) { $r } else { 'no rotation needed' }
  }

  '--- sizes'
  & (Join-Path $PSScriptRoot 'check-sizes.ps1')

  '--- dates'
  & (Join-Path $PSScriptRoot 'due.ps1')

  '--- inbox'
  $c = Get-InboxCount
  if ($c) { "$c note(s) waiting in INBOX.md" } else { 'empty' }

  '--- goals'
  $all = @(Get-Goals)
  if (-not $all.Count) { 'no goals in goal-index.md - ask what the user wants to track and make the first goal (ORCHESTRATOR.md section 8)' }
  $quiet = New-Object System.Collections.Generic.List[string]
  foreach ($g in $all) {
    if (-not $g.Active) { $quiet.Add("$($g.Name) ($($g.Status))"); continue }
    $n = Get-Now $g
    $stands = $n.Stands
    if ($stands.Length -gt 260) { $stands = $stands.Substring(0, 257) + '...' }
    $tag = $g.Id; if (Show-Code $g) { $tag += ', ' + $g.Code }
    "$($g.Name) ($tag) | $($n.Age)"
    "    $stands"
    $w = $n.Waiting
    if ($w -and $w -notmatch '^nothing') {
      if ($w.Length -gt 320) { $w = $w.Substring(0, 317) + '...' }
      "    waiting on you: $w"
    }
    # areas: how many, and where asks wait; the board itself comes with /orch <goal>
    $areas = @(Get-Areas $g)
    if ($areas.Count) {
      $tot = 0; $parts = @()
      foreach ($ar in $areas) { $c = (Get-AreaNow $ar).Asks.Count; $tot += $c; if ($c) { $parts += "$($ar.Path) $c" } }
      $line = "    areas: $($areas.Count); asks waiting in them: $tot"
      if ($parts.Count) { $line += ' (' + ($parts -join ', ') + ')' }
      $line
    }
  }
  if ($quiet.Count) { 'not active, do not raise: ' + ($quiet -join ' ; ') }

  Show-Sessions
}

# ---- first run: no goal-index.md yet = a fresh clone. Make the instance files from templates\ (never overwrites).
function Initialize-Instance {
  $made = @()
  foreach ($f in @('goal-index.md', 'DATES.md', 'INBOX.md', 'BACKBURNER.md', 'context.md')) {
    $dst = Join-Path $Root $f; $src = Join-Path (Join-Path $Root 'templates') $f
    if (-not (Test-Path -LiteralPath $dst) -and (Test-Path -LiteralPath $src)) { Copy-Item -LiteralPath $src -Destination $dst; $made += $f }
  }
  if (-not (Test-Path -LiteralPath $goalsDir)) { [void](New-Item -ItemType Directory -Path $goalsDir -Force); $made += 'goals\' }
  $made
}

# ---- main
if (-not (Test-Path -LiteralPath (Join-Path $Root 'goal-index.md'))) {
  $made = @(Initialize-Instance)
  '--- first run'
  "FIRST RUN: made from templates\: $($made -join ', ')"
  'Before anything else do the first-run steps (ORCHESTRATOR.md section 8): ask what to call the user and what they want to track first, fill in context.md, make the first goal.'
}
$noChores = [bool]$Resolve
if ($Sessions) { Show-Sessions -Always; exit 0 }
if ($List -or ($noChores -and -not $Goal.Trim())) { Show-List; exit 0 }
if (-not $Goal.Trim()) { Set-Scope 'all' 'all'; Invoke-Full $true; exit 0 }

$hits = @(Resolve-Goal $Goal)
$areaNote = ''
if ($hits.Count -eq 0) {
  # "<goal> <area>": the first words name the goal, the rest the area
  $w = @($Goal.Trim() -split '\s+')
  for ($i = $w.Count - 1; $i -ge 1 -and $hits.Count -eq 0; $i--) {
    $gh = @(Resolve-Goal ($w[0..($i - 1)] -join ' ') | Where-Object { -not $_.Sub })
    if ($gh.Count -ne 1) { continue }
    $aq = ($w[$i..($w.Count - 1)] -join ' ')
    $ah = @(Resolve-Area $gh[0].Goal $aq)
    if ($ah.Count -eq 1) { $hits = @([pscustomobject]@{ Goal = $gh[0].Goal; Sub = $ah[0] }) }
    elseif ($ah.Count -gt 1) { $hits = @($gh[0]); $areaNote = "SEVERAL AREAS fit '$aq' - ask which: " + (($ah | ForEach-Object { $_.Path }) -join ', ') }
    else { $hits = @($gh[0]); $areaNote = "NO AREA fits '$aq' - the board follows: ask which one the user means; a new area is made only on the user's yes" }
  }
}
'--- goal'
if ($hits.Count -eq 0) {
  if ($noChores) { "NO MATCH for '$Goal' - ask which goal:"; Show-List; exit 0 }
  "NO MATCH for '$Goal' - full launch follows (logs are not rotated); treat the words as the first thing the user said"
  Set-Scope 'all' 'all'
  Invoke-Full $false
  exit 0
}
if ($hits.Count -gt 1) {
  "AMBIGUOUS '$Goal' - ask which:"
  foreach ($h in $hits) { '{0,4}  {1} ({2})' -f $h.Goal.Num, $h.Goal.Name, $h.Goal.Status }
  exit 0
}

$h = $hits[0]; $g = $h.Goal; $n = Get-Now $g
"MATCH $($g.Id) $($g.Name) ($($g.Status)) | $($n.Age)"
if (Show-Code $g) { "code name: $($g.Code)" }
elseif (-not $g.Code) { "code name: none yet - when work starts, offer one ONCE (optional); a pass -> write '-' in goal-index.md" }
$a = $h.Sub
# the session map: this session is now in this goal, or in this area of it (a look at the asks moves nothing)
if (-not $Asks) {
  $gl = Get-GoalLabel $g
  if ($a) { Set-Scope "$gl/$($a.Path)" "$gl/$($a.Name)" }
  else { Set-Scope $gl $gl }
}
if ($a) {
  $an = Get-AreaNow $a
  "AREA $($a.Path) | NOW $($an.Date) | $($an.Asks.Count) waiting on you"
}
if ($areaNote) { $areaNote }
if ($g.Dir) {
  $files = @('PLAN.md', 'KNOWLEDGE.md', 'GOAL.md', 'BACKBURNER.md')
  $open = @($files | ForEach-Object { Join-Path $g.Dir.FullName $_ } | Where-Object { Test-Path -LiteralPath $_ })
  if ($a) { $open += $a.Notes }
  'open:'
  $open | ForEach-Object { "  $_" }
  if (-not $a) { Show-Board $g }
  if ($Asks) { Show-Asks $g }
} else { 'NO FOLDER for this goal under goals\' }

if (-not $noChores) {
  # no log rotation here: only the plain launch rotates
  $s = @(& (Join-Path $PSScriptRoot 'check-sizes.ps1'))
  if (-not ($s.Count -eq 1 -and $s[0] -eq 'sizes ok')) { '--- sizes'; $s }
  '--- dates (overdue or due today, then the next one)'
  & (Join-Path $PSScriptRoot 'due.ps1') -Days 0
  $c = Get-InboxCount
  if ($c) { "--- inbox: $c note(s); filed at the next plain /orch" }
}
Show-Sessions
