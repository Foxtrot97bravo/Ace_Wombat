## A control for the infantry test: a squad that walks as fast up any slope
## as on the level, climbs anything, walks into the sea, and jumps off its
## vehicle at any speed.
extends "res://sim/bodies/squad.gd"


func configure(kind: String, data: Dictionary, catalog: Dictionary = {}) -> RefCounted:
	super.configure(kind, data, catalog)
	get_off_speed = INF
	return self


func _walk(world: RefCounted, dt: float) -> void:
	heading = wrapf(heading + controls.steer * turn_rate * dt, -PI, PI)
	var pace: float = absf(controls.throttle)
	var wanted: float = walk_speed * pace * 2.0 if pace <= 0.5 else lerpf(walk_speed, run_speed, (pace - 0.5) * 2.0)
	wanted *= signf(controls.throttle) if controls.throttle != 0.0 else 0.0
	speed = move_toward(speed, wanted, accel * dt)
	ground_x += forward().x * speed * dt
	ground_z += forward().z * speed * dt
	position = Vector3(ground_x, world.terrain.height_at(ground_x, ground_z), ground_z)
	covered = 0.0
	dug = 0.0
