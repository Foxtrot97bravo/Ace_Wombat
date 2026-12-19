## A control for the Stage 4 gate, never used in the game: a jet with a
## hidden "ground stabilizer", a torque that rolls it toward wings level
## whenever a wheel is on the ground. Its attitude only changes through its
## angular velocity, smoothly, so the no-snap test must catch it by the
## moment it can't account for.
extends "res://sim/bodies/jet.gd"

const STRENGTH: float = 200000.0  # N·m per radian of bank


func _ground_forces(pos: Vector3, vel: Vector3, orient: Quaternion, body_rate: Vector3) -> Array:
	var result: Array = super(pos, vel, orient, body_rate)
	if weight_on_wheels:
		var up: Vector3 = orient * Vector3.UP
		var right: Vector3 = orient * Vector3.RIGHT
		var bank: float = atan2(-right.y, up.y)
		# Roll rate p = -spin.z, right wing down; push the wings back level.
		result[1] += Vector3(0.0, 0.0, STRENGTH * bank)
	return result
