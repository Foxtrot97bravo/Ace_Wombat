## A control for the Stage 10 fuse tests, never used in the game: a world
## with the old fuse. It measures to the jet's centre, not its hitboxes, and
## goes off at the end of the first tick that finds the jet inside its outer
## edge, even while the missile is still closing; a missile flies through a
## jet it strikes. The closest-point test must catch it.
extends "res://sim/sim_world.gd"


func _fuse_decision(missile: RefCounted, from: Vector3, to: Vector3, was_armed: bool) -> Dictionary:
	if not was_armed:
		return {}
	var best: Dictionary = {}
	var edge: float = missile.type.fuse_radius
	for j in jets.size():
		var jet: RefCounted = jets[j]
		if j == missile.launcher or jet.crashed:
			continue
		var r0: Vector3 = from - _jet_from[j]
		var closing: Vector3 = (to - jet.position) - r0
		var span: float = closing.length_squared()
		var t: float = 0.0 if span == 0.0 else clampf(-r0.dot(closing) / span, 0.0, 1.0)
		var miss: float = (r0 + closing * t).length()
		if miss <= edge and (best.is_empty() or t < best.at):
			best = {"at": t, "jet": j, "miss": miss, "part": -1, "dud": false}
	return best
