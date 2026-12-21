# Working on Ace Wombat

Kish directs; Claude builds. These rules come from the Build plan and are not
optional.

## The brief

- The Ace Wombat doc: https://claude.ai/artifact/92WicrHWLySdqn1gF1q2nU
- **True Star tab:** what the game is. This is the brief. Check every change
  against it and think inside it.
- **Build plan tab:** what gets built, in what order, and each stage's gate
  tests.
- **North Star tab:** only for the why and the comparisons. If it disagrees
  with the True Star, the True Star wins.

## Operation Poseidon

Kish's rule: no session cutoff may lose more than a few minutes of work.
Where it and the rules below disagree, Operation Poseidon wins.

- **One concern per commit.** A commit touches one file or one tightly
  related pair (a body and its type data). A change that needs three files is
  three commits. No multi-system commits.
- **Push before you reason.** Push the result before explaining it, before
  running anything longer than the load check and before starting the next
  change. The commit message states its one concern.
- **Testing.** Before each push, a one-minute load check:
  `godot --headless --path . --script res://tests/run_tests.gd -- --only "load check only"`
  loads every script and runs no test, so a typo never stops the tests for
  every session. After pushing, a short run of just what changed: one fight,
  one probe or a few duels, seconds to a few minutes. A stage's gate tests and
  the full suite run once, when the stage is done, never per change. New or
  changed tests are their own commits.
- **No local-only state.** Anything that must survive a reset lives in the
  repo. Scratch files, debug scripts and half-finished experiments go in
  `wip/` and are committed, or they are discarded.
- **Compartments.** `sim/bodies/`: one body type per session focus.
  `sim/sim_world.gd`: only for world stepping, warnings or snapshot.
  `tests/`: only a session whose job is tests. `data/`: only when the numbers
  themselves are the change. Crossing a boundary needs a commit first.
- **Handoff.** The commit that finishes a piece ends with one line:
  `HANDOFF: <what's done>; next check is <what>.`
- **Recovery.** A session starts by reading `git log -5` on sim-core. Anything
  not in it is gone; never rebuild uncommitted work from memory.
- **Token control.** The full suite runs once per stage, when the stage is
  done, not per commit or per piece. A session that writes code launches Godot
  only for the load check and short runs of what it changed. A session that
  only runs tests edits code only for a one-line fix it pushes at once.

## How to work

1. **One stage at a time, in order.** A stage is done when every test in its
   gate passes. Then flip its status in the Build plan to Gate passed, tick its
   gate boxes and write its results with their numbers.
2. **Gates are measured, not eyeballed.** Every gate test is an automated
   scenario in `tests/`. Run them as Operation Poseidon says: a stage's gate
   tests and the whole suite once, when the stage is done:
   `godot --headless --path . --script res://tests/run_tests.gd`
   The tests that need pixels (`tests/run_visual_tests.gd`) open a window of
   their own from that run; on a machine with no screen, start an X server
   (`Xvfb :99 &`) and set `DISPLAY=:99` first, or they fail.
3. **Every test must be able to fail.** Give each one a control that proves it
   catches a difference.
4. **Nothing gets faked to pass a gate.** No speed caps standing in for drag,
   no timers standing in for energy, no fat spheres standing in for hitboxes,
   and no computer-flown jet with physics a player doesn't have.
5. **Game numbers live in the True Star's numbers table.** Read them from
   there; engineering budgets live in the Build plan.
6. **Open decisions have placeholders.** The Build plan's Decisions and
   deadlines table says what to build until Kish decides.
7. **Kish hears from Claude at Gate 1**, when the whole sim core passes, unless
   something truly needs him sooner.

## Code rules

- `sim/` has no rendering code and never reads the frame rate. It steps on a
  fixed 120 Hz tick.
- Every jet, drone and AI pilot moves only through `SimInput`: the same
  controls a player uses.
- The sim reads packed 32-bit inputs, so a live flight and its replay match
  exactly.
- Every body writes and reads its full state, so tick history, replay and
  rewind stay exact.
- Use `preload` constants, not `class_name`, so headless runs need no import
  step.
- Work on the `sim-core` branch until Gate 1.
