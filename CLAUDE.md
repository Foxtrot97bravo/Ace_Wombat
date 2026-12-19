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

## How to work

1. **One stage at a time, in order.** A stage is done when every test in its
   gate passes. Then flip its status in the Build plan to Gate passed, tick its
   gate boxes and write its results with their numbers.
2. **Gates are measured, not eyeballed.** Every gate test is an automated
   scenario in `tests/`. Run them all after every change:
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
