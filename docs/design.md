# Why it is built this way

## The problem
A Claude Code session is good at the work in front of it and remembers nothing afterwards. Anything that
spans days (a business, a project, a habit you are building) has to be explained again each time, or it
drifts. The obvious fixes each fail in their own way: one long notes file grows until it is too expensive
to read; a chat history is a record of what was said, not of what is true now; an agent left running on
its own does work nobody was there to steer.

## What was tried first, and removed
The first version was a process manager: a supervisor that woke on a timer, headless worker sessions
with a reaper to clean up after them, leases so that several drivers could share the state, telemetry.
It worked, and it was the wrong shape. Most of what it spent went on the supervisor re-reading its own
state, and the unattended lanes were never used on purpose: the person works one goal at a time, and is
there when it happens. The second version kept the memory and the session, and removed everything else.

## What is left
- **Plain files.** Markdown in a folder. You can read it, edit it, search it and back it up without this
  system. If the system disappeared tomorrow, the notes would still be useful.
- **One home per fact.** The commonest way notes rot is that the same fact is written in two places and
  only one gets updated. Here each kind of fact has exactly one file, and other files point at it.
- **A NOW block that is rewritten.** Where a goal stands is a few lines at the top of its plan, replaced
  whenever the state changes. History goes to the log, one or two lines an entry. The two are kept apart
  because they are read differently: the first every time, the second almost never.
- **Size caps.** Every file that is read when a goal opens has a cap, checked by a script. A file that
  only grows is eventually skimmed, and then it is no longer memory.
- **Scripts for what needs no thought.** Listing goals, checking sizes, finding due dates, rotating logs
  and saving restore points are done by PowerShell scripts, not by the model. They cost nothing and give
  the same answer every time.
- **One reminder per turn.** A hook prints a short note each turn: write down what was decided before
  the turn ends, each fact in its home. That one line is the whole capture mechanism.
- **Every session is equal.** There is no lead session and no handoff. Several can be open at once; each
  edits single lines instead of rewriting files, and a restore point is saved every turn, so nothing is
  overwritten for good. A small map shows which sessions are open where; it never locks anything.
- **Goals and areas.** A goal is a thing being tracked, with or without a finish line. A busy goal is
  split into areas (a client, a campaign, a product), each with its own notes, so that opening one part
  does not mean reading all of it.
- **The person decides.** Nothing reaches production without "ship it". Files are trimmed only on
  request. An area is made only on a yes. A question is asked once.

## What it deliberately does not do
- Run anything while you are away.
- Decide on its own what is worth remembering about you.
- Keep a task board, a calendar or a to-do list beyond dated commitments and what is waiting on you.
- Sync between machines. The system is this repository; your content is the files git ignores, and
  moving those is up to you.
