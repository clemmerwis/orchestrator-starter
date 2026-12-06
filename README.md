# Orchestrator

A memory for the things you are working on, kept in plain markdown files and driven from
[Claude Code](https://claude.com/claude-code) with one command, `/orch`.

Claude Code forgets everything when a session ends. This gives it a place to keep what matters about
each of your goals (where it stands, what is next, what is waiting on you, how to do things again) and a
fixed set of rules for reading and writing that place. You open a session, type `/orch`, and it knows
where you left off. You close the session whenever you like. Nothing runs while you are away.

![How the orchestrator works: one sitting in five steps, the files that are the memory, and the four rules](docs/how-it-works.svg)

## What you need

- Windows 10 or 11 (the scripts are Windows PowerShell; it is built in)
- Claude Code
- Git for Windows 2.26 or newer

## Quick start

```
git clone https://github.com/clemmerwis/orchestrator-starter.git orchestrator
cd orchestrator
claude
```

Claude Code asks once whether you trust the folder. The repository ships one hook
(`.claude/settings.json` → `bin/capture-reminder.ps1`): after `/orch` has been run it prints a short
reminder each turn to write things down, and saves a local restore point of your files.

Then type:

```
/orch
```

The first time, it creates your files, asks what to call you and what you want to track first, and sets
up that goal. You can also say it in one go: `/orch learn Spanish for the trip in May`.

When you are done, close the session. To come back, open Claude Code in this folder and type `/orch`
again.

### One more step: the inbox

`INBOX.md` is how a Claude Code session in any other folder leaves a note for the orchestrator; the next
`/orch` files each note where it belongs. A session elsewhere only knows the phrase if your personal
instructions explain it. Add this to `%USERPROFILE%\.claude\CLAUDE.md` (create the file if it does not
exist), with the full path of this folder filled in:

```
## Orchestrator inbox
When I say "drop this in the orch inbox" (or "send this to the orch", "inbox this"), append ONE entry to
`<full path of this folder>\INBOX.md` and touch nothing else in that folder. Format:
`- [YYYY-MM-DD] (from: <what this session was working on>) <the thing in full sentences: what it is,
what I decided, what is still open, paths to any files>`. Make it self-contained: the orchestrator will
not have this session's context. Confirm in one line.
```

Until you do, the inbox stays empty; everything else works.

## Using it

| You type | What happens |
|---|---|
| `/orch` | A brief: each active goal in a line or two, dates that are due, what is waiting on you. Then it asks which goal. |
| `/orch 2` · `/orch shop` · `/orch pottery` | Straight into one goal, by its number, its code name or part of its name. |
| `/orch shop markets` | Straight into one area of a goal. |
| `/orch gl` | The list of goals with their numbers. |
| `/orch help` | The usage card. |

After that you just talk: "continue the shop", "add a goal for the garden", "what's waiting on me?",
"where do the markets stand?", "which sessions are open", "trim the files".

A **goal** is a thing you are tracking: a business, a project, something you keep up. It does not need
a finish line. A goal with a lot going on is split into **areas** (a client, a campaign, a product), each
with its own notes; an area is only made when you say yes.

You can have several sessions open at once, in different goals or in the same one. Each writes down its
own work as it goes, edits single lines instead of whole files, and a restore point is saved every turn.

## Where things live

```
ORCHESTRATOR.md        the rules every session follows (the contract)
CLAUDE.md              the same rules in short, loaded by Claude Code in this folder
.claude/skills/orch/   the /orch command
.claude/settings.json  registers the per-turn reminder
bin/                   scripts: launch, size check, due dates, log rotation, restore points, the reminder
templates/             what a new goal and a new area start from
examples/              a made-up goal to read ("load the example goal" to try it live)
docs/design.md         why it is built this way
docs/how-it-works.svg  the diagram above

goals/                 YOUR goals, one folder each         ┐
context.md             who you are, how you like to work   │ made on first run,
goal-index.md          the list of goals                   │ ignored by git,
DATES.md               every dated commitment              │ never committed
INBOX.md               notes dropped by other sessions     │
BACKBURNER.md          parked thoughts                     ┘
```

Inside a goal:

| File | Holds |
|---|---|
| `PLAN.md` | Opens with the **NOW block**: where the goal stands, what is next, what is waiting on you. Then the plan and open items. |
| `KNOWLEDGE.md` | How to do it again: facts, gotchas, steps. |
| `LOG.md` | What happened, a line or two per entry. |
| `GOAL.md` | Why the goal exists and its limits. |
| `<kind>/<name>/NOTES.md` | One area, with its own NOW block and list of asks. |

## The rules in short

- **One home per fact.** Each kind of fact lives in exactly one file; everything else points at it.
- **Read first, write before the turn ends.** A reminder on every turn makes sure of the second part.
- **The NOW block is rewritten, never appended to.** It says where things stand, not what happened.
- **Files have size caps**, because they are read in full each time a goal is opened. Logs trim
  themselves; other files are trimmed only when you say "trim the files".
- **An ask is raised once.** Any answer closes it.
- **Nothing ships without you saying "ship it".**
- **Your content stays local.** Git ignores your goals and notes; the repository holds only the system.

These are written rules that every session reads, not code, so you can change them. For example, to use
a different phrase than "ship it", or to let sessions deploy without asking, edit rule 3 in `CLAUDE.md`
and the matching line in section 3 of `ORCHESTRATOR.md` (the usage card in
`.claude/skills/orch/SKILL.md` mentions the phrase too).

## How it differs from an always-on agent such as Hermes

[Hermes Agent](https://github.com/NousResearch/hermes-agent) from Nous Research is the closest
well-known relative. Compared against its documentation on 2026-12-05:

- **Alike:** both keep memory in small, size-capped markdown files that persist between sessions, and
  both use skills (here there is one, `/orch`).
- **Different in what runs:** Hermes is a long-running agent that you host on a server and message
  through Telegram, Discord and other platforms, with built-in scheduled jobs. This is rules and files
  on top of Claude Code. Nothing runs between sessions. An earlier version did run background workers;
  they were removed (`docs/design.md`).
- **Different in who decides:** Hermes saves to its memory on its own and writes and improves its own
  skills. Here fixed rules say where each fact lives, the memory is organised by goal and area, and
  nothing ships without your word.

## Optional: use `/orch` from any folder

Out of the box `/orch` works in sessions started in this folder. To use it anywhere:

1. Copy `.claude\skills\orch\` to `%USERPROFILE%\.claude\skills\orch\`. In the copy, replace the ROOT
   paragraph at the top with the full path of this folder.
2. Add the hook from `.claude\settings.json` to `%USERPROFILE%\.claude\settings.json`, with the full
   path of this folder in place of `$CLAUDE_PROJECT_DIR`.

## If something is off

- **`/orch` opens something else.** A personal skill named `orch` in `%USERPROFILE%\.claude\skills\`
  takes precedence over the one in this repository. Rename or remove it.
- **No reminder appears on later turns.** Hooks are read when a session starts: restart the session.
  Check that Git for Windows is installed (the hook is started through Git Bash).
- **A file went wrong.** Every turn saves a restore point. From this folder:
  `git --git-dir=.orch-history --work-tree=. log -p -- <file>`.
- **Start over.** Delete `goals\`, `context.md`, `goal-index.md`, `DATES.md`, `INBOX.md`, `BACKBURNER.md`,
  `live-sessions\` and `.orch-history\`. The next `/orch` is a first run again.
