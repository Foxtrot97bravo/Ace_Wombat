## Mach cones. A jet flying faster than sound through the air drags a cone of
## sound behind it, its half-angle the Mach angle (sin = 1 / Mach): nobody
## outside the cone hears the jet yet, and when its edge, the shock, sweeps
## over a jet's pilot, that pilot hears the boom. Each tick, for every pair
## of jets, this finds whether the listener is inside the source's cone, from
## the source's velocity through the air and its Mach number; a listener
## crossing into a cone that was already there hears a boom. Missiles drag
## cones too, but theirs are too small to hear past the near-miss snap.
## Reads the sim; changes nothing in it.
extends RefCounted

## This tick's booms: {"tick", "jet" (who hears it), "source", "distance"
## (from the source's track), "mach"}.
var booms: Array = []
## source * 256 + listener -> true while the listener is inside the source's cone.
var _inside: Dictionary = {}
## Each jet's Mach number through the air at the end of the last tick.
var _mach := PackedFloat64Array()


func reset() -> void:
	booms.clear()
	_inside.clear()
	_mach.clear()


## A first look, hearing no booms.
func observe(world: RefCounted) -> void:
	booms.clear()
	_measure(world, false)


## After each tick.
func step(world: RefCounted) -> void:
	booms.clear()
	_measure(world, true)


## Whether a point is inside a jet's Mach cone now: behind it, and no farther
## from its track than the cone's edge.
static func inside_cone(source: RefCounted, point: Vector3) -> bool:
	if source.mach <= 1.0:
		return false
	var air: Vector3 = source.velocity - source.wind
	var speed: float = air.length()
	if speed <= 0.0:
		return false
	var back: Vector3 = -air / speed
	var r: Vector3 = point - source.position
	var behind: float = r.dot(back)
	if behind <= 0.0:
		return false
	var across: float = sqrt(maxf(r.length_squared() - behind * behind, 0.0))
	return across <= behind / sqrt(source.mach * source.mach - 1.0)


## How far a point is from a jet's track through the air.
static func off_track(source: RefCounted, point: Vector3) -> float:
	var air: Vector3 = source.velocity - source.wind
	var r: Vector3 = point - source.position
	if air.length_squared() <= 0.0:
		return r.length()
	var along: float = r.dot(air.normalized())
	return sqrt(maxf(r.length_squared() - along * along, 0.0))


func _measure(world: RefCounted, hear: bool) -> void:
	var jets: Array = world.jets
	var was: PackedFloat64Array = _mach
	_mach = PackedFloat64Array()
	_mach.resize(jets.size())
	for s in jets.size():
		var source: RefCounted = jets[s]
		_mach[s] = 0.0 if source.crashed else source.mach
		var supersonic_before: bool = s < was.size() and was[s] > 1.0
		for l in jets.size():
			if l == s:
				continue
			var key: int = s * 256 + l
			var listener: RefCounted = jets[l]
			var inside: bool = not source.crashed and not listener.crashed and inside_cone(source, listener.position)
			var before: bool = _inside.get(key, false)
			if inside:
				_inside[key] = true
			else:
				_inside.erase(key)
			# A cone that was already there sweeping over the listener: not one
			# forming as the source goes through the speed of sound.
			if hear and inside and not before and supersonic_before:
				booms.append({
					"tick": world.tick, "jet": l, "source": s,
					"distance": off_track(source, listener.position), "mach": source.mach,
				})
