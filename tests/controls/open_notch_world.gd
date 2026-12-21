## A control for the Stage 9 notch gate, never used in the game: a radar that
## treats a side-on target as notched even with clear sky behind it. The test
## must catch it.
extends "res://sim/sim_world.gd"


func _radar_broken(missile: RefCounted) -> bool:
	var tgt: RefCounted = jets[missile.target]
	if tgt.load_factor >= HARD_TURN_G:
		return true
	for c in chaff:
		if int(c.from_jet) == missile.target and c.position.distance_to(tgt.position) < 250.0:
			return true
	var to: Vector3 = tgt.position - missile.position
	var dist: float = to.length()
	if dist < 1.0 or tgt.velocity.length() < 1.0:
		return false
	var look: Vector3 = to / dist
	return absf(tgt.velocity.normalized().dot(look)) <= NOTCH_ASPECT
