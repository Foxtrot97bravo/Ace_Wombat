## A control for the Stage 4 gate, never used in the game: a sneakier snap.
## When a wheel first touches, it sets the roll rate that levels the wings in
## one tick, then stops the roll, so its attitude only ever changes through
## its angular velocity. The no-snap test must still catch it.
extends "res://sim/bodies/jet.gd"

var _snap: int = 0


func step(inputs: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	super(inputs, offset, dt, world)
	if _snap == 1:
		angular_velocity.z = 0.0
		_snap = 2
	elif _snap == 0 and weight_on_wheels:
		var up: Vector3 = orientation * Vector3.UP
		var right: Vector3 = orientation * Vector3.RIGHT
		angular_velocity.z = atan2(-right.y, up.y) / dt
		_snap = 1
