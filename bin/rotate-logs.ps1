<#
.SYNOPSIS
  Keeps goal logs small without spending a model turn. Run by bin\launch.ps1 at every /orch launch.

.DESCRIPTION
  For every LOG.md under goals\ (goal logs and sub-thing logs; never anything under an archive or
  sessions folder): when the file is larger than -TriggerKB, the OLDEST dated entries are moved,
  verbatim and in order, into <that log's folder>\archive\LOG-YYYY-MM.md until the log is at most
  -TargetKB. Entries from the last -KeepDays days are never moved. Nothing is rewritten or summarised.

  An entry starts at a line beginning "- YYYY-MM-DD" or "## YYYY-MM-DD" (also ### / ####) and runs
  until the next such line, or until a "## " heading that carries no date (those blocks stay put).
  Everything before the first entry is the header and stays.

.PARAMETER Path     Rotate this one log only (testing).
.PARAMETER WhatIf   Report what would move; change nothing.
#>
param(
  [string]$Root = (Split-Path $PSScriptRoot -Parent),
  [int]$TriggerKB = 30,
  [int]$TargetKB  = 20,
  [int]$KeepDays  = 3,
  [string]$Path,
  [switch]$WhatIf
)
$ErrorActionPreference = 'Stop'
$utf8    = New-Object System.Text.UTF8Encoding($false)
$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$cutoff  = (Get-Date).Date.AddDays(-$KeepDays)
$startRx = [regex]'^(?:- |#{2,4} )\[?(\d{4}-\d{2}-\d{2})'
$fixedRx = [regex]'^## '

if ($Path) { $logs = @(Get-Item -LiteralPath $Path) }
else {
  $logs = @(Get-ChildItem -LiteralPath (Join-Path $Root 'goals') -Recurse -File -Filter 'LOG.md' -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notlike '*\archive\*' -and $_.FullName -notlike '*\sessions\*' })
}

foreach ($f in $logs) {
  if ($f.Length -le $TriggerKB * 1KB) { continue }

  $bytes  = [System.IO.File]::ReadAllBytes($f.FullName)
  $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
  $skip   = 0; if ($hasBom) { $skip = 3 }
  $text   = $utf8.GetString($bytes, $skip, $bytes.Length - $skip)
  $nl     = "`n"; if ($text.Contains("`r`n")) { $nl = "`r`n" }

  # ---- split into blocks: header, dated entries, undated "## " blocks ----
  $blocks = New-Object System.Collections.Generic.List[object]
  $cur = [pscustomobject]@{ Kind = 'head'; Date = $null; Sb = (New-Object System.Text.StringBuilder) }
  foreach ($line in [regex]::Split($text, '(?<=\n)')) {
    if ($line.Length -eq 0) { continue }
    $m = $startRx.Match($line)
    $d = $null
    if ($m.Success) { try { $d = [datetime]::ParseExact($m.Groups[1].Value, 'yyyy-MM-dd', $null) } catch { $d = $null } }
    if ($d) {
      $blocks.Add($cur); $cur = [pscustomobject]@{ Kind = 'entry'; Date = $d; Sb = (New-Object System.Text.StringBuilder) }
    } elseif ($fixedRx.IsMatch($line)) {
      $blocks.Add($cur); $cur = [pscustomobject]@{ Kind = 'fixed'; Date = $null; Sb = (New-Object System.Text.StringBuilder) }
    }
    [void]$cur.Sb.Append($line)
  }
  $blocks.Add($cur)

  # ---- pick the oldest entries until the log fits ----
  $size  = $bytes.Length
  $moved = New-Object System.Collections.Generic.List[object]
  foreach ($b in $blocks) {
    if ($size -le $TargetKB * 1KB) { break }
    if ($b.Kind -ne 'entry' -or $b.Date -ge $cutoff) { continue }
    $moved.Add($b); $size -= $utf8.GetByteCount($b.Sb.ToString())
  }
  if ($moved.Count -eq 0) { continue }

  $keptText  = (($blocks | Where-Object { $moved -notcontains $_ } | ForEach-Object { $_.Sb.ToString() }) -join '')
  $movedText = (($moved | ForEach-Object { $_.Sb.ToString() }) -join '')
  if (($keptText.Length + $movedText.Length) -ne $text.Length) { throw "rotate-logs: length check failed for $($f.FullName); nothing written." }

  $rel    = $f.FullName.Substring($Root.Length).TrimStart('\')
  $groups = $moved | Group-Object { $_.Date.ToString('yyyy-MM') }
  $names  = ($groups | ForEach-Object { "archive\LOG-$($_.Name).md" }) -join ', '
  $kb     = [math]::Round($utf8.GetByteCount($movedText) / 1KB, 1)
  if ($WhatIf) { "would rotate $rel : $($moved.Count) entries ($kb KB) -> $names"; continue }

  # ---- archives first, then the log ----
  $arcDir = Join-Path $f.DirectoryName 'archive'
  if (-not (Test-Path -LiteralPath $arcDir)) { [void](New-Item -ItemType Directory -Path $arcDir) }
  foreach ($g in $groups) {
    $arc  = Join-Path $arcDir "LOG-$($g.Name).md"
    $body = (($g.Group | ForEach-Object { $_.Sb.ToString() }) -join '')
    if (Test-Path -LiteralPath $arc) {
      $old = [System.IO.File]::ReadAllText($arc, $utf8)
      if ($old.Length -gt 0 -and -not $old.EndsWith("`n")) { $old += $nl }
      [System.IO.File]::WriteAllText($arc, $old + $body, $utf8)
    } else {
      $head = "# Log archive $($g.Name) - moved verbatim from $rel by bin\rotate-logs.ps1" + $nl + $nl
      [System.IO.File]::WriteAllText($arc, $head + $body, $utf8)
    }
  }
  if ($keptText -notmatch 'rotate-logs') {
    $h = $blocks[0].Sb.ToString().TrimEnd()
    $pointer = '_Older entries are moved verbatim to `archive/LOG-YYYY-MM.md` by `bin\rotate-logs.ps1`._'
    $keptText = $h + $nl + $pointer + $nl + $nl + $keptText.Substring($blocks[0].Sb.Length)
  }
  $enc = $utf8; if ($hasBom) { $enc = $utf8Bom }
  [System.IO.File]::WriteAllText($f.FullName, $keptText, $enc)
  $now = [math]::Round((Get-Item -LiteralPath $f.FullName).Length / 1KB, 1)
  "rotated $rel : $($moved.Count) entries ($kb KB) -> $names ; log now $now KB"
}
