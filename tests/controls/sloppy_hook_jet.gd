## A control for the Stage 4 gate, never used in the game: a jet whose hook
## catches any wire its hook passes near, up or down, a metre or two over the
## deck or not. The carrier test must catch it.
extends "res://sim/bodies/jet.gd"


func _catch_wire(world: RefCounted, from: Vector3, to: Vector3) -> void:
	var structures: RefCounted = world.structures
	if not structures.has_carrier:
		return
	var a: Vector3 = structures.deck_local(from)
	var b: Vector3 = structures.deck_local(to)
	for i in structures.wire_positions.size():
		var line: float = structures.wire_positions[i]
		if a.z < line and b.z >= line and absf(b.x) <= structures.wire_span * 0.5 and b.y <= 2.5:
			wire = i
			wire_anchor = line
			return
