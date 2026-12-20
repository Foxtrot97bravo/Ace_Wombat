## A control for the sight test: a crew that, once it has seen a target,
## keeps tracking it wherever it goes, in sight or not.
extends "res://sim/pilots/sight.gd"


func _update(key: String, kind: String, seen: bool, at: Vector3, velocity: Vector3, tick: int) -> void:
	super._update(key, kind, seen, at, velocity, tick)
	if not seen and contacts.has(key):
		contacts[key]["at"] = at
		contacts[key]["heading"] = velocity
