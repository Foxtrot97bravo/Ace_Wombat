## A control for the Stage 12 gate, never used in the game: weather that soaks
## in. The longer the air is asked about from inside cloud without a break,
## the rougher it gets, up to twice as rough after about a minute of a jet
## flying in it: a timer on time spent in the weather. The no-timers test
## must catch it.
extends "res://sim/air/wind_field.gd"

## Questions from inside cloud to reach twice as rough: a minute of ticks, at
## the five questions a jet asks each tick in rough air.
const FULL_SOAK: float = 36000.0

var _soaked: int = 0


func wind_at(position: Vector3, tick: int) -> Vector3:
	var inside: bool = false
	for feature in features:
		if feature.inside_cloud(position, tick):
			inside = true
			break
	_soaked = _soaked + 1 if inside else 0
	var still: Vector3 = layered_wind(position.y)
	var air: Vector3 = super(position, tick)
	return still + (air - still) * (1.0 + minf(_soaked / FULL_SOAK, 1.0))
