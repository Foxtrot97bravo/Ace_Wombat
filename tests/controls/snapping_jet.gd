## A control for the Stage 4 gate, never used in the game: a jet whose
## touchdown code snaps it wings level the moment a wheel touches, the way
## many games do. The no-snap test must catch it.
extends "res://sim/bodies/jet.gd"


func step(inputs: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	super(inputs, offset, dt, world)
	if weight_on_wheels:
		var forward: Vector3 = orientation * Vector3.FORWARD
		orientation = Basis.looking_at(forward, Vector3.UP).get_rotation_quaternion()
