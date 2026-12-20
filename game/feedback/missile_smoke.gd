## The smoke trail a missile's motor lays: a puff where the missile is on
## every tick its motor burns, and none once the motor is out. Whether the
## motor burned on a tick is read from the motor itself: its burn time
## dropped that tick. So the trail starts on the motor's first tick and ends
## on its last, or where the missile ended if that came first, and a missile
## coasting with its motor out leaves no smoke, which makes it hard to spot.
## Reads the sim; changes nothing in it.
extends RefCounted

const Puffs = preload("res://game/feedback/puffs.gd")

var settings: Dictionary = {}
## Missile id -> its Puffs.
var trails: Dictionary = {}
## Missile id -> the tick of its first puff, and of its latest.
var first_tick: Dictionary = {}
var last_tick: Dictionary = {}
## Missile ids whose motor or flight is over: they lay no more smoke.
var done: Dictionary = {}
## Missile id -> its motor's burn time left (ticks) when last seen.
var _motor: Dictionary = {}


func configure(data: Dictionary) -> RefCounted:
	settings = data
	return self


func reset() -> void:
	trails.clear()
	first_tick.clear()
	last_tick.clear()
	done.clear()
	_motor.clear()


## A first look at the missiles in flight, laying no smoke: after a restore,
## or when this starts watching a world that's already flying.
func observe(world: RefCounted) -> void:
	for missile in world.missiles:
		_motor[missile.id] = missile.motor_ticks


## After each tick: a puff for every missile whose motor burned this tick.
func step(world: RefCounted) -> void:
	var tick: int = world.tick
	for missile in world.missiles:
		_burn(world, missile, missile.position, tick)
	for end in world.missile_ends:
		_burn(world, end.missile, end.at, tick)
		done[end.id] = true
		_motor.erase(end.id)
	for id in trails.keys():
		var trail: RefCounted = trails[id]
		trail.drop_thinned(tick)
		if done.has(id) and trail.thinned(tick):
			trails.erase(id)
			first_tick.erase(id)
			last_tick.erase(id)
			done.erase(id)


## True if the missile's motor burned on this tick.
func burned_now(id: int, tick: int) -> bool:
	return last_tick.get(id, -1) == tick


## Whether the motor burned this tick: its burn time dropped.
func _burn(world: RefCounted, missile: RefCounted, at: Vector3, tick: int) -> void:
	var id: int = missile.id
	# A missile seen for the first time on its first tick of flight (or before
	# it) left the rail with its motor full.
	var before: int = _motor.get(id, missile.type.boost_ticks if missile.age <= 1 else missile.motor_ticks)
	_motor[id] = missile.motor_ticks
	if missile.motor_ticks >= before:
		return
	_lay(world, id, at, tick)
	if missile.motor_ticks <= 0:
		done[id] = true


func _lay(world: RefCounted, id: int, at: Vector3, tick: int) -> void:
	var trail: RefCounted = trails.get(id)
	if trail == null:
		trail = Puffs.new().configure(settings)
		trails[id] = trail
		first_tick[id] = tick
	trail.lay(at, tick, world.wind.layered_wind(at.y))
	last_tick[id] = tick
