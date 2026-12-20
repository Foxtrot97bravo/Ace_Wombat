## A bomb off a pylon. It falls under gravity and its own drag through the
## air: the store's drag area and drag by Mach, the same as it dragged on the
## pylon. The wind carries it as it carries everything else. It falls until
## it strikes the ground, a structure or a truck (sim_world.gd), never on a
## timer.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")

const STATE_SIZE: int = 10
const GRAVITY := Vector3(0.0, -SimConstants.GRAVITY, 0.0)

var id: int = 0
var type: RefCounted
## The type's place in the world's bomb_types.
var type_index: int = 0
## The jet that dropped it.
var launcher: int = -1
var position := Vector3.ZERO
var velocity := Vector3.ZERO
## Ticks since it left the pylon.
var age: int = 0


## Lets it go: where it is and how fast it's going.
func drop(bomb_id: int, bomb_type: RefCounted, index: int, from_jet: int, at: Vector3, start_velocity: Vector3) -> void:
	id = bomb_id
	type = bomb_type
	type_index = index
	launcher = from_jet
	position = at
	velocity = start_velocity
	age = 0


## The wind where it is.
func wind_here(world: RefCounted) -> Vector3:
	return Vector3.ZERO if world.wind.is_calm() else world.wind.wind_at(position, world.tick)


## Gravity, plus drag against its motion through the air (`air`) at a height.
func acceleration(air: Vector3, altitude: float) -> Vector3:
	var speed: float = air.length()
	if speed < 0.001:
		return GRAVITY
	var mach: float = speed / Atmosphere.speed_of_sound(altitude)
	var drag: float = 0.5 * Atmosphere.density(altitude) * speed * type.drag_area * type.drag_mach.at(mach) / type.mass
	return GRAVITY - air * drag


## One tick, by the midpoint rule, with the wind held for the tick.
func step(world: RefCounted) -> void:
	var dt: float = SimConstants.DT
	age += 1
	var wind: Vector3 = wind_here(world)
	var start_velocity: Vector3 = velocity
	var half: Vector3 = start_velocity + acceleration(start_velocity - wind, position.y) * (0.5 * dt)
	velocity = start_velocity + acceleration(half - wind, position.y + start_velocity.y * 0.5 * dt) * dt
	position += (start_velocity + velocity) * (0.5 * dt)


func write_state(out: PackedFloat64Array) -> void:
	for value in [float(id), float(type_index), float(launcher), float(age),
			position.x, position.y, position.z, velocity.x, velocity.y, velocity.z]:
		out.append(value)


## Reads the state write_state wrote. `type` must already be set.
func read_state(src: PackedFloat64Array, offset: int) -> int:
	id = int(src[offset])
	type_index = int(src[offset + 1])
	launcher = int(src[offset + 2])
	age = int(src[offset + 3])
	position = Vector3(src[offset + 4], src[offset + 5], src[offset + 6])
	velocity = Vector3(src[offset + 7], src[offset + 8], src[offset + 9])
	return offset + STATE_SIZE
