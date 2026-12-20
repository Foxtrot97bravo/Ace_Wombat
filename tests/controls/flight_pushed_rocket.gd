## A control for the Stage 10 rockets-fly-true test, never used in the game:
## a rocket whose motor pushes along the way it's moving through the air, not
## along the line it left its pod on. The test must catch it.
extends "res://sim/bodies/rocket.gd"


func acceleration(air: Vector3, altitude: float) -> Vector3:
	var a: Vector3 = super(air, altitude)
	if burn > 0 and air.length() > 0.001:
		a += (air.normalized() - axis) * type.motor_push
	return a
