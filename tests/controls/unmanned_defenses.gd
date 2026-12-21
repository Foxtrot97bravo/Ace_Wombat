## A control for the bases tests: defenses whose armed sites have no crews,
## so their guns are never laid or fired.
extends "res://sim/pilots/defenses.gd"


func configure(world: RefCounted, placements: Dictionary, defense_side: int, sight_numbers: Dictionary,
		raid_over_s: float) -> RefCounted:
	super.configure(world, placements, defense_side, sight_numbers, raid_over_s)
	crews = {}
	return self
