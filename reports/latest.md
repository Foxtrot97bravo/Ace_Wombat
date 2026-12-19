# Ace Wombat gate report

Run 2026-12-19T17:20:34 UTC on Godot 4.8-stable (official). Overall: every test passed.

| Stage | Test | Result | Detail | Time |
| --- | --- | --- | --- | --- |
| Stage 0: Foundation | Same recording, same flight, 100 times | Pass | 100 of 100 replays of a 60-second, two-jet flight matched to the last of 7200 ticks (lead jet flew 4.8 km); control: a different recording diverged, as it must | 3.36 s |
| Stage 0: Foundation | Frame rate never changes the flight | Pass | 30 fps matched every tick, 60 fps matched every tick, 144 fps matched every tick | 0.09 s |
| Stage 0: Foundation | Rewind and re-simulate is exact | Pass | 50 of 50 rewinds to random ticks re-simulated the next 120 ticks exactly; control: a 0.001 stick nudge was caught | 0.07 s |
| Stage 0: Foundation | Headless speed budget | Pass | a 10-minute flight (72000 ticks) ran in 0.18 s; budget 12 s; the jet flew the whole 10 minutes | 0.39 s |
| Stage 1: The air and terrain | Air density and the speed of sound match the standard atmosphere | Pass | at 31 altitudes from 0 to 15,000 m, density was off by at most 0.005% and the speed of sound by at most 0.002% (limit 1%); control: an atmosphere with no tropopause was off by 9.0%, and was caught | 0.00 s |
| Stage 1: The air and terrain | Wind by altitude | Pass | 7 of 7 altitudes gave the right wind, and calm air gives none; control: snapping to the nearest layer got 2 wrong, and was caught | 0.00 s |
| Stage 1: The air and terrain | Nothing passes through the terrain | Pass | 100000 of 100000 objects fired at up to 3000 km/h hit the ground; 0 pass-throughs and 0 misplaced hits in 968508 ticks checked against a brute-force check; 1000 of 1000 jets flown into ridges and canyon walls at 3,000 km/h stopped at the surface, 0 went below it; control: checking only where each tick ends let 8 of 10000 objects through, and was caught | 17.68 s |
| Stage 1: The air and terrain | Line of sight matches a point-by-point check | Pass | 10000 of 10000 agreed (1352 blocked, 8648 clear, 0 grazes within 1 mm); controls: sampling every 50 m saw through ridges 10 times, and testing against each block's highest point blocked clear lines 2655 times; both were caught | 9.54 s |
