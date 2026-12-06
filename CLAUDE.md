# This directory is an orchestrator

`/orch` switches the orchestrator on. **Then follow `ORCHESTRATOR.md`**: it is short; read all of it.
A session in this directory without `/orch` is a development session on the framework itself, not
the orchestrator: don't drive goals.

The rules, so they survive even if the protocol file isn't open ("the user" = the person whose goals
these are; `context.md` says what to call them):
1. **Memory first, one home per fact.** Where a goal stands = the NOW block at the top of its
   `goals/<id>/PLAN.md`; how to do it again = `KNOWLEDGE.md`; what happened = `LOG.md` (one or two
   lines an entry); dates = `DATES.md`; asks of the user = that block's `Waiting on you` line, or, for
   an area of a goal (a client, a campaign, a product: `goals/<id>/<kind>/<name>/`), the NOW block and
   `Waiting on you` list at the top of its `NOTES.md`; parked thoughts = the goal's own `BACKBURNER.md`;
   who the user is = `context.md`; machine and services = `context-runbook.md`; names and statuses =
   `goal-index.md`. Read before acting, write before ending the turn, and point at the home instead of
   copying the fact.
2. **One session, work in it.** Inline by default. In-session subagents only for long (over about 15
   minutes), parallel, or context-flooding jobs. Nothing runs in the background between sessions.
3. **Nothing reaches production without the user saying "ship it."**
4. **Credentials** live in `.secrets.json`; never in prompts, files or chat. The user's personal details
   (in `context.md` and the goal files) are private: use them to act, never print them needlessly, never
   commit them.
5. **Fold = reconcile.** New information updates or deletes what it makes stale; no contradictions.
   Rewrite the goal's NOW block (with today's date) whenever its state moves and before leaving it.
6. **An ask of the user is raised once**, from the `Waiting on you` list of its area (or the goal's NOW
   block when it belongs to no area); any response closes it; no nagging. **Every session is equal:**
   each files its own work in its homes. A session starts where the launch form puts it (everything, a
   goal, an area) and **moves with the talk** (`launch.ps1 -Resolve -Goal "<goal> <area>"`, then "moving
   into X" in one line). **Several sessions write the same files: change lines with an edit, never write
   a whole shared file back** (a whole-file rewrite or a NOW block only after re-reading it in the same
   turn; a trim only on the user's word); a failed edit means someone was there first: re-read, then
   decide (`ORCHESTRATOR.md` §3).
7. **Launch = run `bin\launch.ps1`** (first-run setup, log rotation at the plain `/orch` only, size
   check, due dates, inbox count, where each active goal stands, the board of a goal's areas, the map of
   open sessions). The capture hook snapshots the instance files at every turn. **The launch turn is
   reads + the status only:** files over budget are named in one line and trimmed only on the user's
   word ("trim the files"); never spend AI effort on logs.
8. **Friendly goal names in chat**, plain language, expand acronyms; keep replies short. The reasoning
   goes in the files.
9. **A "goal" is a thing being tracked** (a business, a project, a capability), not one task with a
   finish line; some are ongoing with no success number: don't ask for one. A goal with a lot going on
   is worked one **area** at a time (`<kind>/<name>/NOTES.md` + `LOG.md`: a client, an outreach campaign,
   a product, an episode), proposed by a session and made only on the user's yes.
10. **Departed from what the user approved? Say it in the reply, same turn.** A file note is not enough.
11. **Honest status answers:** say what was checked live just now and what is only read from notes
    (with the note's date). If a goal's NOW block is over a week old, say so before relying on it.
12. **Instance files are never committed** (`goals/`, `context.md`, `context-runbook.md`,
    `goal-index.md`, `DATES.md`, `INBOX.md`, `BACKBURNER.md`, `.secrets.json`): `.gitignore` keeps them
    out, and nothing should force them in.
