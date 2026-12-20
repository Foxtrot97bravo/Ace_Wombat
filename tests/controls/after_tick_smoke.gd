## Control for the smoke trail: smoke read from whether the motor is burning
## once the tick is over. On the motor's last tick its burn time has just run
## out, so this misses that tick and the trail ends one tick early. The smoke
## test must catch it.
extends "res://game/feedback/missile_smoke.gd"


func _burn(world: RefCounted, missile: RefCounted, at: Vector3, tick: int) -> void:
	if missile.burning():
		_lay(world, missile.id, at, tick)
	elif missile.burned_out():
		done[missile.id] = true
