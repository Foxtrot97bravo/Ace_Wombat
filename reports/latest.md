# Ace Wombat gate report

Run 2026-12-19T16:24:53 UTC on Godot 4.8-stable (official). Overall: every test passed.

| Stage | Test | Result | Detail | Time |
| --- | --- | --- | --- | --- |
| Stage 0: Foundation | Same recording, same flight, 100 times | Pass | 100 of 100 replays of a 60-second, two-jet flight matched to the last of 7200 ticks (lead jet flew 6.5 km); control: a different recording diverged, as it must | 3.68 s |
| Stage 0: Foundation | Frame rate never changes the flight | Pass | 30 fps matched every tick, 60 fps matched every tick, 144 fps matched every tick | 0.10 s |
| Stage 0: Foundation | Rewind and re-simulate is exact | Pass | 50 of 50 rewinds to random ticks re-simulated the next 120 ticks exactly; control: a 0.001 stick nudge was caught | 0.08 s |
| Stage 0: Foundation | Headless speed budget | Pass | a 10-minute flight (72000 ticks) ran in 0.27 s; budget 12 s | 0.32 s |
