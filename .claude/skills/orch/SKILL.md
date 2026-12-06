---
name: orch
description: Launch the orchestrator, the goal memory kept in this repository. `/orch` briefs the user (where each active goal stands, what is due, what waits on them) and asks which goal; `/orch <goal>` (a number like 1, a code name like shop, or part of a name like "pottery" or "markets") goes straight into one goal and shows its areas; `/orch <goal> <area>` (`/orch shop markets`) goes straight into one area; `/orch gl` lists the goals with their numbers; `/orch help` prints the usage card. Use when the user types /orch or asks to open, run or check the orchestrator, or to continue or add a goal there.
---

# Orchestrator

ROOT = the folder that holds `ORCHESTRATOR.md` and `bin\`. This skill ships inside it, at
`<ROOT>\.claude\skills\orch\` (this skill's own folder is `${CLAUDE_SKILL_DIR}`), so ROOT is three levels
above this file; in a session started in the repository it is the project folder. Every path below is
relative to ROOT.
The full protocol is `ORCHESTRATOR.md`, the contract; read it at every launch except `help` and `gl`.
This card is only the launch choreography.
LAUNCH = `powershell -NoProfile -ExecutionPolicy Bypass -File "<ROOT>\bin\launch.ps1"` (no AI in it;
trust its output over memory).

"The user" is the person whose goals these are. `context.md` says what to call them; in chat use their
name, never "the user".

**Which form** — the first word after `/orch`:
- nothing → `/orch` · `help` → help · `gl` → goal list
- anything else → `/orch <goal> [area]`: pass ALL the words as `-Goal "<words>"`. A number is the goal's
  ID number (1 = G001); a code name (`shop`) matches exactly; words after the goal name an area
  (`shop markets`, `1 markets`); an area's own name works alone (`markets`). If no goal matches, the
  script runs the full launch and the words are simply the first thing the user said.

**Round 1 is ONE message of parallel calls** (never read, wait, run, wait, read).

**First run.** If the script prints `FIRST RUN`, or `no goals in goal-index.md`, or `context.md` still
holds its `<placeholders>`: do the first-run steps in `ORCHESTRATOR.md` §8 before anything else (ask what
to call them and what they want to track first, fill in `context.md`, make the first goal, start on it).

## `/orch help`
Print this and stop (no reads, no writes):

> **Orchestrator — how to drive it**
> `/orch` — brief me (what's due, what waits on you, each active goal), then pick a goal.
> `/orch <goal>` — straight into one goal by its number, code name or part of its name: `/orch 1`,
> `/orch shop`, `/orch pottery`. First it shows only what is overdue or due today, then the goal's areas
> (a client, an outreach campaign, a product) with how many things wait on you in each.
> `/orch <goal> <area>` — straight into one area: `/orch shop markets`, or just `/orch markets`.
> Code names are optional: give one any time ("code name shop for 1"); when we start on a goal without
> one, I offer once, and passing is fine.
> `/orch gl` — the goal list with each goal's number and code name; nothing else.
> Open as many sessions as you like, in one goal or even one area; each files its own work as it goes,
> changes only its own lines, and a snapshot is taken every turn, so nothing gets overwritten for good.
> You keep two sessions off the same piece of work.
> A session moves with the talk: open `/orch shop`, start talking about the markets, and it says
> "moving into markets" and loads that area. A new area is only made when you say yes.
> "what's waiting on me in <goal>" — every ask, area by area.
> "which sessions are open" — how many orchestrator sessions are open and in which goal or area (a
> session counts as open for a day after its last turn; quiet over 2 hours = idle).
> "trim the files" — I shrink the files that are over their size caps. I name them at launch in one
> line and never trim unasked.
> Then just talk: "continue the shop", "add a goal for X", "where do the markets stand?". "ship it"
> deploys. Answering a waiting item in any way closes it. Nothing runs while you're away; nothing costs
> anything while idle.

## `/orch gl`
Run `LAUNCH -List` and nothing else: no reads, no writes. Show the list as printed (numbers and code
names are the shorthand) and stop. If the user then names a goal, go on as `/orch <goal>`.

## `/orch`
1. Round 1, parallel: read `ORCHESTRATOR.md`, `context.md` and the root `BACKBURNER.md` (the last two may
   not exist yet on a first run: the script makes them); run `LAUNCH`. It rotates long logs, checks size
   budgets, prints dates overdue and in the next 7 days, counts inbox notes, prints each active goal's
   `Stands` and `Waiting on you` lines with the block's age (and, for a goal with areas, how many asks
   wait in which areas) and the open sessions (the map: scope, how many, last turn). Logs are rotated
   and the inbox is filed by this form only.
2. If the inbox has notes, check that each fits (`ORCHESTRATOR.md` §2), file it where it belongs and
   delete it from `INBOX.md`.
3. Brief, tightly: the active goals as the script printed them (friendly names), dates overdue or due,
   what waits on the user in those goals, what came in through the inbox, a root backburner wake that
   fired, any file over budget (named, never trimmed in this turn). Do not read goal folders or dig
   through goals' parked thoughts; do not raise parked goals. Ask which goal. When they pick one, run
   `LAUNCH -Resolve -Goal "<words>"` for its files, then Working.

## `/orch <goal> [area]`
1. Round 1, parallel: read `ORCHESTRATOR.md` and `context.md`; run `LAUNCH -Goal "<words>"`.
2. `MATCH` → round 2, parallel: read every file under `open:`, then Working. Before the two-line status,
   one line only if any of these exist: dates overdue or due today, inbox notes (filed at the next plain
   `/orch`), files over budget (named, never trimmed in this turn), another session open in this same
   goal or area (from the script's `open sessions` lines; `*` marks this session; it is a map, nothing
   is blocked). No brief of other goals; the inbox and the root backburner wait for the next plain
   `/orch`.
   - The script printed an `AREA` line (the user named one): its `NOTES.md` is under `open:`. Say where
     the area stands and what waits on them there.
   - It printed the board (`--- areas`): after the goal's two-line status show the board, one line per
     area with its count of asks, and ask which area, unless their words already say what to work on.
     When they pick one, read its `NOTES.md`.
   - `SEVERAL AREAS` / `NO AREA` → ask which, from the board. A new area is proposed, and made only on
     the user's yes.
   `AMBIGUOUS` → ask which, with the numbers. `NO MATCH` → the script printed the full launch: read the
   root `BACKBURNER.md`, do `/orch` steps 2–3, then act on their words (on a first run they are probably
   the first goal).

## Working (ORCHESTRATOR.md §3)
Every session is equal: each files its own work in its homes as it goes: an area's in its `NOTES.md`
and `LOG.md`, what crosses areas in the goal's files.
**The session moves with the talk.** It starts where the launch form put it and works in the narrowest
place that fits: when the talk settles on one area, run `LAUNCH -Resolve -Goal "<goal> <area>"`, read
what is new under `open:`, and say "moving into <area>" in one line; when the talk widens, move back to
the goal the same way. The per-turn reminder opens with where the session is on the map
(`[in: shop/markets]`). A new area: propose it, make it only on the user's yes.
The goal's files are `PLAN.md` (NOW block first), `KNOWLEDGE.md`, `GOAL.md` and the `wake:` clauses of
its `BACKBURNER.md`; an area's are its `NOTES.md` (NOW block and `Waiting on you` list first) and `LOG.md`.
An ask of the user is one line in its area's `Waiting on you` list, or in the goal's NOW block when it
belongs to no area; everything waiting in a goal: `LAUNCH -Resolve -Goal "<goal>" -Asks`.
**Other sessions write these files too:** change lines with an edit, never write a whole shared file
back (a whole-file rewrite or a NOW block only after re-reading it in the same turn; a trim only on the
user's word); an edit that fails means someone was there first: re-read, then decide. The hook snapshots
every turn, so an earlier version is always recoverable (§3).
If the script printed `code name: none yet`, offer one in one line once work starts, a suggestion, once:
a name they give goes in the goal's `goal-index.md` row (Code column), a pass is written there as `-`.
If a NOW block is over 7 days old, or the script flagged files changed after it, say so and verify
before relying on it. Before touching a tool, service, credential or deploy, read that section of
`context-runbook.md` if the file exists. Do the work here (subagents only for long, parallel or
context-flooding jobs). Fold = reconcile, each fact to its one home; rewrite the NOW block you work under
(the area's, the goal's) with today's date when the state moves and before leaving it. "Ship it" gates
production. Anything built differently from what the user approved is said in the reply. Status answers
say what was checked live versus read from notes. Credentials come from `.secrets.json`, never into
prompts. Capture before the turn ends, thinking first: history is one log line, the always-read files
take only what next week's session needs, and most turns need one log line or nothing (§5).
"Add a goal" → §8. A new area, on the user's yes → `templates/NOTES.md` (ORCHESTRATOR.md, "Areas").

**The launch turn is reads + the status, nothing else** (`ORCHESTRATOR.md` §2 and §6): no trimming,
tidying or fixes before the user has the goal. Files over budget are trimmed only on their word ("trim
the files"): ask first whether a part should be its own area, archive the original, cut a file read at
every opening to about 70% of the cap. A NOW block the script flags as too long is rewritten at the next
fold, not at launch.
