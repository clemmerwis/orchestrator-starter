# Orchestrator — Goal Index

> Instance file (gitignored). One row per goal: its name, its status, what it is. Nothing else.
> **Where a goal stands is NOT here.** It is the NOW block at the top of `goals/<id>/PLAN.md`, and
> `bin\launch.ps1` prints it for every active goal at launch. What waits on the user is in the
> same NOW block; dates are in `DATES.md`. **Code** = an optional shorthand for `/orch <code>`: empty = not asked yet (offer one, once,
> when the goal is worked); `-` = the user passed, never ask again. Touch a row only when a goal is added, renamed or changes
> status.

| ID | Goal | Status | Code | What it is |
|----|------|--------|------|------------|

Status values: `active` (being worked; shown in the launch brief) · `parked` (paused, iced, gated or a
standing capability: never raised unless the user raises it). No `done`: a finished goal is purged after a salvage pass (`ORCHESTRATOR.md` §8). Next free ID: G001.
