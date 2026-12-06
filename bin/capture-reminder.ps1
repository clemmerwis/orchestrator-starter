# UserPromptSubmit hook, registered in this repo's .claude\settings.json (so it runs in sessions started in
# this folder), or in the user's ~\.claude\settings.json to make /orch work from any folder (README.md).
#
# Prints the end-of-turn capture reminder, but ONLY in a session where the orchestrator was launched
# (/orch). In every other session it prints nothing.
#
# How it knows: Claude Code hands every hook a JSON object on stdin (session_id, transcript_path,
# prompt, ...). The session counts as an orchestrator session when the prompt being submitted is
# /orch, or its transcript shows /orch was run or bin\launch.ps1 was called. The answer "yes" is
# remembered in a marker file, and for "not yet" the scanned length is remembered, so each prompt
# only reads what was added to the transcript since the last one.
#
# The reminder opens with where the session map has the session (see below).
#
# Stdout becomes turn context and is billed on every orchestrator turn: KEEP THE TEXT SHORT. The
# full rule is ORCHESTRATOR.md section 5. This script must never fail a prompt: any error = silence.
$ErrorActionPreference = 'SilentlyContinue'
$reminder = "[capture-check | ORCHESTRATOR.md sections 3 and 5] Before this turn ends, write what was decided, learned, planned or parked ONCE, to its one home - and think first: already written = change that line; history (what happened, who said it, the old value) = one LOG line, nothing else; PLAN / KNOWLEDGE / BACKBURNER / an area's NOTES / context.md take only what next week's session needs in order to act, as the current answer. Working in an AREA: its NOTES.md holds its NOW block and its Waiting on you list (one ask per line); asks of no area go in the goal's NOW block. NOW blocks: REWRITE, never append; done things leave. Dates: DATES.md. Every session files its own work, and others write these files too: change LINES with an edit, never write a whole shared file back; a failed edit = re-read first. Most turns need one LOG line or nothing. Never leave a contradiction standing."

