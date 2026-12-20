## A control for the Stage 10 fuse zones test, never used in the game: a world
## whose missile blasts are blind to distance. Whatever the zone, every part
## of the jet the fuse went off on takes heavy damage. The fuse zones test
## must catch it.
extends "res://sim/sim_world.gd"


func _blast(missile: RefCounted, end: Dictionary, dud: bool) -> Dictionary:
	if dud:
		return super(missile, end, dud)
	var jet: RefCounted = jets[end.jet]
	var heavy: float = float(Blast.zones(missile.type.id).heavy)
	var given := PackedFloat64Array()
	for part in jet.structure.size():
		jet.take_hit(part, heavy)
		given.append(heavy)
	return {end.jet: given}
