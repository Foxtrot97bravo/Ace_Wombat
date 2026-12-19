## A control for the Stage 12 gate, never used in the game: weather on a
## clock. Every six seconds of world time, anything inside cloud is hit by a
## half-second downdraft, wherever it is: a weather effect on a timer. The
## no-timers test must catch it.
extends "res://sim/air/wind_field.gd"

const PERIOD_TICKS: int = 720
const JOLT_TICKS: int = 60
const JOLT_M_S: float = 6.0


func wind_at(position: Vector3, tick: int) -> Vector3:
	var air: Vector3 = super(position, tick)
	if tick % PERIOD_TICKS < JOLT_TICKS:
		for feature in features:
			if feature.inside_cloud(position, tick):
				air.y -= JOLT_M_S
				break
	return air
