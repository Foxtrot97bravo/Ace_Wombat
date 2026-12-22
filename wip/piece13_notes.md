# Front Line piece 13: where it stands (22 December 2026)

Bail-outs, pulling back and regrouping. Scratch notes so a reset loses
nothing; the Build plan gets the results when the piece is done.

## Built and tested

- Tickets: a wave costs its vehicles and its squads (24). Tickets test passes.
- Bail-outs: crews get out at 30% structure left, beside the vehicle on its
  left; a one-hit wreck takes its crew; abandoned vehicles count as lost,
  don't burn; crews join their wave (base_command.gd's take_crews).
  "Crews bail out" passes with three controls.
- Regrouping: whatever of a beaten wave is home (within home_m, now 600 m)
  rides out with the next wave down its road, no tickets again; the beaten
  wave is let go once all of it alive is handed on. "What gets home rides
  out again" passes with two controls.
- Pulling back (column.gd): decided at hope <= pull_back_hope (0.6) when it
  can't win: outnumbered more than pull_back_odds (2) to one, or at the rate
  it's trading losses still outnumbered when it has lost all it can before
  breaking. Goes home at 35 km/h, firing, squads on foot picking up seats.
  While pulling back, the enemy's numbers and advance no longer drain its
  hope. An enemy still firing (or within with_firing_m, 300 m, of one that
  is) isn't running: no rout lift, no chase.
- Tests changed: waves meetings and the hope gate's fights take in bailed-out
  crews (orphan crews standing still kept fights going: "Waves fight it out"
  failed on the pre-pull-back code for that reason; rerun needed).

## Open: the "Pulling back pays" gate (needs Kish)

wip/pull_back_probe.gd runs one wave holding a line against two or three
coming on, deciding for itself and told to hold.

- Flat ground, the first rule (hope 0.4 and outnumbered): pulled back from a
  fight it would have won (2 waves; the attackers were about to break), then
  lost all 20 vehicles driving 1.5 km home in sight of their guns.
- Open ground is a killing field: the gunner hits 22 of 24 at up to 3 km,
  moving or not, so a wave pulling back in order and one running are shot up
  alike while in sight.
- Facing 2-3 times its numbers, hope runs out in about 17 s with 2 vehicles
  lost, so holding until it breaks costs little before the break.
- Low ridge (line on the forward slope, crest 150 m behind, road home over
  it), 3 waves coming on, current rule: pulling back brought home 34 vehicles
  and 92 men in 3 fights, holding 19 and 74 (1.8x and 1.2x). Each wave that
  pulled back still broke 10 to 17 s later, climbing to the crest under fire.
- 2 waves coming on: 2 of 3 fights it held and won; in 1 it pulled back at
  hope 0.17 from a fight its held twin won 9 s later.

Each 3-wave fight pair takes about 5 min to run, so a 100-fight gate is
about 2 to 4 hours.

## Known risk seen on the way

A wave's wrecks near its road's start trap the next wave: the base puts its
vehicles where they stand (sim has no spawn check).