try {
  $in = [Console]::In.ReadToEnd() | ConvertFrom-Json
  if (-not $in) { exit 0 }
  $sid = [string]$in.session_id
  if ($sid -notmatch '^[A-Za-z0-9-]{8,64}$') { exit 0 }

  $dir = Join-Path $env:TEMP 'orch-capture-hook'
  if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
  $yes = Join-Path $dir "$sid.yes"
  $on  = Test-Path -LiteralPath $yes

  $p = [string]$in.prompt
  if (-not $on -and $p -match '^\s*/orch\b') { $on = $true }

  if (-not $on) {
    $t = [string]$in.transcript_path
    if ($t -and (Test-Path -LiteralPath $t)) {
      $posFile = Join-Path $dir "$sid.pos"
      $pos = 0L
      if (Test-Path -LiteralPath $posFile) { [void][long]::TryParse(([string](Get-Content -LiteralPath $posFile -Raw)).Trim(), [ref]$pos) }
      $fs = New-Object System.IO.FileStream($t, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
      try {
        $len = $fs.Length
        if ($pos -gt $len) { $pos = 0L }
        $start = [Math]::Max(0L, $pos - 300L)                      # small overlap: a marker may straddle two reads
        if (($len - $start) -gt 200MB) { $start = $len - 200MB }   # never load more than this
        [void]$fs.Seek($start, [System.IO.SeekOrigin]::Begin)
        $buf = New-Object byte[] ([int]($len - $start))
        $n = 0
        while ($n -lt $buf.Length) { $r = $fs.Read($buf, $n, $buf.Length - $n); if ($r -le 0) { break }; $n += $r }
        $text = [System.Text.Encoding]::UTF8.GetString($buf, 0, $n)
      } finally { $fs.Dispose() }
      if ($text -match '<command-name>/orch</command-name>|bin[\\/]+launch\.ps1') { $on = $true }
      else { Set-Content -LiteralPath $posFile -Value $len -Encoding ascii }
    }
  }

  if ($on) {
    if (-not (Test-Path -LiteralPath $yes)) {
      Set-Content -LiteralPath $yes -Value (Get-Date -Format s) -Encoding ascii
      # housekeeping, once per orchestrator session: forget markers older than 30 days
      Get-ChildItem -LiteralPath $dir -File | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item -Force
    }
    # The session map. One small file per orchestrator session, <root>\live-sessions\<session>.json; this hook
    # stamps the turn (last, turns, turns in the current scope) and bin\launch.ps1 writes the scope whenever it
    # resolves one for the session (it reads the session's id from CLAUDE_CODE_SESSION_ID). A session not placed
    # yet has an empty scope. No model tokens. The reminder OPENS with where the map has the session
    # ("[in: shop/markets ...]"), and every 10th turn spent at a goal's level (or with no goal picked) one
    # sentence asks whether the work has settled.
    $tag = ''; $extra = ''; $rec = $null; $lf = ''
    try {
      $live = Join-Path (Split-Path $PSScriptRoot -Parent) 'live-sessions'
      if (-not (Test-Path -LiteralPath $live)) { [void](New-Item -ItemType Directory -Path $live -Force) }
      $lf = Join-Path $live "$sid.json"
      $nowS = Get-Date -Format s
      $o = $null
      if (Test-Path -LiteralPath $lf) { try { $o = [System.IO.File]::ReadAllText($lf) | ConvertFrom-Json } catch { } }
      $rec = [ordered]@{ session = $sid; scope = ''; label = ''; opened = $nowS; last = $nowS; turns = 1; scopeTurns = 1; scopeSince = $nowS }
      if ($o) {
        if ($o.scope) { $rec.scope = [string]$o.scope }
        if ($o.label) { $rec.label = [string]$o.label }
        if ($o.opened) { $rec.opened = [string]$o.opened }
        if ($o.scopeSince) { $rec.scopeSince = [string]$o.scopeSince }
        $rec.turns = [int]$o.turns + 1
        $rec.scopeTurns = [int]$o.scopeTurns + 1
      }
      $where = $rec.label
      if (-not $where) { $where = $rec.scope }
      $where = ([string]$where) -replace '[^\w/ .()-]', ''
      if ($where) {
        $tag = "[in: $where | work moved? launch.ps1 -Resolve -Goal `"<goal> <area>`"] "
        if ($rec.scope -notmatch '/' -and $rec.scopeTurns -ge 10 -and ($rec.scopeTurns % 10) -eq 0) {
          $kinds = 'area'
          if ($rec.scope -eq 'all') { $kinds = 'goal or area'}
          $extra = " [place check: $($rec.scopeTurns) turns at '$where'. If the work has settled on one $kinds, move there now (launch.ps1 -Resolve -Goal `"<goal> <area>`"; say 'moving into X' in one line). A part that keeps coming up and has no area: propose one, make it only on the user's yes. If the work spans areas, stay.]"
        }
      } elseif ($rec.turns -le 1) { $tag = '[in: not placed yet] ' }
      else { $tag = "[in: not placed yet | place this session: launch.ps1 -Resolve -Goal `"<goal> <area>`"] " }
    } catch { }
    Write-Output ($tag + $reminder + $extra)
    if ($rec -and $lf) { try { [System.IO.File]::WriteAllText($lf, ($rec | ConvertTo-Json -Compress), (New-Object System.Text.UTF8Encoding($false))) } catch { } }
    # A snapshot of the instance files at every orchestrator turn, in the background and at most
    # one a minute across all sessions (bin\snapshot.ps1 -Auto; nothing when nothing changed). It is what lets
    # several sessions write the same files: whatever was there before is one git command away.
    try {
      $stamp = Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'live-sessions') 'last-snapshot'
      $due = (-not (Test-Path -LiteralPath $stamp)) -or ((Get-Item -LiteralPath $stamp).LastWriteTime -lt (Get-Date).AddSeconds(-60))
      if ($due) {
        Set-Content -LiteralPath $stamp -Value (Get-Date -Format s) -Encoding ascii
        $snap = Join-Path $PSScriptRoot 'snapshot.ps1'
        Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $snap + '"'), '-Auto') | Out-Null
      }
    } catch { }
  }
} catch { }
exit 0
