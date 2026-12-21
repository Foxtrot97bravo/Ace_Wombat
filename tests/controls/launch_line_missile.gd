## A control for the Stage 8 lock-loss test, never used in the game: after the
## lock is gone, the missile steers back onto the line it was fired along
## instead of flying straight. The test must catch it.
extends "res://sim/bodies/missile.gd"


func _steering(way: Vector3, speed: float) -> Vector3:
	if lock_lost:
		lock_lost = false
		var saved: int = target
		target = -1
		var ask: Vector3 = super(way, speed)
		lock_lost = true
		target = saved
		return ask
	return super(way, speed)
