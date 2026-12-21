## A control for the Stage 8 overshoot test, never used in the game: a missile
## that keeps leading its target even after the target has left the seeker
## cone. The overshoot test must catch it.
extends "res://sim/bodies/missile.gd"

var _held_target: int = -1


func _steering(way: Vector3, speed: float) -> Vector3:
	if target >= 0:
		_held_target = target
	if _held_target >= 0 and _world != null and _held_target < _world.jets.size():
		var jet: RefCounted = _world.jets[_held_target]
		if not jet.crashed:
			lock_lost = false
			var aim_point: Vector3 = lead_point(jet, speed)
			var to_aim: Vector3 = aim_point - position
			if to_aim.length() > 1.0:
				var aim: Vector3 = to_aim.normalized()
				var off: Vector3 = aim - way * aim.dot(way)
				var sag: Vector3 = GRAVITY - way * GRAVITY.dot(way)
				return off * (LINE_GAIN * speed) - sag
	return super(way, speed)
