## A control for the Stage 7 gate, never used in the game: a missile whose
## lift costs it no drag. Its fins' push is turned to act straight across its
## path, so pulling G never slows it. The turning test must catch it.
extends "res://sim/bodies/missile.gd"


func _acceleration(v: Vector3) -> Vector3:
	var air: Vector3 = v - _wind
	var speed: float = air.length()
	var force: Vector3 = nose * _thrust
	if speed > 0.01:
		var along: Vector3 = air / speed
		var qs: float = 0.5 * _density * speed * speed * type.reference_area
		force -= along * (qs * type.drag_mach.at(speed / _sound))
		var lift_way: Vector3 = nose - along * nose.dot(along)
		var s: float = lift_way.length()
		if s > 1e-9:
			var a: float = atan2(s, along.dot(nose))
			if a > PI * 0.5:
				a = PI - a
			force += lift_way / s * (qs * type.normal_force_slope * minf(a, type.max_alpha))
	return force / _mass + GRAVITY
