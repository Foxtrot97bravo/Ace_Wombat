# Draft of the Build plan's piece 13 results (gate numbers to fill in)

Pulling back (piece 13): at commit ____, a wave costs its vehicles and its
squads (24 tickets). Crews bail out of a vehicle worn down to 30 percent of
its structure (a one-hit wreck takes its crew with it), onto its left, and
join their wave on foot; an abandoned vehicle counts as lost and doesn't
burn. A wave decides for itself when its fight is lost: its hope down to 0.6
and no way to win as its crews see it, counting every enemy they have seen in
the last minute (smoke or a crest doesn't make an enemy go away): outnumbered
more than two to one; losing fighting members to fire it can't answer; or
losing the trade of losses so that it would still be outnumbered when it has
lost all it can before breaking. Supply trucks are left out of what it weighs
as losses. Beaten, it pops smoke and falls back down its own road to the
nearest spot out of sight of every enemy its crews saw (or, having seen none,
of its road ahead), sets up hull-down there facing them and digs in; with no
such spot within 4 km it goes home. Tanks, anti-air vehicles and scout cars
carry two salvos: a screen of five low columns 35 m out where the turret
points, which hides them from crews on the ground for about a minute but not
from a jet looking down; pulling back, the second salvo goes 20 s after the
first. A wave on the march that comes under fire sets up where it stands and
smokes, whether or not it sees who's firing. A wave holding its spot, or
still pulling back in order, joins its side's next wave on the march once
it comes within 300 m, for no tickets; whatever gets home rides out with the
next wave down its road. Every new number is a draft, in columns.json,
vehicles.json, smoke_screens.json and hope.json.

Tests (tests/front_line_pull_back_test.gd, each with controls, all caught):
crews bail out; what gets home rides out again (20 of 20 taken along, 24
tickets for the wave, none for them); smoke hides a wave (crew lost sight
0.19 s after the throw, saw it again 59.4 s after; a jet kept all of its
light); a wave joins the next where they meet (48 of 48, 24 tickets); a
beaten wave falls back to the next spot (all 16 salvos thrown, a spot 264 m
back behind the crest, dug in 45 s after, all 12 tanks facing the enemy, none
of it in the enemy crew's sight, none lost).

Gate (tests/front_line_pull_back_gate_test.gd): ____

Found on the way: attacking waves never pulled back from hull-down defenders
they couldn't see (they marched on under fire and broke), fixed by the
under-fire and unanswered-fire rules; supply trucks shot behind the line made
a holding wave pull back from fights its held twin won, fixed by leaving
trucks out of the losses it weighs; the earlier patch for that (losing the
trade counting only when outnumbered three to two) made even meetings end
with both waves broken, so it's gone. Waves fight it out, Bases send waves
and Winners pursue pass again; the short Breaking on hope run holds.

Known risk: a wave's wrecks near its road's start trap the next wave (the
base puts its vehicles where they stand).
