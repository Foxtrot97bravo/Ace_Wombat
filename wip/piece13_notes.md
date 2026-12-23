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

## The gate (tests/front_line_pull_back_gate_test.gd): did not pass

Run once on commit bafc87c (key b556ce19392c773394c8f9c1b6192eb1, filled by
wip/gate_fill.gd, then the test read the records back), 22 December 22:45:

- 50 fights, 37 twins: 37 pulled back, 13 never did (all 13 won: holding
  against two).
- Kept: pulling back 611 vehicles and 3,326 men, held until it broke 464 and
  2,616: 1.32x and 1.27x (the gate wants 2x).
  - attack (25 twins): 447 and 2,334 against 392 and 2,066 (1.14x). The held
    attacker smoked when it first came under fire and got away under it.
  - holding against three (12 twins): 164 and 992 against 72 and 550 (2.28x
    and 1.80x).
- Joins: 37 of 37 joined their side's next wave, 0 tickets more.
- Fights 27, 43 and 47 (holding against three, cover 196-629 m back): pulled
  back at 19-23 s from a fight its held twin won at 32-57 s, counting a wave
  that had already broken among the enemies it knew of (its vehicles not yet
  seen running); in 47 an enemy wave then pulled back too.
- Controls: hope alone, no smoke, never joining, charging for joining caught;
  pulling back late NOT caught (kept 4.5x: its smoke covered the run).

Waiting on Kish: whether the 2x should hold only where the way back is in the
enemy's sight, and whether to keep working the can't-win rule for the 3
fights it got wrong. A try at judging a lost fight by who breaks first
(commit 56cfd46, reverted in cb2d68e) didn't fix fight 43 alone and broke
Waves fight it out's meeting 4 (a winner pursuing into a wave that fell back
to a spot); a fix would need that plus not counting a wave seen breaking.

## Other suites after today's changes

Columns 6 of 6, cover 5 of 5, ammunition 4 of 4, infantry 7 of 7 (its
anti-tank check now expects a tank side-on out of the fight after one hit,
its crew bailing out, as bail-outs make it), waves 3 of 3, the short
Breaking on hope run holds. Results written into the Build plan (rev 143).

## Known risk seen on the way

A wave's wrecks near its road's start trap the next wave: the base puts its
vehicles where they stand (sim has no spawn check).
