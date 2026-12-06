<#
.SYNOPSIS
  Restore points for the instance files. Commits the user's own state (the goals, the index, the root
  notes: markdown only) into a SEPARATE git repo at .orch-history/, so every change is diffable and undoable.

.DESCRIPTION
  Why a second repo: the main repo tracks the FRAMEWORK and ignores the INSTANCE (see .gitignore). But the
  instance is what changes all day, and several sessions may write the same files. Without history there is
  no undo.

  Design:
   - A bare repo at .orch-history/ with --work-tree = the orchestrator root (the "dotfiles bare repo"
     pattern). The main repo never sees it; `git status` stays clean.
   - MARKDOWN ONLY, via an explicit allowlist built here in the script rather than by force-adding
     directories. `git add -f` bypasses ignore rules entirely, so an explicit list is the only way to be
     certain .secrets.json can never be swept in.
   - No remote, ever, by default. This is a local undo buffer, not a backup or a sync. The state is
     personal: pushing it anywhere is a separate decision.

  Called by the capture hook at every orchestrator turn (-Auto), and safe to run by hand at any time. A run
  with nothing changed is a no-op. Needs git 2.26 or newer.

.PARAMETER Root     Orchestrator root.
.PARAMETER Message  Commit subject. Defaults to a timestamped auto-snapshot line.
.PARAMETER Log      Show the recent snapshot history and exit (changes nothing).
.PARAMETER Quiet    Suppress the "nothing changed" chatter.
.PARAMETER Auto     The capture hook's call, once per orchestrator turn (bin\capture-reminder.ps1): quiet.

.EXAMPLE
  bin\snapshot.ps1                                  # commit whatever changed
.EXAMPLE
  bin\snapshot.ps1 -Message "before the big trim"   # a named restore point
.EXAMPLE
  bin\snapshot.ps1 -Log                             # what happened lately
.EXAMPLE
  # inspect or recover (read-only against the history repo), from the root:
  git --git-dir=.orch-history --work-tree=. log -p -- context.md
  git --git-dir=.orch-history --work-tree=. show <sha>:goals/G001-pottery-shop/LOG.md
#>
param(
  [string]$Root = (Split-Path $PSScriptRoot -Parent),
  [string]$Message,
  [switch]$Log,
  [switch]$Quiet,
  [switch]$Auto
)
# -Auto: how the capture hook calls it at every orchestrator turn, hidden and in the
# background. Same as a plain run, without the chatter. A run with nothing changed commits nothing.
if ($Auto) { $Quiet = $true }
$ErrorActionPreference = 'Stop'

# CWD-INDEPENDENCE: git resolves PATHSPECS (including every entry read by --pathspec-from-file) against the
# CURRENT DIRECTORY, not --work-tree. Run from anywhere but the root, that fails with a bogus "pathspec did
# not match any files". `git -C $Root` on every invocation is the fix.
$Root    = (Resolve-Path -LiteralPath $Root).Path
$histDir = Join-Path $Root '.orch-history'
$git = @('-C', $Root, '--git-dir', $histDir, '--work-tree', $Root)

function Invoke-HistGit {
  param([string[]]$GitArgs, [switch]$AllowFail)
  # Windows PowerShell 5.1 turns any stderr line of a native command into a terminating error
  # when ErrorActionPreference is Stop; git writes harmless warnings there. Relax it for the call.
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $out = & git @git @GitArgs 2>&1 } finally { $ErrorActionPreference = $prev }
  if ($LASTEXITCODE -ne 0 -and -not $AllowFail) {
    throw "git $($GitArgs -join ' ') failed: $out"
  }
  return $out
}

