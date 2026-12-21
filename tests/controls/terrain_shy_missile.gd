## A control for the Stage 8 terrain test, never used in the game: a missile
## that pulls up when the ground ahead is close under its path. The terrain
## test must catch it.
extends "res://sim/bodies/missile.gd"


func _steering(way: Vector3, speed: float) -> Vector3:
	var ask: Vector3 = super(way, speed)
	if _world == null:
		return ask
	var ahead: Vector3 = position + way * 500.0
	var ground: float = _world.structures.surface_at(ahead.x, ahead.z, _world.terrain)[0]
	if ahead.y < ground + 120.0:
		ask += Vector3.UP * speed * 8.0
	return ask
