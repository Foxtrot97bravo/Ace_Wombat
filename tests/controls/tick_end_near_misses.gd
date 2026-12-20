## Control for the near-miss snap: it only checks where each missile and jet
## are at the end of each tick, and snaps when a missile that was outside the
## range is inside it there. A fast pass can go by between two tick ends
## without either being inside the range, so it misses those. The near-miss
## test must catch it.
extends "res://game/feedback/near_misses.gd"

var _was_out: Dictionary = {}
var _heard: Dictionary = {}


func reset() -> void:
	super.reset()
	_was_out.clear()
	_heard.clear()


func step(world: RefCounted) -> void:
	snaps.clear()
	for missile in world.missiles:
		for j in world.jets.size():
			var jet: RefCounted = world.jets[j]
			var key: int = missile.id * 256 + j
			if jet.crashed or _heard.has(key):
				continue
			var distance: float = missile.position.distance_to(jet.position)
			if distance > range_m:
				_was_out[key] = true
			elif _was_out.has(key):
				_heard[key] = true
				snaps.append({"tick": world.tick, "missile": missile.id, "jet": j, "distance": distance,
					"at": missile.position, "closing_m_s": 0.0, "mach": 0.0})
