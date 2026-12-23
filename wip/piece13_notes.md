# Front Line piece 13: where it stands (22 December 2026, evening)

## Kish's decision, 22 December (locked into the True Star, rev 88, and the Build plan, rev 139)

- A beaten wave pops smoke and falls back down its own road to the nearest
  spot the enemy can't see (behind a crest, round a bend), sets up hull-down
  facing the way the enemy will come and waits. It doesn't go home (that
  leaves nothing between the enemy and its base); beaten again, it falls back
  to the next spot. It holds until its side's next wave comes up, then joins
  it and they go on together, for no tickets.
- Waves carry smoke grenades: a low screen hides them from the enemy's tanks
  and crews for about a minute, not from jets overhead. Popped to fall back,
  and to get hull-down where they stand when caught under fire in the open.
- The tanks' guns stay as they are; the answer is smoke and the ground. No
  wide flanking.
- The gate measures what a wave keeps (not brings home), still twice.
- True Star suggestion waiting for Kish (rev 90): the smoke line's "when it
  and the enemy are both caught in the open" reworded to "when it comes
  under fire in the open", as built.

## Built and tested (all on sim-core)

- Tickets, bail-outs, regrouping at home: as before, tests pass.
- Smoke grenades: two salvos per tank, anti-air vehicle and scout car; a
  screen of five low columns 35 m ahead where the turret points; hides from
  ground crews for about a minute, not from jets. "Smoke hides a wave" passes.
- Falling back: a beaten wave smokes, falls back to the nearest spot out of
  sight of every enemy its crews saw (searched back from its main body's
  rear, not its convoy), sets up there facing the enemy and digs in. Having
  seen no enemy (fire it can't answer), the spot is out of sight of its road
  ahead. "A beaten wave falls back to the next spot" passes.
- Joining: a wave holding its spot, or still pulling back in order, joins its
  side's next wave down the same road once that wave, on the march, comes
  within 300 m. "A wave joins the next where they meet" passes.
- Under fire: a wave on the march that comes under fire sets up where it
  stands and smokes, whether or not it sees who's firing.
- Beaten: hope down to 0.6 and can't win, counting every enemy its crews saw
  within 60 s (known_s; smoke doesn't make them go away) and not seen running:
  outnumbered more than 2 to 1; losing fighting members to fire it can't
  answer; or, at any odds, losing the trade so it would still be outnumbered
  when it has lost all it can. Supply trucks are left out of what it weighs
  as losses (trucks shot behind the line said nothing about the line and made
  waves pull back from fights they then won).
- Salvos: pulling back, the next salvo goes 20 s after the last (smoke_again_s,
  was 50: a wave driving back leaves its first screen's shadow in about 30 s).

## Found on the way

- Attacking waves never pulled back from hull-down defenders they couldn't
  see (they were never "sighted", and can't-win needed enemies in sight); they
  marched on under fire and broke. Fixed by the under-fire and unanswered-fire
  rules above.
- Truck losses in the open made a holding wave pull back from a fight it
  would have won (its held twin won). Fixed by leaving trucks out.
- The pull_back_trade_odds 1.5 patch for that made even meetings end with
  both waves broken ("Waves fight it out" failed, 2 of 8). With trucks left
  out, the patch is no longer needed: set to 0, meetings 0 and 6 end right.
- Smoke from setting up under fire also covers a wave that later breaks, so
  an attacking wave held until it breaks gets away nearly as well as one that
  pulls back.

## The gate (tests/front_line_pull_back_gate_test.gd)

50 twin fights, two kinds turn about: attacking over a ridge into a wave set
up hull-down (the attacker measured), and holding against two or three waves
with cover 150-1200 m behind (the holder measured). Controls: pulling back on
hope alone, late, without smoke, never joining, charging for joining.

Probe numbers before the run (wip/gate_probe.gd): attacks 18 kept against 16
held (1.1x, every attacker pulls back); holding against three with cover
580-1026 m back 14 against 2 and 7 against 2; holding against two: no
pull-back, won. So the 2x may not hold over the whole mix: it holds where the
way back is in the enemy's sight, not where cover is close behind.

Gate run: the gate keeps each fight's record under a hash of the code and
data it depends on (user://pull_back_gate/<key>/), and wip/gate_fill.gd fills
them in two jobs, one a core. Restarted from scratch 21:22 EST on commit
bafc87c (key b556ce19392c773394c8f9c1b6192eb1), after: a beaten wave now
joins a next wave already set up and fighting (fight 11 fell back through
one); a try at judging a lost fight by who breaks first was reverted (it
broke Waves fight it out's meeting 4 and didn't stop fight 43); the
footslogging control's seat claim was fixed (the infantry suite hadn't
compiled since the nearest-seat change; the load check missed it because it
only read the last line). About 100 minutes. After a restart, start both jobs
again (godot ... wip/gate_fill.gd -- 0, and -- 1); then run the gate test,
which reads the records back.

Fight 43 (holding against three, cover 629 m back): the wave pulls back at
21 s, outnumbered more than two to one counting a wave that had already broken
(its vehicles not yet seen running), while its held twin wins at 35 s. Expect
the gate to count it as pulling back from a fight it was winning.
Still to rerun after the gate: the infantry suite (it didn't compile until
c4cc80c), and the cover and ammunition suites (lost to a restart). The columns
suite passed 6 of 6 on 0cd7946; the waves suite 3 of 3 and the short Breaking
on hope run held on 0cd7946.

## Known risk seen on the way

A wave's wrecks near its road's start trap the next wave: the base puts its
vehicles where they stand (sim has no spawn check).
