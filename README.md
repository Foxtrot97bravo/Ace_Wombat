# Ace Wombat

A multiplayer fighter jet game flown by critter pilots. Its heart is the sim
core: how the air works, how jets fly, how missiles fly and track, and what a
hit does.

The design brief and the build plan live in the Ace Wombat doc on Claude
(True Star and Build plan tabs).

## Run it

You need [Godot 4.8](https://godotengine.org/download).

- **Fly the test range:** open this folder in Godot and press Play, or run
  `godot --path .`
- **Run every gate test:** `godot --headless --path . --script res://tests/run_tests.gd`

Test range controls:

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Pitch | W / S | Left stick up / down |
| Roll | A / D | Left stick left / right |
| Yaw | Q / E | Bumpers |
| Throttle | Shift / Ctrl | Right / left trigger |

## Layout

| Folder | What lives there |
| --- | --- |
| `sim/` | The sim core. No rendering code: it runs the same headless, in tests and on the server. |
| `data/` | Airframes, engines, missiles, guns and parts, as data files. |
| `tests/` | Gate tests and the headless runner. |
| `reports/` | The latest gate report, with every number. |
| `game/` | Everything the player sees and hears. It reads sim state and feeds input, never the reverse. |

## Branches

Phase 1 (the sim core) is built on the `sim-core` branch. It comes to `main`
when Gate 1 passes.