# ---- init on first use -------------------------------------------------------------
if (-not (Test-Path -LiteralPath $histDir)) {
  & git init --bare $histDir --initial-branch=main 2>&1 | Out-Null
  if ($LASTEXITCODE -ne 0) { & git init --bare $histDir 2>&1 | Out-Null }   # older git: no --initial-branch
  # core.bare=false is what lets a bare repo be driven with an explicit --work-tree.
  Invoke-HistGit @('config','core.bare','false')
  Invoke-HistGit @('config','user.name','orchestrator-snapshot')
  Invoke-HistGit @('config','user.email','snapshot@localhost')
  # Never let a snapshot be pushed by accident.
  Invoke-HistGit @('config','remote.pushDefault','nowhere-by-design')
  Write-Host "[snapshot] initialized instance-state history at .orch-history/"
}

if ($Log) {
  $out = Invoke-HistGit @('log','--oneline','--stat','-15') -AllowFail
  if ($out) { $out | ForEach-Object { Write-Host $_ } } else { Write-Host "[snapshot] no history yet." }
  return
}

# ---- build the explicit allowlist ---------------------------------------------------
# Instance markdown that is worth diffing. Everything else is deliberately absent: secrets (never),
# the session map and .orch-history itself (runtime).
$roots = @('goals')
$topFiles = @('goal-index.md','BACKBURNER.md','DATES.md','INBOX.md','context.md','context-runbook.md')

$paths = New-Object System.Collections.Generic.List[string]
foreach ($f in $topFiles) {
  if (Test-Path -LiteralPath (Join-Path $Root $f)) { $paths.Add($f) }
}
foreach ($r in $roots) {
  $full = Join-Path $Root $r
  if (-not (Test-Path -LiteralPath $full)) { continue }
  foreach ($file in @(Get-ChildItem -LiteralPath $full -Recurse -File -Filter '*.md' -ErrorAction SilentlyContinue)) {
    $rel = $file.FullName.Substring($Root.Length).TrimStart('\','/') -replace '\\','/'
    $paths.Add($rel)
  }
}
if ($paths.Count -eq 0) { if (-not $Quiet) { Write-Host "[snapshot] no instance state to record yet." }; return }

# Safety net: an explicit allowlist should already make this impossible, but a secret
# reaching a git object is unrecoverable enough to be worth one assertion.
$bad = @($paths | Where-Object { $_ -match '(?i)secrets|\.env$|\.pem$|\.key$' })
if ($bad.Count -gt 0) { throw "[snapshot] refusing to run: sensitive-looking path(s) in the allowlist: $($bad -join ', ')" }

# ---- stage + commit -----------------------------------------------------------------
# -f because these paths are gitignored in the MAIN repo and .gitignore is read from the
# work tree regardless of which git-dir is driving.
$listFile = Join-Path $env:TEMP ("orch-snapshot-{0}.txt" -f $PID)
try {
  [System.IO.File]::WriteAllText($listFile, ($paths -join "`n"), (New-Object System.Text.UTF8Encoding($false)))
  # Start from an empty index: "git add" never drops a path that has been deleted from disk, so a
  # deleted file would otherwise ride along in every later snapshot.
  Invoke-HistGit @('read-tree','--empty') | Out-Null
  Invoke-HistGit @('add','-f','--pathspec-from-file',$listFile) | Out-Null
} finally {
  Remove-Item -LiteralPath $listFile -Force -ErrorAction SilentlyContinue
}

# Anything staged? --cached compares index vs HEAD and works on the very first commit too.
$prevEap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
try { & git @git diff --cached --quiet 2>&1 | Out-Null } finally { $ErrorActionPreference = $prevEap }
if ($LASTEXITCODE -eq 0) {
  if (-not $Quiet) { Write-Host "[snapshot] no changes since the last snapshot." }
  return
}

if (-not $Message) { $Message = "auto-snapshot $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" }
$stat = @(Invoke-HistGit @('diff','--cached','--numstat'))
$fileCount = $stat.Count
Invoke-HistGit @('commit','-q','-m',$Message) | Out-Null
if (-not $Auto) { Write-Host "[snapshot] committed $fileCount file(s): $Message" }
