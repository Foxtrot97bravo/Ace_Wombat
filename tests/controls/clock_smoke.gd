## Control for the smoke trail: smoke on a clock. It lays a puff on every
## tick from launch for as long as the type's motor burns, instead of reading
## the motor, so it starts while the missile is still dropping off its rail
## and ends that much early. The smoke test must catch it.
extends "res://game/feedback/missile_smoke.gd"


func _burn(world: RefCounted, missile: RefCounted, at: Vector3, tick: int) -> void:
	if missile.age < 1:
		return
	if missile.age > missile.type.boost_ticks:
		done[missile.id] = true
		return
	_lay(world, missile.id, at, tick)
