## A Front Line match (Prototype missions: Front Line): two bases at war, each
## with its base command. It ends only when a base falls (the True Star: a
## match ends only when a base falls; nothing ends on a clock, and kills alone
## pay nothing), and the other side wins. Nothing else ends it: not how long
## it has run, and not a side running out of tickets (then it's that side and
## its defenses against the other team, and the match still ends only when a
## base falls).
extends RefCounted

var bases: Array = []
var over: bool = false
## The side that won, or -1 while it's on (or if both bases fell at once).
var winner: int = -1
## The world tick it ended on, or -1.
var ended_at: int = -1


func configure(match_bases: Array) -> RefCounted:
	bases = match_bases
	return self


## Whether the match is over: checked once a tick, it's over for good once a
## base has fallen, and the other side has won.
func update(world: RefCounted) -> bool:
	if over:
		return true
	var fallen: Array = []
	for base in bases:
		if base.fallen(world):
			fallen.append(base.side)
	if fallen.is_empty():
		return false
	over = true
	ended_at = world.tick
	if fallen.size() == 1:
		for base in bases:
			if base.side != fallen[0]:
				winner = base.side
	return true
