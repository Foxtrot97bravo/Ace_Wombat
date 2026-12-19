## A control for the Stage 12 gate, never used in the game: a storm faked as a
## shake. The storm's gusts never reach the jet's airflow; instead, in rough
## air, a shake is laid over its G reading, the way a camera shake is laid
## over a view. The storm test must catch it.
extends "res://sim/bodies/jet.gd"

## G of shake per m/s of the storm's roughness.
const SHAKE: float = 0.05
## The shake's ripple size, m.
const RIPPLE: float = 150.0


func _read_air(world: RefCounted) -> void:
	super(world)
	_wind = world.wind.layered_wind(position.y)
	wind = _wind
	gust_rates = Vector3.ZERO
	_rough = false


func step(inputs: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	super(inputs, offset, dt, world)
	if turbulence > 0.0:
		load_factor += SHAKE * turbulence * world.wind.turbulence.gust(position / RIPPLE).y
