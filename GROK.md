# Working on Ace Wombat: a guide for Grok

Kish directs the game. This guide is how code and tests get built in the
`Ace_Wombat` repo. Follow it step by step, every session.

## 1. Start every session the same way

1. Work on the `sim-core` branch. Nothing goes on `main`.
2. Read the last five commits on `sim-core` (`git log -5`). That is where the
   work stands. Anything not in the repo is gone: never rebuild work from
   memory.
3. Kish pastes you the part of the Build plan you're working on. You can't
   open the Ace Wombat doc yourself, so work only from what he pastes. If you
   need a number from the True Star's numbers table, ask him for that row.

## 2. What a gate is

The game is built in stages. Each stage in the Build plan ends with a
**Gate**: a short list of lines. Each line is one check the game has to pass.

- Every gate line becomes **one automated test** in `tests/`.
- The test measures **exactly what the line says**: the same situation, the
  same numbers and the same count. "In 1,000 runs" means 1,000 runs.
- Numbers like "about 7 times in 10" or "the True Star amount" come from the
  True Star's numbers table. Never invent a number.
- A stage is done, and can be marked **Gate passed**, only when every line on
  its gate has a test and every one of those tests passes.

## 3. Every test needs a control

A control is a deliberately broken copy of one piece of the game, used only
by the test. The test runs the real game and the broken copy. It passes only
if both of these are true:

- the real game meets the gate line, and
- the broken copy misses it ("the control was caught").

This proves the test can actually fail. A test with no control doesn't count.

Controls live in `tests/controls/`, one per file. A control `extends` the real
script and changes one thing. Start each one with a comment that says what
it's a control for, that it's never used in the game, and that the test must
catch it. Example: `tests/controls/clock_gust_wind.gd`, a wind that gusts on a
clock, which Stage 12's no-timers test catches.

## 4. The test file format

Copy this shape. A good full example is `tests/stage12_weather_test.gd`.

```gdscript
## Stage N gate: what these tests check, in plain words.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const BrokenThing = preload("res://tests/controls/broken_thing.gd")

const STAGE: String = "Stage N: Name"
const TESTS: Array[String] = [
	"test_first_gate_line",
]


## The gate line, word for word. How the situation is set up and measured.
## Control: what broken copy it catches.
func test_first_gate_line() -> Dictionary:
	var real: Dictionary = _measure(SimWorld)
	var broken: Dictionary = _measure(BrokenThing)
	var meets: bool = false  # true when `real` meets the gate line's number
	var caught: bool = false  # true when `broken` misses it
	return {
		"name": "First gate line",
		"passed": meets and caught,
		"detail": "what was measured, with its numbers (gate: the number); control: %s" % [
			"was caught" if caught else "was NOT caught"],
	}
```

Rules for test code:

- Use `preload` constants. Never `class_name`.
- Build worlds with the helpers in `tests/test_worlds.gd` where one fits.
- Jets move only through their controls (`SimInput`): fly them with a drone
  pilot (`sim/pilots/drone_pilot.gd`) or with recorded inputs. Never set a
  jet's position, speed or state by hand partway through a test to force a
  result.
- Don't change shared data inside a test, such as a type that every object of
  that kind uses. Make a control instead.
- Run the whole situation the gate line describes. A check of one tick, or of
  one hand-placed object, doesn't measure a gate line.
- Put the measured numbers in `detail`, so Kish can read the result without
  opening any code.

## 5. Registering a new test file

A brand-new test file only runs once its `preload` is added to the `SUITES`
list in `tests/run_tests.gd`. That is its own commit. A new test in an
existing file only needs its name added to that file's `TESTS` list.

## 6. Running tests

From the repo folder:

- **Load check, before every push.** It loads every script and runs nothing,
  so a typo never breaks the tests for everyone:
  `godot --headless --path . --script res://tests/run_tests.gd -- --only "load check only"`
- **One test:**
  `godot --headless --path . --script res://tests/run_tests.gd -- --only test_first_gate_line`
- **One stage,** by its full name (a short name like "Stage 1" also matches
  Stages 10 to 19):
  `godot --headless --path . --script res://tests/run_tests.gd -- --only "Stage 12: Weather"`
- **The full suite** runs once, when a stage is done, never after every
  change: `godot --headless --path . --script res://tests/run_tests.gd`

## 7. Committing (Kish's Operation Poseidon rules)

- One file per commit, or one tightly related pair. A change to three files
  is three commits.
- A control is its own commit. A test is its own commit. Registering a test
  file is its own commit.
- Push right after every commit, before explaining anything or running
  anything long.
- The commit message says the one thing it does, for example
  `tests: control, a wind that gusts on a clock`.
- The last commit of a piece of work ends with one line:
  `HANDOFF: <what's done>; next check is <what>.`
- Scratch or half-finished work goes in `wip/` and gets committed, or it gets
  deleted. Nothing lives only on your side.
- Tests go in `tests/`, game code in `sim/`, numbers in `data/`. Never mix two
  of them in one commit.

## 8. Never fake a pass

- Never weaken a test, its numbers or its count of runs to make it pass.
- Never change a gate line or a True Star number. That's Kish's call.
- If the game fails a test, leave the test failing and report it. A failing
  test that measures the right thing is worth more than a passing one that
  doesn't.
- Don't tell Kish a stage passed unless every line on its gate has a real
  test, every one of them passes, and every control was caught.

## 9. Reporting back to Kish

For each gate line, give:

1. The test's name.
2. PASS or FAIL.
3. The measured numbers next to the gate's number.
4. Whether the control was caught.

Paste the runner's PASS and FAIL lines exactly as they printed, and say
plainly what failed.

## Where things are

- `sim/`: the game. `sim/bodies/` holds the jets, missiles, vehicles and
  other moving things; `sim/pilots/` the drone and AI pilots; `sim/air/` the
  atmosphere, wind and weather; `sim/world/` the terrain and structures.
- `data/`: the game's numbers, in JSON.
- `tests/`: one test file per stage, plus `run_tests.gd` and `test_worlds.gd`.
- `tests/controls/`: the broken copies the tests must catch.
- `wip/`: scratch work, committed.
- `CLAUDE.md`: these same rules, written for Claude sessions. They apply to
  you too.
